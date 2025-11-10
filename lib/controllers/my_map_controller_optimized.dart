// // ✅ هذا ملف محسّن يحتوي على التعديلات الرئيسية
// // استبدل محتوى my_map_controller.dart بهذا الملف

// import 'dart:async';
// import 'package:flutter/material.dart';
// import 'package:flutter_map/flutter_map.dart';
// import 'package:get/get.dart';
// import 'package:latlong2/latlong.dart';
// import 'package:cloud_firestore/cloud_firestore.dart';
// import 'package:basra_taksi/controllers/auth_controller.dart';
// import 'package:basra_taksi/main.dart';
// import 'package:basra_taksi/models/trip_model.dart';
// import 'package:basra_taksi/services/location_service.dart';
// import 'package:basra_taksi/services/map_services/map_marker_service.dart';
// import 'package:basra_taksi/services/map_services/trip_markers_manager.dart';
// import 'package:basra_taksi/views/rider/rider_widgets/pin_color.dart';

// class MyMapController extends GetxController {
//   static MyMapController get to => Get.find();

//   final MapController mapController = MapController();

//   // ... باقي المتغيرات نفسها ...

//   /// ✅ تحديث موقع الراكب - محسّن بفلترة التغييرات
//   void updateRiderLocation(LatLng location) {
//     if (_isDisposed) return;
    
//     final user = AuthController.to.currentUser.value;
//     if (user == null || user.isDriver) return; // صامت - بدون لوج متكرر

//     // ✅ فحص التغيير الفعلي (تجنب التحديث غير الضروري)
//     if (currentLocation.value != null) {
//       final distance = const Distance().as(
//         LengthUnit.Meter,
//         currentLocation.value!,
//         location,
//       );
//       if (distance < 2.0) return; // تجاهل التحديثات < 2 متر
//     }

//     currentLocation.value = location;

//     // ✅ مزامنة مع Firestore (fire and forget - بدون await)
//     try {
//       final uid = user.id;
//       if (uid.isNotEmpty) {
//         FirebaseFirestore.instance.collection('users').doc(uid).set({
//           'currentLocation': {
//             'latitude': location.latitude,
//             'longitude': location.longitude,
//           },
//           'additionalData': {
//             'currentLat': location.latitude,
//             'currentLng': location.longitude,
//             'lastLocationUpdate': FieldValue.serverTimestamp(),
//           },
//           'lastSeen': FieldValue.serverTimestamp(),
//         }, SetOptions(merge: true));
//       }
//     } catch (_) {}

//     // 🔥 إزالة أي ماركر سيارة
//     _removeMarkersByIdPattern('driver_car');
//     _removeMarkersByIdPattern('driverCar_');
   
//     // ✅ تحديث موقع الراكب (بعد الإطار)
//     WidgetsBinding.instance.addPostFrameCallback((_) {
//       if (!_isDisposed) {
//         TripMarkersManager.updateRiderLocationMarker(
//           markers: markers,
//           riderLocation: location,
//         );
//       }
//     });
//   }

//   /// ✅ تحديث موقع السائق - محسّن بفلترة التغييرات
//   void updateDriverLocation(LatLng location,
//       {double bearing = 0.0, String? tripId, TripModel? trip}) {
//     if (_isDisposed) return;

//     // ✅ فحص التغيير الفعلي
//     if (driverLocation.value != null) {
//       final distance = const Distance().as(
//         LengthUnit.Meter,
//         driverLocation.value!,
//         location,
//       );
//       if (distance < 2.0 && (bearing - (driverLocation.value?.latitude ?? 0.0)).abs() < 5.0) {
//         return; // تجاهل التحديثات < 2 متر و < 5° زاوية
//       }
//     }

//     driverLocation.value = location;

//     WidgetsBinding.instance.addPostFrameCallback((_) {
//       if (_isDisposed) return;
      
//       if (tripId != null && tripId.isNotEmpty) {
//         TripMarkersManager.updateDriverCarMarker(
//           markers: markers,
//           tripId: tripId,
//           driverLocation: location,
//           bearing: bearing,
//         );
        
//         if (trip != null && _currentTripBounds != null) {
//           _calculateAndFitBounds(trip, location);
//         }
//       } else {
//         updateDriverLocationMarker(location, bearing: bearing);
//       }
//     });
//   }

//   /// ✅ تفعيل تتبع موقع الراكب - محسّن بWorker واحد فقط
//   bool _riderTrackingSetup = false;
//   Worker? _riderLocationWorker;
  
//   void _setupRiderLocationTracking() {
//     if (_riderTrackingSetup) return; // منع إعادة التفعيل

//     final user = AuthController.to.currentUser.value;
//     if (user == null || user.isDriver) return;

//     // ✅ استخدام ever مرة واحدة فقط
//     _riderLocationWorker = ever(
//       LocationService.to.currentLocation,
//       (LatLng? newLocation) {
//         if (newLocation != null && !_isDisposed) {
//           updateRiderLocation(newLocation);
//         }
//       },
//     );

//     _riderTrackingSetup = true;
//   }

//   @override
//   void onClose() {
//     _isDisposed = true;
//     _mapMovementTimer?.cancel();
//     _searchDebounceTimer?.cancel();
//     _riderLocationWorker?.dispose(); // ✅ إيقاف Worker
//     mapController.dispose();
//     searchController.dispose();
//     super.onClose();
//   }

//   /// ✅ معالج حركة الخريطة - محسّن
//   void _onMapMovement() {
//     if (_isDisposed || currentStep.value == 'none') return;
//     _mapMovementTimer?.cancel();

//     isMapMoving.value = true;
//     showConfirmButton.value = false;
//     currentPinAddress.value = 'جاري تحديد الموقع...';

//     _mapMovementTimer = Timer(const Duration(milliseconds: 300), () async {
//       if (_isDisposed || currentStep.value == 'none') return;

//       final currentCenter = mapController.camera.center;
//       final address = await _locationService.getAddressFromLocation(currentCenter);

//       if (_isDisposed || currentStep.value == 'none') return;

//       currentPinAddress.value = address.isNotEmpty ? address : 'الموقع الحالي على الخريطة';
//       showConfirmButton.value = true;
//       centerPinLocation.value = currentCenter;
//       isMapMoving.value = false;
//     });
//   }

//   // ... باقي الدوال بدون تغيير ...
// }
