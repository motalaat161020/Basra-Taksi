import 'dart:async';
import 'package:basra_taksi/views/rider/edit_trip_widgets/BottomEditCard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';
import 'package:basra_taksi/controllers/my_map_controller.dart';
import 'package:basra_taksi/controllers/trip_controller.dart';
import 'package:basra_taksi/main.dart';

import 'package:basra_taksi/models/trip_model.dart';
import 'package:basra_taksi/services/location_service.dart';
import 'package:basra_taksi/services/map_services/map_singleton_service.dart'; 
 import 'package:basra_taksi/views/rider/edit_trip_widgets/map_center_pin.dart';
import 'package:basra_taksi/views/rider/rider_widgets/go_to_my_current_location.dart';
import 'package:basra_taksi/views/rider/rider_widgets/pin_color.dart';
import 'package:basra_taksi/views/rider/rider_widgets/pin_painter.dart';



class EditTripLocationView extends StatefulWidget {
  const EditTripLocationView({super.key});

  @override
  State<EditTripLocationView> createState() => _EditTripLocationViewState();
}

class _EditTripLocationViewState extends State<EditTripLocationView> {
  final TripController tripController = Get.find();
  final MyMapController mapController = Get.find<MyMapController>();
  final LocationService locationService = LocationService.to;

  late TripModel originalTrip;
  final RxList<AdditionalStop> _additionalStops = <AdditionalStop>[].obs;
  final Rx<LocationPoint?> _destination = Rx<LocationPoint?>(null);
  final RxString currentStep = 'none'.obs;
  final RxBool isSubmitting = false.obs;
  final RxString centerAddress = '...'.obs;
  final RxBool isFetchingAddress = false.obs;
  final RxBool isMapMoving = false.obs;
  final RxBool isLoading = false.obs;
  final RxMap<int, int> stopWaitingTimes = <int, int>{}.obs;
  // final DraggableScrollableController _sheetController = DraggableScrollableController(); // لم نعد بحاجتها
  final RxInt tripWaitingTime = 0.obs;
  Timer? _debounce;

  final Rx<LatLng?> _lastStableCenter = Rx<LatLng?>(null);
  final RxBool _isCardExpanded = false.obs; // ✅ متغير جديد للتحكم في توسيع الكارد

