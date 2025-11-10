import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:basra_taksi/controllers/auth_controller.dart';
import 'package:basra_taksi/main.dart';
import 'package:basra_taksi/models/trip_model.dart';
import 'package:basra_taksi/services/location_service.dart';
import 'package:basra_taksi/services/map_services/map_marker_service.dart';
import 'package:basra_taksi/services/map_services/trip_markers_manager.dart';
import 'package:basra_taksi/views/rider/rider_widgets/pin_color.dart';

/// ✅ دالة logging محسّنة (فقط في Debug Mode)
void _logDebug(String message) {
  if (kDebugMode) {
    logger.i(message);
  }
}

class MyMapController extends GetxController {
  static MyMapController get to => Get.find();

  final MapController mapController = MapController();

  final RxBool isMapMoving = false.obs;
  final RxBool showConfirmButton = false.obs;
  final Rx<LatLng?> centerPinLocation = Rx<LatLng?>(null);
  final RxString currentStep = 'none'.obs;
  Timer? _mapMovementTimer;
  final RxList<Marker> markers = <Marker>[].obs;
  
  final Rx<LatLng> mapCenter = const LatLng(30.5090422, 47.7875914).obs;
  final RxDouble mapZoom = 13.0.obs;
  final RxBool isMapReady = false.obs;
  bool _isMapInitialized = false;
  static const String _riderCurrentLocationMarkerId = 'rider_current_location_circle';

  final Rx<LatLng?> currentLocation = Rx<LatLng?>(null);
  final RxString currentAddress = ''.obs;

  final Rx<LatLng?> pickupLocation = Rx<LatLng?>(null);
  final RxString pickupAddress = ''.obs;

  final RxList<LocationSearchResult> searchResults = <LocationSearchResult>[].obs;
  final Rx<LatLng?> selectedLocation = Rx<LatLng?>(null);
  final RxString selectedAddress = ''.obs;
  final RxBool isSearching = false.obs;

  final RxList<AdditionalStop> additionalStops = <AdditionalStop>[].obs;
  final RxInt maxAdditionalStops = 2.obs;

  final Rx<TripModel?> activeTrip = Rx<TripModel?>(null);

  final RxBool isLoading = false.obs;
  final TextEditingController searchController = TextEditingController();

  final LocationService _locationService = LocationService.to;

  Timer? _searchDebounceTimer;

  final RxBool isPickupConfirmed = false.obs;
  final RxBool isDestinationConfirmed = false.obs;

  final RxString currentTripId = ''.obs;
  final RxList<String> actionHistory = <String>[].obs;
  final RxString currentPinAddress = ''.obs;

  bool _isDisposed = false;

  final Rx<LatLng?> driverLocation = Rx<LatLng?>(null);

  final RxList<Polyline> polylines = <Polyline>[].obs;
  LatLngBounds? _currentTripBounds;
  final RxString userRole = 'rider'.obs;

  /// ✅ متغيرات للتحسين
  bool _riderTrackingSetup = false;
  Worker? _riderLocationWorker;

  @override
  void onInit() {
    super.onInit();
    _initializeMap();
    _setupEnhancedListeners();
    _setupRiderLocationTracking();
  }

  @override
  void onClose() {
    _isDisposed = true;
    _mapMovementTimer?.cancel();
    _searchDebounceTimer?.cancel();
    _riderLocationWorker?.dispose();
    mapController.dispose();
    searchController.dispose();
    super.onClose();
  }

