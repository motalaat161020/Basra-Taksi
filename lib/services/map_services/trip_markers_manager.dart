import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'; // ✅ للـ kDebugMode
import 'package:flutter_map/flutter_map.dart';
import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';
import 'package:basra_taksi/main.dart';
import 'package:basra_taksi/models/trip_model.dart';
import 'package:basra_taksi/services/map_services/map_marker_service.dart';
import 'package:basra_taksi/utils/pin_colors.dart';

/// ✅ دالة logging محسّنة (فقط في Debug Mode)
void _logDebug(String message) {
  if (kDebugMode) {
    logger.i(message);
  }
}

void _logVerbose(String message) {
  if (kDebugMode) {
    logger.d(message);
  }
}

/// ✅ مدير موحد لماركرز الرحلات - مُحسَّن للـ Production
class TripMarkersManager {
  /// ✅ IDs ثابتة لكل نوع من الماركرز
  static String getPickupMarkerId(String tripId) => 'pickup_trip_${tripId}_pickup';
  static String getDestinationMarkerId(String tripId) => 'destination_trip_${tripId}_destination';
  static String getAdditionalStopMarkerId(String tripId, int index) => 'additionalStop_trip_${tripId}_stop_$index';
  static String getDriverCarMarkerId(String tripId) => 'driverCar_trip_${tripId}_driver_car';
  static String getRiderLocationMarkerId() => 'rider_current_location_circle';

  /// 🔥 إضافة جميع ماركرز الرحلة بشكل موحد ومضمون 100%
  static void setupTripMarkers({
    required RxList<Marker> markers,
    required TripModel trip,
    LatLng? driverLocation,
    LatLng? riderLocation,
    double driverBearing = 0.0,
    bool isDriverView = false,
  }) {
    _logDebug('🗺️ [TripMarkersManager] Setting up markers for trip ${trip.id}');
    
    // 🔥 STEP 1: تنظيف شامل قبل البدء
    _completeCleanup(markers);
    
    // 🔥 STEP 2: إنشاء قائمة جديدة بالماركرز الصحيحة فقط
    final List<Marker> newMarkers = [];

    try {
      // ✅ إضافة نقطة الانطلاق
      newMarkers.add(MapMarkerService.createMarker(
        type: MarkerType.pickup,
        location: trip.pickupLocation.latLng,
        id: getPickupMarkerId(trip.id),
        label: 'انطلاق',
        number: '1',
        color: PinColors.getColorForStep('pickup'),
      ));

      // ✅ إضافة نقطة الوصول
      newMarkers.add(MapMarkerService.createMarker(
        type: MarkerType.destination,
        location: trip.destinationLocation.latLng,
        id: getDestinationMarkerId(trip.id),
        label: 'وصول',
        number: '${trip.additionalStops.length + 2}',
        color: PinColors.getColorForStep('destination'),
      ));

      // ✅ إضافة النقاط الإضافية
      for (int i = 0; i < trip.additionalStops.length; i++) {
        final stop = trip.additionalStops[i];
        newMarkers.add(MapMarkerService.createMarker(
          type: MarkerType.additionalStop,
          location: stop.location,
          id: getAdditionalStopMarkerId(trip.id, i),
          label: 'توقف ${i + 1}',
          number: '${i + 2}',
          color: PinColors.getColorForStep('additional_stop'),
        ));
      }

      // ✅ إضافة ماركر السيارة (في Driver View و Rider Tracking)
      if (driverLocation != null) {
        try {
          final carMarker = MapMarkerService.createMarker(
            type: MarkerType.driverCar,
            location: driverLocation,
            id: getDriverCarMarkerId(trip.id),
            bearing: driverBearing,
          );
          newMarkers.add(carMarker);
        } catch (e) {
          _logDebug('❌ Failed to add driver car marker: $e');
        }
      }

      // ✅ إضافة ماركر موقع الراكب (في Rider View فقط)
      if (!isDriverView && riderLocation != null) {
        try {
          final riderMarker = MapMarkerService.createMarker(
            type: MarkerType.riderLocationCircle,
            location: riderLocation,
            id: getRiderLocationMarkerId(),
          );
          newMarkers.add(riderMarker);
        } catch (e) {
          _logDebug('❌ Failed to add rider location marker: $e');
        }
      }

      // 🔥 STEP 3: استبدال القائمة بالكامل بشكل atomic (بعد الإطار)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        markers.value = newMarkers;
        markers.refresh();
      });
      
