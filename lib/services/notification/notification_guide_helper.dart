import 'package:basra_taksi/main.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'dart:io';
import 'notification_permission_guide.dart';

/// 🔔 خدمة فحص وعرض دليل الإشعارات
class NotificationGuideHelper {
  static Future<void> checkAndShow() async {
    try {
      final box = GetStorage();

      // لو عرضنا الدليل قبل كده - متعرضوش تاني
      if (box.read('notification_guide_completed') == true) {
        return;
      }

      // فحص إصدار Android
      if (Platform.isAndroid) {
        final deviceInfo = DeviceInfoPlugin();
        final androidInfo = await deviceInfo.androidInfo;
        final sdkInt = androidInfo.version.sdkInt;

        // لو Android 12+ (SDK 31+) - محتاجين نعرض الدليل
        if (sdkInt >= 31) {
          // انتظر ثانية واحدة بعد فتح التطبيق
          await Future.delayed(const Duration(seconds: 1));

          // عرض الدليل
          Get.to(
            () => const NotificationPermissionGuide(),
            transition: Transition.fadeIn,
            duration: const Duration(milliseconds: 300),
          );
        } else {
          // Android 11 وأقل - مش محتاجين الدليل
          box.write('notification_guide_completed', true);
        }
      }
    } catch (e) {
      // لو حصل خطأ - متعطلش التطبيق
      logger.w('⚠️ Error checking notification guide: $e');
    }
  }

  /// عرض الدليل يدوياً من الإعدادات
  static Future<void> showManually() async {
    await Get.to(
      () => const NotificationPermissionGuide(),
      transition: Transition.fadeIn,
    );
  }

  /// إعادة تعيين (للاختبار فقط)
  static void reset() {
    GetStorage().remove('notification_guide_completed');
  }
}
