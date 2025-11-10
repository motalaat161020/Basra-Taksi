import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';
import 'map_singleton_service.dart';

/// 🛡️ مساعد للتحقق من صحة الموقع الجغرافي
class LocationValidator {
  /// ✅ التحقق من موقع واحد
  static bool validateLocation(LatLng location, {String? locationName}) {
    final isAllowed = MapService.isLocationAllowed(location);
    
    if (!isAllowed) {
      Get.snackbar(
        '⚠️ خارج منطقة الخدمة',
        locationName != null
            ? 'الموقع "$locationName" خارج نطاق الخدمة.\nنحن نخدم فقط محافظة البصرة.'
            : 'هذا الموقع خارج نطاق الخدمة. نحن نخدم فقط محافظة البصرة.',
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 4),
      );
    }
    
    return isAllowed;
  }

  /// ✅ التحقق من نقطتي الانطلاق والوصول معاً
  static bool validateTrip({
    required LatLng pickup,
    required LatLng destination,
    String? pickupName,
    String? destinationName,
  }) {
    final pickupAllowed = MapService.isLocationAllowed(pickup);
    final destAllowed = MapService.isLocationAllowed(destination);

    if (!pickupAllowed && !destAllowed) {
      Get.snackbar(
        '⚠️ خارج منطقة الخدمة',
        'كلا الموقعين خارج نطاق الخدمة.\nنحن نخدم فقط محافظة البصرة.',
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 4),
      );
      return false;
    }

    if (!pickupAllowed) {
      Get.snackbar(
        '⚠️ نقطة الانطلاق خارج الخدمة',
        pickupName != null
            ? 'نقطة الانطلاق "$pickupName" خارج نطاق خدماتنا.'
            : 'نقطة الانطلاق خارج نطاق الخدمة.',
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 4),
      );
      return false;
    }

    if (!destAllowed) {
      Get.snackbar(
        '⚠️ نقطة الوصول خارج الخدمة',
        destinationName != null
            ? 'نقطة الوصول "$destinationName" خارج نطاق خدماتنا.'
            : 'نقطة الوصول خارج نطاق الخدمة.',
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 4),
      );
      return false;
    }

    return true;
  }

  /// 🌍 التحقق من موقع المستخدم الحالي مع رسالة
  static Future<bool> validateCurrentLocation() async {
    final isAllowed = await MapService.checkCurrentLocation();
    
    if (!isAllowed) {
      Get.snackbar(
        '⚠️ خارج منطقة الخدمة',
        'موقعك الحالي خارج نطاق خدماتنا.\nنحن نخدم حالياً محافظة البصرة فقط.',
        snackPosition: SnackPosition.TOP,
        duration: const Duration(seconds: 5),
      );
    }
    
    return isAllowed;
  }
}