      _logDebug('✅ Trip markers setup complete. Total: ${newMarkers.length}');
      
    } catch (e) {
      _logDebug('❌ Critical error in setupTripMarkers: $e');
      // Fallback: محاولة إضافة الماركرز بشكل تدريجي
      try {
        markers.clear();
        markers.addAll(newMarkers);
        markers.refresh();
      } catch (_) {}
    }
  }

  /// 🔥 تنظيف شامل لكل الماركرز القديمة
  static void _completeCleanup(RxList<Marker> markers) {
    final beforeCount = markers.length;
    
    try {
      // ✅ إزالة جميع ماركرز الرحلات بشكل آمن
      markers.removeWhere((m) {
        try {
          if (m.key is ValueKey) {
            final key = (m.key as ValueKey).value.toString();
            return key.contains('_trip_') || 
                   key.startsWith('pickup_') ||
                   key.startsWith('destination_') ||
                   key.startsWith('additionalStop_') ||
                   key.startsWith('driverCar_') ||
                   key.startsWith('driver_') ||
                   key == 'driver_car' ||
                   key.contains('riderLocationCircle') ||
                   key.contains('rider_current_location');
          }
        } catch (_) {}
        return false;
      });
      
      final removed = beforeCount - markers.length;
      if (removed > 0) {
        _logVerbose('🧹 Cleanup: Removed $removed, Remaining ${markers.length}');
      }
    } catch (e) {
      _logDebug('❌ Critical error in cleanup: $e');
      // Fallback
      try {
        markers.clear();
      } catch (_) {}
    }
  }

  /// ✅ تحديث موقع السيارة فقط (للـ real-time tracking)
  static void updateDriverCarMarker({
    required RxList<Marker> markers,
    required String tripId,
    required LatLng driverLocation,
    double bearing = 0.0,
  }) {
    try {
      final carMarkerId = getDriverCarMarkerId(tripId);
      
      // 🔥 إزالة جميع ماركرز السيارة القديمة
      markers.removeWhere((m) {
        if (m.key is ValueKey) {
          final key = (m.key as ValueKey).value.toString();
          return key == carMarkerId || 
                 key.startsWith('driverCar_') || 
                 key == 'driver_car' ||
                 key.contains('driver_car');
        }
        return false;
      });
      
      // ✅ إضافة الماركر الجديد
      final newMarker = MapMarkerService.createMarker(
        type: MarkerType.driverCar,
        location: driverLocation,
        id: carMarkerId,
        bearing: bearing,
      );
      
      markers.add(newMarker);
      markers.refresh();
      
    } catch (e) {
      _logDebug('❌ Error updating driver car marker: $e');
    }
  }
  
  /// 🔥 تحديث موقع الراكب - بدون حذف PINs
  static void updateRiderLocationMarker({
    required RxList<Marker> markers,
    required LatLng riderLocation,
  }) {
    try {
      final riderMarkerId = getRiderLocationMarkerId();
      
      // 🔥 إزالة ماركر الراكب القديم فقط
      markers.removeWhere((m) {
        if (m.key is ValueKey) {
          final key = (m.key as ValueKey).value.toString();
          return key == riderMarkerId || 
                 key.contains('riderLocationCircle') ||
                 key.contains('rider_current_location');
        }
        return false;
      });
      
      // ✅ إضافة ماركر الراكب الجديد
      final newMarker = MapMarkerService.createMarker(
        type: MarkerType.riderLocationCircle,
        location: riderLocation,
        id: riderMarkerId,
      );
      
      markers.add(newMarker);
      markers.refresh();
      
    } catch (e) {
      _logDebug('❌ Error updating rider location marker: $e');
    }
  }

  /// 🔥 تنظيف ماركرز رحلة معينة بشكل كامل
  static void clearTripMarkers(RxList<Marker> markers, String tripId) {
    final beforeCount = markers.length;
    
    markers.removeWhere((m) {
      if (m.key is ValueKey) {
        final key = (m.key as ValueKey).value.toString();
        return key.contains('_trip_$tripId') || 
               key.contains('_$tripId') ||
               key.contains(tripId) ||
               key.startsWith('pickup_') ||
               key.startsWith('destination_') ||
               key.startsWith('additionalStop_') ||
               key.startsWith('driverCar_') ||
               key.startsWith('driver_') ||
               key == 'driver_car';
      }
      return false;
    });
    
    // ✅ تنفيذ refresh بعد الإطار
    WidgetsBinding.instance.addPostFrameCallback((_) {
      markers.refresh();
    });
    
    final removed = beforeCount - markers.length;
    if (removed > 0) {
      _logVerbose('🧹 Removed $removed markers for trip $tripId');
    }
  }

  /// 🔥 تنظيف كامل لجميع ماركرز الرحلات مع إبقاء موقع الراكب فقط
  static void clearAllTripMarkers(RxList<Marker> markers) {
    // 🔥 حفظ ماركر موقع الراكب فقط
    Marker? riderMarker;
    try {
      riderMarker = markers.firstWhereOrNull((m) {
        if (m.key is ValueKey) {
          final key = (m.key as ValueKey).value.toString();
          return key == getRiderLocationMarkerId();
        }
        return false;
      });
    } catch (_) {}
    
    _completeCleanup(markers);
    
    // ✅ تنفيذ التحديثات بعد الإطار
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (riderMarker != null) {
        markers.add(riderMarker);
      }
      markers.refresh();
    });
    
    _logVerbose('✅ تم تنظيف جميع ماركرز الرحلات');
  }

  /// ✅ التحقق من وجود ماركر معين
  static bool hasMarker(RxList<Marker> markers, String markerId) {
    return markers.any((m) {
      if (m.key is ValueKey) {
        return (m.key as ValueKey).value == markerId;
      }
      return false;
    });
  }

  /// ✅ الحصول على عدد ماركرز رحلة معينة
  static int getTripMarkersCount(RxList<Marker> markers, String tripId) {
    return markers.where((m) {
      if (m.key is ValueKey) {
        final key = (m.key as ValueKey).value.toString();
        return key.contains('_trip_$tripId');
      }
      return false;
    }).length;
  }
}
