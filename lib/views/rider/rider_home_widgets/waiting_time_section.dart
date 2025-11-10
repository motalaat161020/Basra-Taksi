// === بداية الكود الجديد لـ waiting_time_section.dart ===

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:basra_taksi/services/app_settings_service.dart'; // ✅ 1. استيراد الخدمة

class WaitingTimeSection extends StatelessWidget {
  final RxInt waitingTime;
  final VoidCallback onCalculateFare;

  const WaitingTimeSection({
    super.key,
    required this.waitingTime,
    required this.onCalculateFare,
  });

  @override
  Widget build(BuildContext context) {
    // ✅ 2. جلب نسخة من الخدمة للوصول إلى الإعدادات
    final AppSettingsService settingsService = Get.find<AppSettingsService>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'وقت الانتظار المتوقع',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        Obx(() {
          // ✅ 3. جلب سعر دقيقة الانتظار من الإعدادات
          // مع وضع قيمة افتراضية آمنة (0.0) في حال لم تكن محملة بعد
          final double costPerMinute = settingsService.currentSettings.value?.waitingMinuteCost ?? 0.0;

          return Row(
            children: [
              Expanded(
                  child: _buildWaitingTimeOption(
                      0, 'بدون انتظار', Icons.flash_on, costPerMinute)),
              const SizedBox(width: 8),
              Expanded(
                  child: _buildWaitingTimeOption(
                      5, '5 دقائق', Icons.schedule, costPerMinute)), // تم تصحيح الدقائق من 10 إلى 5
              const SizedBox(width: 8),
              Expanded(
                  child: _buildWaitingTimeOption(
                      10, '10 دقائق', Icons.access_time, costPerMinute)),
              const SizedBox(width: 8),
              Expanded(
                  child: _buildWaitingTimeOption(
                      15, '15 دقيقة', Icons.timer, costPerMinute)),
            ],
          );
        }),
      ],
    );
  }

  // ✅ 4. تعديل الدالة لتستقبل سعر الدقيقة
  Widget _buildWaitingTimeOption(int minutes, String label, IconData icon, double costPerMinute) {
    return GestureDetector(
      onTap: () {
        waitingTime.value = minutes;
        onCalculateFare();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2), // تعديل الـ padding قليلاً
        decoration: BoxDecoration(
          color: waitingTime.value == minutes
              ? Colors.orange.shade400
              : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: waitingTime.value == minutes
                ? Colors.orange.shade400
                : Colors.grey.shade200,
            width: 1.5,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center, // توسيط المحتوى
          children: [
            Icon(
              icon,
              size: 18,
              color: waitingTime.value == minutes
                  ? Colors.white
                  : Colors.grey.shade600,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: waitingTime.value == minutes
                    ? Colors.white
                    : Colors.grey.shade600,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            // ✅ 5. هنا يتم الحساب والعرض الفعلي
            if (minutes > 0) ...[
              const SizedBox(height: 2),
              Text(
                // المعادلة: (عدد الدقائق * سعر الدقيقة)
                '+${(minutes * costPerMinute).toStringAsFixed(0)} د.ع',
                style: TextStyle(
                  color: waitingTime.value == minutes
                      ? Colors.white70
                      : Colors.grey.shade500,
                  fontSize: 10, // تكبير الخط قليلاً
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// === نهاية الكود الجديد لـ waiting_time_section.dart ===