  @override
  void initState() {
    super.initState();
    originalTrip = Get.arguments['trip'] as TripModel;
    _destination.value = originalTrip.destinationLocation;
    _additionalStops.assignAll(originalTrip.additionalStops.take(2).toList());
    tripWaitingTime.value = originalTrip.waitingTime ?? 0;

    currentStep.listen((step) {
      if (step != 'none') {
        _isCardExpanded.value = true; // ✅ توسيع الكارد عند بدء التعديل
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _initializeMapForStep(step);
        });
      } else {
        _isCardExpanded.value = false; // ✅ إرجاع الكارد لوضعه الأصلي
        _rebuildMarkers();
      }
    });

    mapController.mapController.mapEventStream.listen((event) {
      if (event is MapEventMoveEnd && mounted && currentStep.value != 'none') {
        final center = mapController.mapController.camera.center;
        mapController.mapCenter.value = center;
        _lastStableCenter.value = center;
        _onMapMove(center);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_destination.value != null) {
        final destLatLng = _destination.value!.latLng;
        mapController.mapController.move(destLatLng, 15);
        mapController.mapCenter.value = destLatLng;
        _lastStableCenter.value = destLatLng;
        _rebuildMarkers();
      } else {
        _initializeMapToCurrentUserLocation();
      }
    });
  }

  void _initializeMapForStep(String step) {
    LatLng? targetLocation;

    if (step == 'destination' && _destination.value != null) {
      targetLocation = _destination.value!.latLng;
    } else if (step.startsWith('edit_stop_')) {
      int idx = int.parse(step.split('_').last);
      if (idx < _additionalStops.length) {
        targetLocation = _additionalStops[idx].location;
      }
    }

    if (targetLocation != null) {
      mapController.mapController.move(targetLocation, 15);
      mapController.mapCenter.value = targetLocation;
      _lastStableCenter.value = targetLocation;

      Future.delayed(const Duration(milliseconds: 300), () {
        _onMapMove(targetLocation!);
      });
    }
  }

  Future<void> _initializeMapToCurrentUserLocation() async {
    try {
      final userLocation = await locationService.getCurrentLocation();
      if (userLocation != null && mounted) {
        mapController.mapController.move(userLocation, 15);
        mapController.mapCenter.value = userLocation;
        _lastStableCenter.value = userLocation;

        Future.delayed(const Duration(milliseconds: 300), () {
          _onMapMove(userLocation);
        });
      }
    } catch (e) {
      logger.e('Failed to get initial user location: $e');
    }
  }

  void _onMapMove(LatLng center) {
    if (currentStep.value == 'none') return;

    centerAddress.value =
    '${center.latitude.toStringAsFixed(4)}, ${center.longitude.toStringAsFixed(4)}';
    isMapMoving.value = true;

    _debounce?.cancel();

    _debounce = Timer(const Duration(milliseconds: 150), () async {
      if (!mounted || currentStep.value == 'none') return;

      isFetchingAddress.value = true;
      try {
        final address =
        await locationService.getAddressFromLocation(center).timeout(
              const Duration(seconds: 2),
              onTimeout: () => 'موقع على الخريطة',
            );

        if (mounted && currentStep.value != 'none') {
          centerAddress.value = address.isNotEmpty ? address : 'موقع محدد';
        }
      } catch (e) {
        if (mounted && currentStep.value != 'none') {
          centerAddress.value = 'موقع محدد على الخريطة';
        }
      } finally {
        if (mounted) {
          isFetchingAddress.value = false;
          isMapMoving.value = false;
        }
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _rebuildMarkers() { // تم تغيير الاسم إلى _rebuildMarkers ليتناسب مع convention التسمية
    mapController.markers.removeWhere((m) {
      if (m.key is ValueKey) {
        final key = (m.key as ValueKey).value.toString();
        return key == 'destination' ||
            key == 'pickup_point' ||
            key.startsWith('stop') ||
            key.startsWith('additional_stop_') ||
            key.contains('pickup') ||
            key.contains('destination') ||
            key.contains('stop');
      }
      return false;
    });

    final pickupMarker = Marker(
      key: const ValueKey('pickup_point'),
      point: originalTrip.pickupLocation.latLng,
      width: 80,
      height: 80,
      child: EnhancedPinWidget(
        color: PinColors.getColorForStep('pickup'),
        label: 'انطلاق',
        number: '1',
        showLabel: true,
        size: 30,
      ),
    );
    mapController.markers.add(pickupMarker);

    if (_destination.value != null) {
      final destMarker = Marker(
        key: const ValueKey('destination'),
        point: _destination.value!.latLng,
        width: 80,
        height: 80,
        child: EnhancedPinWidget(
          color: PinColors.getColorForStep('destination'),
          label: 'وصول',
          number: '${_additionalStops.length + 2}',
          showLabel: true,
          size: 30,
        ),
      );
      mapController.markers.add(destMarker);
    }

    for (int i = 0; i < _additionalStops.length; i++) {
      final stop = _additionalStops[i];
      final stopMarker = Marker(
        key: ValueKey('stop_${stop.id}'),
        point: stop.location,
        width: 80,
        height: 80,
        child: EnhancedPinWidget(
          color: PinColors.getColorForStep('additional_stop'),
          label: 'توقف ${i + 1}',
          number: '${i + 2}',
          showLabel: true,
          size: 30,
        ),
      );
      mapController.markers.add(stopMarker);
    }

    mapController.markers.refresh();
    logger.i(
        '✅ Markers rebuilt: pickup=1, destination=${_destination.value != null}, stops=${_additionalStops.length}');
  }

  Future<void> _confirmCurrentLocation() async {
    final center = _lastStableCenter.value;

    if (center == null) {
      Get.snackbar('خطأ', 'يرجى تحريك الخريطة قليلاً',
          backgroundColor: Colors.orange, colorText: Colors.white);
      return;
    }

    String finalAddress = centerAddress.value;

    if (finalAddress == '...' ||
        finalAddress.isEmpty ||
        finalAddress.contains('جاري') ||
        finalAddress.contains(',')) {
      isLoading.value = true;
      try {
        finalAddress =
        await locationService.getAddressFromLocation(center).timeout(
              const Duration(seconds: 2),
              onTimeout: () => 'موقع على الخريطة',
            );
      } catch (e) {
        finalAddress = 'موقع على الخريطة';
      } finally {
        isLoading.value = false;
      }
    }

    centerAddress.value = finalAddress;

    if (centerAddress.value == 'لم يتمكن من تحديد العنوان' ||
        centerAddress.value == '...') {
      centerAddress.value = 'الموقع المحدد على الخريطة';
    }

    try {
      isLoading.value = true;
      final center = _lastStableCenter.value!;
      final address = centerAddress.value;

      logger.i(
          '✅ Confirming location: ${center.latitude}, ${center.longitude} - $address');

      if (currentStep.value == 'destination') {
        _destination.value = LocationPoint(
            lat: center.latitude, lng: center.longitude, address: address);
        _rebuildMarkers();
        Get.snackbar('تم', 'تم تحديث الوجهة مؤقتاً',
            backgroundColor: Colors.green, colorText: Colors.white);
      } else if (currentStep.value == 'additional_stop') {
        if (_additionalStops.length >= 2) {
          Get.snackbar('تنبيه', 'لا يمكن إضافة أكثر من نقطتي توقف',
              backgroundColor: Colors.orange, colorText: Colors.white);
        } else {
          final newStop = AdditionalStop(
            location: center,
            address: address,
            stopNumber: _additionalStops.length + 2,
            id: 'stop_${DateTime.now().millisecondsSinceEpoch}',
          );
          _additionalStops.add(newStop);
          logger.i('✅ Added stop: ${newStop.id} - ${newStop.address}');
          _rebuildMarkers();
          Get.snackbar('تم', 'تمت إضافة نقطة توقف',
              backgroundColor: Colors.green, colorText: Colors.white);
        }
      } else if (currentStep.value.startsWith('edit_stop_')) {
        int idx = int.parse(currentStep.value.split('_').last);
        if (idx < _additionalStops.length) {
          final oldStop = _additionalStops[idx];
          _additionalStops[idx] =
              oldStop.copyWith(location: center, address: address);
          logger.i('✅ Updated stop $idx: ${_additionalStops[idx].address}');
          _rebuildMarkers();
          Get.snackbar('تم', 'تم تحديث نقطة التوقف',
              backgroundColor: Colors.green, colorText: Colors.white);
        }
      }

      currentStep.value = 'none';
      centerAddress.value = '...';
      _lastStableCenter.value = null;
    } catch (e) {
      logger.e('Error confirming location: $e');
      Get.snackbar('خطأ', 'حدث خطأ أثناء تثبيت الموقع',
          backgroundColor: Colors.red, colorText: Colors.white);
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _confirmChanges() async {
    if (_destination.value == null) {
      Get.snackbar('خطأ', 'يجب تحديد الوجهة الجديدة',
          backgroundColor: Colors.red, colorText: Colors.white);
      return;
    }

    if (currentStep.value != 'none') {
      Get.snackbar('تنبيه', 'يرجى إنهاء التعديل الحالي قبل الحفظ',
          backgroundColor: Colors.orange, colorText: Colors.white);
      return;
    }

    try {
      isSubmitting.value = true;

      logger.i('💾 Saving changes...');
      logger.i('   - New destination: ${_destination.value!.address}');
      logger.i('   - Stops count: ${_additionalStops.length}');

      final newAdditionalStops = _additionalStops.map((stop) {
        logger.i('   - Stop ${stop.stopNumber}: ${stop.address}');
        return stop.toMap();
      }).toList();

      final success = await tripController.updateTripDestination(
        tripId: originalTrip.id,
        newDestination: _destination.value!,
        newAdditionalStops:
        newAdditionalStops.isEmpty ? null : newAdditionalStops,
        newWaitingTime: tripWaitingTime.value, // أرسل أي قيمة حتى لو 0
      );

      if (success && mounted) {
        logger.i('✅ Changes saved successfully');
        await Future.delayed(const Duration(milliseconds: 500));
        Get.back(result: true); // ✅ العودة لشاشة تتبع الرحلة
      } else {
        logger.w('⚠️ Failed to save changes');
      }
    } catch (e) {
      logger.e('❌ Error confirming changes: $e');
      Get.snackbar('خطأ', 'فشل تحديث المسار، يرجى المحاولة مرة أخرى',
          backgroundColor: Colors.red, colorText: Colors.white);
    } finally {
      if (mounted) isSubmitting.value = false;
    }
  }

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];

    markers.add(Marker(
      width: 70,
      height: 70,
      point: originalTrip.pickupLocation.latLng,
      child: EnhancedPinWidget(
          color: PinColors.getColorForStep('pickup'),
          label: "انطلاق",
          number: '1',
          showLabel: true,
          size: 30),
    ));

    for (int i = 0; i < _additionalStops.length; i++) {
      final stop = _additionalStops[i];
      markers.add(Marker(
        width: 70,
        height: 70,
        point: stop.location,
        child: EnhancedPinWidget(
            color: PinColors.getColorForStep('additional_stop'),
            label: "توقف ${i + 1}",
            number: '${i + 2}',
            showLabel: true,
            size: 30),
      ));
    }

    if (_destination.value != null) {
      markers.add(Marker(
        width: 70,
        height: 70,
        point: _destination.value!.latLng,
        child: EnhancedPinWidget(
            color: PinColors.getColorForStep('destination'),
            label: "وصول",
            number: '${_additionalStops.length + 2}',
            showLabel: true,
            size: 30),
      ));
    }

    return markers;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text('تعديل مسار الرحلة',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: const Color(0xFF2E7D32),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
            onPressed: () => Get.back()),
      ),
      body: Stack(
        children: [
          Obx(() => QuickMap.forEditing(
            mapController.mapController,
            mapController.mapCenter.value,
            _buildMarkers(),
                (camera, hasGesture) {
              if (hasGesture && mounted && currentStep.value != 'none') {
                mapController.mapCenter.value = camera.center;
                _onMapMove(camera.center);
              }
            },
          )),
          GoToMyLocationButton(onPressed: () {
            if (mapController.currentLocation.value != null) {
              mapController.mapController.move(
                mapController.currentLocation.value!,
                16.0,
              );
            }
          }),
          MapCenterPin(
              currentStep: currentStep, additionalStops: _additionalStops),

          Positioned(
            top: 16,
            right: 16,
            child: Obx(() {
              if (currentStep.value == 'none') return const SizedBox.shrink();
              return FloatingActionButton(
                heroTag: 'cancel_selection',
                backgroundColor: Colors.red,
                mini: true,
                onPressed: () {
                  currentStep.value = 'none';
                  centerAddress.value = '...';
                  _lastStableCenter.value = null;
                },
                child: const Icon(Icons.close, color: Colors.white, size: 20),
              );
            }),
          ),

          // ✅ استبدال DraggableScrollableSheet و LocationConfirmationPanel بـ BottomEditCard
          Obx(() => BottomEditCard(
            currentStep: currentStep,
            centerAddress: centerAddress,
            isLoading: isLoading,
            isMapMoving: isMapMoving,
            isFetchingAddress: isFetchingAddress,
            onConfirmLocation: _confirmCurrentLocation,
            additionalStops: _additionalStops,
            tripWaitingTime: tripWaitingTime,
            isSubmitting: isSubmitting,
            onConfirmChanges: _confirmChanges,
            onEditStop: (index) {
              currentStep.value = 'edit_stop_$index';
              // منطق الانتقال إلى النقطة على الخريطة
              if (index < _additionalStops.length) {
                final LatLng stopLocation = _additionalStops[index].location;
                mapController.mapController.move(stopLocation, 15);
                _lastStableCenter.value = stopLocation;
                _onMapMove(stopLocation);
              }
            },
            onDeleteStop: (index) {
              _additionalStops.removeAt(index);
              _rebuildMarkers();
              Get.snackbar('تم الحذف', 'تم حذف نقطة التوقف',
                  backgroundColor: Colors.red,
                  colorText: Colors.white);
            },
            isExpanded: _isCardExpanded.value, // تمرير حالة التوسيع
            onToggleExpand: (bool expand) {
              // لا نحتاج لـ onToggleExpand هنا لأن currentStep هو الذي يتحكم
            },
          )),
        ],
      ),
    );
  }
}