  /// ✅ تحديث موقع الراكب - محسّن بفلترة التغييرات
  void updateRiderLocation(LatLng location) {
    if (_isDisposed) return;
    
    final user = AuthController.to.currentUser.value;
    if (user == null || user.isDriver) return;

    // ✅ فلترة التغييرات الصغيرة
    if (currentLocation.value != null) {
      final distance = const Distance().as(
        LengthUnit.Meter,
        currentLocation.value!,
        location,
      );
      if (distance < 2.0) return;
    }

    currentLocation.value = location;

    // ✅ Firestore sync (fire and forget)
    try {
      final uid = user.id;
      if (uid.isNotEmpty) {
        FirebaseFirestore.instance.collection('users').doc(uid).set({
          'currentLocation': {
            'latitude': location.latitude,
            'longitude': location.longitude,
          },
          'additionalData': {
            'currentLat': location.latitude,
            'currentLng': location.longitude,
            'lastLocationUpdate': FieldValue.serverTimestamp(),
          },
          'lastSeen': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (_) {}

    _removeMarkersByIdPattern('driver_car');
    _removeMarkersByIdPattern('driverCar_');
   
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isDisposed) {
        TripMarkersManager.updateRiderLocationMarker(
          markers: markers,
          riderLocation: location,
        );
      }
    });
  }

  /// ✅ تحديث موقع السائق - محسّن بفلترة التغييرات
  void updateDriverLocation(LatLng location,
      {double bearing = 0.0, String? tripId, TripModel? trip}) {
    if (_isDisposed) return;

    if (driverLocation.value != null) {
      final distance = const Distance().as(
        LengthUnit.Meter,
        driverLocation.value!,
        location,
      );
      if (distance < 2.0 && (bearing - (driverLocation.value?.latitude ?? 0.0)).abs() < 5.0) {
        return;
      }
    }

    driverLocation.value = location;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_isDisposed) return;
      
      if (tripId != null && tripId.isNotEmpty) {
        TripMarkersManager.updateDriverCarMarker(
          markers: markers,
          tripId: tripId,
          driverLocation: location,
          bearing: bearing,
        );
        
        if (trip != null && _currentTripBounds != null) {
          _calculateAndFitBounds(trip, location);
        }
      } else {
        updateDriverLocationMarker(location, bearing: bearing);
      }
    });
  }

  /// ✅ تفعيل تتبع موقع الراكب - Worker واحد فقط
  void _setupRiderLocationTracking() {
    if (_riderTrackingSetup) return;

    final user = AuthController.to.currentUser.value;
    if (user == null || user.isDriver) return;

    _riderLocationWorker = ever(
      LocationService.to.currentLocation,
      (LatLng? newLocation) {
        if (newLocation != null && !_isDisposed) {
          updateRiderLocation(newLocation);
        }
      },
    );

    _riderTrackingSetup = true;
  }

  /// ✅ إعداد الخريطة لعرض الرحلة من جانب السائق
  void setupDriverTripView(TripModel trip, LatLng? driverCurrentLocation,
      {double bearing = 0.0}) {
    if (_isDisposed) return;

    if (!isMapReady.value) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (isMapReady.value && !_isDisposed) {
          setupDriverTripView(trip, driverCurrentLocation, bearing: bearing);
        }
      });
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_isDisposed) return;

      try {
        polylines.clear();

        TripMarkersManager.setupTripMarkers(
          markers: markers,
          trip: trip,
          driverLocation: driverCurrentLocation,
          driverBearing: bearing,
          isDriverView: true,
        );

        _calculateAndFitBounds(trip, driverCurrentLocation);
        
        Future.delayed(const Duration(milliseconds: 300), () {
          if (!_isDisposed) fitBoundsToDriverTrip();
        });
      } catch (e) {
        _logDebug('❌ Error in setupDriverTripView: $e');
      }
    });
  }

  /// ✅ إعداد الخريطة لعرض الرحلة من جانب الراكب
  void setupRiderTripView(TripModel trip, LatLng? riderCurrentLocation,
      {LatLng? driverLocation, double driverBearing = 0.0}) {
    if (_isDisposed) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_isDisposed) return;

      polylines.clear();

      TripMarkersManager.setupTripMarkers(
        markers: markers,
        trip: trip,
        riderLocation: riderCurrentLocation,
        driverLocation: driverLocation,
        driverBearing: driverBearing,
        isDriverView: false,
      );

      _calculateAndFitBounds(trip, driverLocation ?? riderCurrentLocation);
      
      Future.delayed(const Duration(milliseconds: 300), () {
        if (!_isDisposed) fitBoundsToDriverTrip();
      });
    });
  }

  Future<void> _initializeMap() async {
    if (_isMapInitialized) return;

    isLoading.value = true;
    try {
      LatLng? location = await _locationService.getCurrentLocation();
      if (_isDisposed) return;

      if (location != null) {
        currentLocation.value = location;
        mapCenter.value = location;
        currentAddress.value = _locationService.currentAddress.value;
        
        final user = AuthController.to.currentUser.value;
        
        if (user != null && user.isRider) {
          _updateRiderCurrentLocationMarker(location);
        } else if (user != null && user.isDriver && activeTrip.value == null) {
          updateDriverLocationMarker(location);
        }

        moveToLocation(location);
        isMapReady.value = true;
        _isMapInitialized = true;
      } else {
        showErrorSnackbar("خطأ", "الموقع غير متاح حالياً");
      }
    } catch (e) {
      _logDebug('خطأ في تهيئة الخريطة: $e');
      showErrorSnackbar("خطأ", 'تعذر تحميل الخريطة');
    } finally {
      if (!_isDisposed) {
        isLoading.value = false;
      }
    }
  }

  void _updateRiderCurrentLocationMarker(LatLng location) {
    TripMarkersManager.updateRiderLocationMarker(
      markers: markers,
      riderLocation: location,
    );
  }

  void _addPinMarker({
    required LatLng location,
    required MarkerType markerType,
    required String id,
    String? label,
    String? number,
    Color? color,
  }) {
    final newMarker = MapMarkerService.createMarker(
      type: markerType,
      location: location,
      id: id,
      label: label,
      number: number,
      color: color ?? PinColors.getColorForStep(markerType.name),
    );
    MapMarkerService.updateMarkerInList(markers, newMarker);
  }

  void updateDriverLocationMarker(LatLng location, {double bearing = 0.0}) {
    if (_isDisposed) return;

    markers.removeWhere((m) {
      if (m.key is ValueKey) {
        final k = (m.key as ValueKey).value.toString();
        return k == 'driver_car' || k.contains('driverCar_') || k.startsWith('driver_car');
      }
      return false;
    });
   
    final newMarker = MapMarkerService.createMarker(
      type: MarkerType.driverCar,
      location: location,
      id: 'driver_car',
      bearing: bearing,
    );

    markers.add(newMarker);
    markers.refresh();
  }

  void removePickupLocation() {
    isPickupConfirmed.value = false;
    currentAddress.value = '';
    MapMarkerService.removeMarkerFromList(markers, 'pickup_point');
    showSuccessSnackbar('تم حذف نقطة الانطلاق', 'اختر نقطة جديدة من الخريطة');
    Future.delayed(const Duration(milliseconds: 300), () {
      startLocationSelection('pickup');
    });
  }

  void removeDestinationLocation() {
    isDestinationConfirmed.value = false;
    selectedLocation.value = null;
    selectedAddress.value = '';
    MapMarkerService.removeMarkerFromList(markers, 'destination_point');
    showSuccessSnackbar('تم حذف نقطة الوصول', 'اختر نقطة جديدة من الخريطة');
    Future.delayed(const Duration(milliseconds: 300), () {
      startLocationSelection('destination');
    });
  }

  Future<void> confirmPickupLocation(LatLng location, String address) async {
    if (_isDisposed) return;
    
    pickupLocation.value = location;
    pickupAddress.value = address;
    currentAddress.value = address;
    isPickupConfirmed.value = true;
    actionHistory.add('pickup');

    _removeMarkersByIdPattern('pickup_point');

    _addPinMarker(
      location: location,
      markerType: MarkerType.pickup,
      id: 'pickup_point',
      label: 'انطلاق',
      number: '1',
      color: PinColors.getColorForStep('pickup'),
    );

    currentStep.value = 'none';
    showSuccessSnackbar('تم تثبيت نقطة الانطلاق', 'يمكنك الآن اختيار نقطة الوصول');
    
    if (!isDestinationConfirmed.value && selectedLocation.value == null) {
      await Future.delayed(const Duration(milliseconds: 500));
      if (!_isDisposed) {
        startLocationSelection('destination');
      }
    }
  }

  Future<void> confirmDestinationLocation(LatLng location, String address) async {
    if (_isDisposed) return;
    
    selectedLocation.value = location;
    selectedAddress.value = address;
    isDestinationConfirmed.value = true;
    actionHistory.add('destination');

    _removeMarkersByIdPattern('destination_point');

    _addPinMarker(
      location: location,
      markerType: MarkerType.destination,
      id: 'destination_point',
      label: 'وصول',
      number: '2',
      color: PinColors.getColorForStep('destination'),
    );
    
    currentStep.value = 'none';
  }

  Future<void> _confirmAdditionalStop(LatLng location, String address) async {
    if (_isDisposed || additionalStops.length >= maxAdditionalStops.value) {
      showErrorSnackbar('لا يمكن إضافة المزيد من نقاط التوقف',
          'الحد الأقصى هو ${maxAdditionalStops.value}');
      return;
    }

    final int stopNumber = additionalStops.length + 3;
    final String stopId = 'stop_${DateTime.now().millisecondsSinceEpoch}';
    final AdditionalStop newStop = AdditionalStop(
      id: stopId,
      location: location,
      address: address,
      stopNumber: stopNumber,
    );
    additionalStops.add(newStop);
    actionHistory.add('stop_${newStop.id}');

    _updateStopsMarkers();
    currentStep.value = 'none';
  }

  void _updateStopsMarkers() {
    _removeMarkersByIdPattern('additional_stop_');

    for (int i = 0; i < additionalStops.length; i++) {
      final stop = additionalStops[i];
      _addPinMarker(
        location: stop.location,
        markerType: MarkerType.additionalStop,
        id: 'additional_stop_${stop.id}',
        label: 'توقف',
        number: (i + 3).toString(),
        color: PinColors.getColorForStep('additional_stop'),
      );
    }
    markers.refresh();
  }

  Future<void> refreshCurrentLocation() async {
    isLoading.value = true;
    try {
      LatLng? location = await _locationService.getCurrentLocation();
      if (_isDisposed) return;
      
      if (location != null) {
        currentLocation.value = location;
        _updateRiderCurrentLocationMarker(location);
        moveToLocation(location, zoom: 16.0);
      } else {
        showErrorSnackbar("خطاء", 'تعذر تحديث الموقع الحالي');
      }
    } finally {
      if (!_isDisposed) isLoading.value = false;
    }
  }

  bool undoLastAction() {
    if (actionHistory.isEmpty) return false;

    final lastAction = actionHistory.removeLast();

    if (lastAction.startsWith('stop_')) {
      final stopId = lastAction.replaceFirst('stop_', '');
      additionalStops.removeWhere((stop) => stop.id == stopId);
      MapMarkerService.removeMarkerFromList(markers, 'additional_stop_$stopId');
      _updateStopsMarkers();
    } else if (lastAction == 'destination') {
      isDestinationConfirmed.value = false;
      selectedLocation.value = null;
      selectedAddress.value = '';
      MapMarkerService.removeMarkerFromList(markers, 'destination_point');
    } else if (lastAction == 'pickup') {
      isPickupConfirmed.value = false;
      pickupLocation.value = null;
      pickupAddress.value = '';
      MapMarkerService.removeMarkerFromList(markers, 'pickup_point');
    }

    markers.refresh();
    return true;
  }

  void clearMap() {
    actionHistory.clear();
    MapMarkerService.clearAllMarkers(markers);
    selectedLocation.value = null;
    selectedAddress.value = '';
    isPickupConfirmed.value = false;
    isDestinationConfirmed.value = false;
    currentStep.value = 'none';
    showConfirmButton.value = false;
    additionalStops.clear();
    searchController.clear();
    
    if (currentLocation.value != null) {
      _updateRiderCurrentLocationMarker(currentLocation.value!);
    }
    polylines.clear();
    markers.refresh();
  }

  /// ✅ معالج حركة الخريطة - محسّن
  void _onMapMovement() {
    if (_isDisposed || currentStep.value == 'none') return;
    _mapMovementTimer?.cancel();

    isMapMoving.value = true;
    showConfirmButton.value = false;
    currentPinAddress.value = 'جاري تحديد الموقع...';

    _mapMovementTimer = Timer(const Duration(milliseconds: 300), () async {
      if (_isDisposed || currentStep.value == 'none') return;

      final currentCenter = mapController.camera.center;
      final address = await _locationService.getAddressFromLocation(currentCenter);

      if (_isDisposed || currentStep.value == 'none') return;

      currentPinAddress.value = address.isNotEmpty ? address : 'الموقع الحالي على الخريطة';
      showConfirmButton.value = true;
      centerPinLocation.value = currentCenter;
      isMapMoving.value = false;
    });
  }

  void _removeMarkersByIdPattern(String pattern) {
    markers.removeWhere((m) => m.key.toString().contains(pattern));
  }

  void startLocationSelection(String step) {
    if (_isDisposed) return;
    currentStep.value = step;
    showConfirmButton.value = false;
    currentPinAddress.value = '';

    LatLng? targetLocation;
    double targetZoom = 16.5;

    if (step == 'pickup' && currentLocation.value != null) {
      targetLocation = currentLocation.value;
    } else if (step == 'destination' && selectedLocation.value != null) {
      targetLocation = selectedLocation.value;
    } else {
      targetLocation = mapCenter.value;
    }

    if (targetLocation != null) {
      moveToLocation(targetLocation, zoom: targetZoom);
    }

    Future.delayed(const Duration(milliseconds: 300), () {
      if (!_isDisposed && currentStep.value == step) {
        _onMapMovement();
      }
    });
  }

  void _setupEnhancedListeners() {
    debounce(mapCenter, (LatLng center) {
      if (!_isDisposed) {
        _onMapMovement();
      }
    }, time: const Duration(milliseconds: 300));
  }

  Future<void> confirmPinLocation() async {
    if (_isDisposed || currentStep.value == 'none' || isMapMoving.value) {
      return;
    }

    final LatLng pinLocation = mapController.camera.center;
    isLoading.value = true;
    showConfirmButton.value = false;

    try {
      String address = currentPinAddress.value;
      if (address.isEmpty || address == 'جاري تحديد الموقع...') {
        address = await _locationService.getAddressFromLocation(pinLocation);
      }
      if (_isDisposed) return;

      switch (currentStep.value) {
        case 'pickup':
          await confirmPickupLocation(pinLocation, address);
          break;
        case 'destination':
          await confirmDestinationLocation(pinLocation, address);
          break;
        case 'additional_stop':
          await _confirmAdditionalStop(pinLocation, address);
          break;
      }
    } catch (e) {
      _logDebug('خطأ في تأكيد موقع الـ Pin: $e');
      showErrorSnackbar("خطاء", 'تعذر تحديد الموقع المطلوب');
    } finally {
      if (!_isDisposed) {
        isLoading.value = false;
      }
    }
  }

  void removeAdditionalStop(String stopId) {
    additionalStops.removeWhere((stop) => stop.id == stopId);
    _updateStopsMarkers();
    showSuccessSnackbar('تم حذف نقطة التوقف', 'تم تحديث المسار');
  }

  void moveToLocation(LatLng location, {double zoom = 16.0}) async {
    if (_isDisposed) return;

    if (!isMapReady.value) {
      await Future.delayed(const Duration(milliseconds: 400));
    }

    try {
      mapController.move(location, zoom);
    } catch (e) {
      // Silent fail
    }
  }

  void resetMapToInitialState() {
    clearMap();
    _isMapInitialized = false;
    isMapReady.value = false;
    _initializeMap();
  }

  clearTripMarkersKeepUserLocation() {
    actionHistory.clear();
    Marker? userLocationMarker;
    try {
      userLocationMarker = markers.firstWhereOrNull((m) {
        if (m.key is ValueKey) {
          final key = (m.key as ValueKey).value.toString();
          return key.contains('riderLocationCircle') || key == 'rider';
        }
        return false;
      });
    } catch (_) {}

    markers.clear();
    polylines.clear();

    if (userLocationMarker != null) {
      markers.add(userLocationMarker);
    } else if (currentLocation.value != null) {
      _updateRiderCurrentLocationMarker(currentLocation.value!);
    }

    selectedLocation.value = null;
    selectedAddress.value = '';
    isPickupConfirmed.value = false;
    isDestinationConfirmed.value = false;
    currentStep.value = 'none';
    additionalStops.clear();
  }

  void keepMapAlive() {}

  void clearAllLocationMarkers() {
    MapMarkerService.clearAllMarkers(markers);
  }
  
  void animatedMapMove(LatLng destLocation, double destZoom, TickerProvider vsync) {
    if (currentLocation.value == null) return;

    final current = currentLocation.value!;
    final distanceMoved = const Distance().as(LengthUnit.Meter, current, destLocation);

    if (distanceMoved < 5) return;

    final double effectiveZoom = (destZoom - mapZoom.value).abs() < 0.01 ? mapZoom.value : destZoom;

    final latTween = Tween<double>(begin: current.latitude, end: destLocation.latitude);
    final lngTween = Tween<double>(begin: current.longitude, end: destLocation.longitude);

    final controller = AnimationController(duration: const Duration(milliseconds: 800), vsync: vsync);
    final animation = CurvedAnimation(parent: controller, curve: Curves.easeInOut);

    controller.addListener(() {
      if (_isDisposed) {
        controller.stop();
        controller.dispose();
        return;
      }
      mapController.move(
        LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
        effectiveZoom,
      );
    });

    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed || status == AnimationStatus.dismissed) {
        controller.dispose();
      }
    });

    controller.forward();
  }

  void clearPickupLocation() {
    pickupLocation.value = null;
    pickupAddress.value = '';
    isPickupConfirmed.value = false;
    _removeMarkersByIdPattern('pickup_point');
  }

  void _calculateAndFitBounds(TripModel trip, LatLng? driverLocation) {
    final List<LatLng> points = [
      trip.pickupLocation.latLng,
      trip.destinationLocation.latLng,
      ...trip.additionalStops.map((s) => s.location),
      if (driverLocation != null) driverLocation,
    ];

    if (points.length > 1) {
      try {
        _currentTripBounds = LatLngBounds.fromPoints(points);
      } catch (_) {}
    }
  }

  void fitBoundsToDriverTrip() {
    if (_currentTripBounds == null || _isDisposed || !isMapReady.value) {
      return;
    }

    try {
      mapController.fitCamera(
        CameraFit.bounds(
          bounds: _currentTripBounds!,
          padding: const EdgeInsets.all(80.0),
          maxZoom: 17.0,
        ),
      );
    } catch (_) {}
  }

  void clearAllTripAndDriverMarkers() {
    if (_isDisposed) return;

    TripMarkersManager.clearAllTripMarkers(markers);

    markers.removeWhere((m) {
      if (m.key is ValueKey) {
        final k = (m.key as ValueKey).value.toString();
        return k == 'driver_car' || k.startsWith('driverCar_') || k.startsWith('driver_car_trip_');
      }
      return false;
    });

    markers.removeWhere((m) {
      if (m.key is ValueKey) {
        final k = (m.key as ValueKey).value.toString();
        return k.contains('riderLocationCircle');
      }
      return false;
    });

    polylines.clear();
    _currentTripBounds = null;
    selectedLocation.value = null;
    selectedAddress.value = '';
    isPickupConfirmed.value = false;
    isDestinationConfirmed.value = false;
    currentStep.value = 'none';
    additionalStops.clear();

    markers.refresh();
  }

  @override
  clearTripMarkers({String? tripId}) {
    if (_isDisposed) return;

    if (tripId != null && tripId.isNotEmpty) {
      TripMarkersManager.clearTripMarkers(markers, tripId);

      markers.removeWhere((m) {
        if (m.key is ValueKey) {
          final k = (m.key as ValueKey).value.toString();
          return k == 'driverCar_trip_$tripId';
        }
        return false;
      });
    } else {
      clearAllTripAndDriverMarkers();
    }

    polylines.clear();
    _currentTripBounds = null;
    markers.refresh();
  }

  Future<void> searchLocation(String query) async {
    if (_isDisposed || query.trim().isEmpty) return;

    isSearching.value = true;
    _searchDebounceTimer?.cancel();

    _searchDebounceTimer = Timer(const Duration(milliseconds: 500), () async {
      try {
        final results = await _locationService.searchLocation(query);
        if (!_isDisposed) {
          searchResults.value = results;
        }
      } catch (e) {
        searchResults.clear();
      } finally {
        if (!_isDisposed) {
          isSearching.value = false;
        }
      }
    });
  }

  void selectSearchResult(LocationSearchResult result) {
    if (_isDisposed) return;

    moveToLocation(result.latLng, zoom: 16.0);

    // حفظ العنوان لاستخدامه عند التثبيت
    currentPinAddress.value = result.address;
    
    // إظهار زر التأكيد ليتمكن المستخدم من التحرك والتثبيت
    showConfirmButton.value = true;

    // مسح نتائج البحث
    searchResults.clear();
    searchController.clear();
  }
  static void showErrorSnackbar(String title, String message) {
    Get.snackbar(
         title,
    message,
       snackPosition: SnackPosition.BOTTOM,
      backgroundColor: Colors.red,
      colorText: Colors.white,
      duration: const Duration(seconds: 3),
      margin: const EdgeInsets.all(16),
      borderRadius: 12,
    );
  }
  static void showSuccessSnackbar(String title, String message) {
  Get.snackbar(
    title,
    message,
    snackPosition: SnackPosition.BOTTOM,
    backgroundColor: Colors.green,
    colorText: Colors.white,
    duration: const Duration(seconds: 3),
    margin: const EdgeInsets.all(16),
    borderRadius: 12,
    icon: const Icon(Icons.check_circle, color: Colors.white),
  );
}

}
