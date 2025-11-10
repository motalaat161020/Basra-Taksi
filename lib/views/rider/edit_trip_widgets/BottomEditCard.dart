import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:basra_taksi/models/trip_model.dart';
import 'package:basra_taksi/views/rider/edit_trip_widgets/edit_mode_buttons.dart';
import 'package:basra_taksi/views/rider/edit_trip_widgets/edit_stops_list.dart';
import 'package:basra_taksi/views/rider/edit_trip_widgets/edit_waiting_time_section.dart';

class BottomEditCard extends StatelessWidget {
  final RxString currentStep;
  final RxString centerAddress;
  final RxBool isLoading;
  final RxBool isMapMoving;
  final RxBool isFetchingAddress;
  final VoidCallback onConfirmLocation;
  final RxList<AdditionalStop> additionalStops;
  final RxInt tripWaitingTime;
  final RxBool isSubmitting;
  final VoidCallback onConfirmChanges;
  final Function(int) onEditStop;
  final Function(int) onDeleteStop;
  final bool isExpanded;
  final ValueChanged<bool> onToggleExpand;

  const BottomEditCard({
    super.key,
    required this.currentStep,
    required this.centerAddress,
    required this.isLoading,
    required this.isMapMoving,
    required this.isFetchingAddress,
    required this.onConfirmLocation,
    required this.additionalStops,
    required this.tripWaitingTime,
    required this.isSubmitting,
    required this.onConfirmChanges,
    required this.onEditStop,
    required this.onDeleteStop,
    required this.isExpanded,
    required this.onToggleExpand,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // ✅ تحديد الارتفاع المستهدف بناءً على المحتوى
      // سنستخدم قيمة تقديرية مبدئية ونجعل SingleChildScrollView يدير الباقي
      double targetHeight;
      if (currentStep.value != 'none') {
        // لوحة تأكيد الموقع وزر التثبيت
        targetHeight = 250;
      } else {
        // الوضع العادي: أزرار التعديل، قائمة التوقفات، وقت الانتظار، زر الحفظ
        // سنحتاج إلى تقدير ارتفاع كل قسم
        // ارتفاع مقبض السحب + المساحات + ارتفاع الأزرار + ارتفاع قائمة التوقفات (ديناميكي)
        // لنفترض أن الارتفاع الأدنى هو 220 (لأزرار الوضع وزر الحفظ)
        // ونضيف ارتفاع تقديري لقائمة التوقفات ووقت الانتظار (تقريبًا 70 * عدد التوقفات + 80 لوقت الانتظار)
        double estimatedStopsListHeight =
            additionalStops.length * 70.0; // كل توقف يأخذ حوالي 70 بكسل
        double estimatedWaitingTimeHeight =
            80.0; // قسم وقت الانتظار تقريبًا 80 بكسل

        targetHeight = 15 + // مقبض السحب + مسافة علوية
            90 + // ارتفاع EditModeButtons
            15 + // مسافة بعد EditModeButtons
            estimatedStopsListHeight +
            15 + // مسافة بعد EditStopsList
            20 + // عنوان وقت الانتظار
            5 + // مسافة
            50 + // EditWaitingTimeSection
            15 + // مسافة
            56 + // ارتفاع زر الحفظ
            50; // مسافة سفلية
        // نضع حد أقصى للحجم لكي لا يغطي الكارد الشاشة بالكامل
        targetHeight = targetHeight.clamp(
            220.0,
            MediaQuery.of(context).size.height *
                0.7); // min 220, max 70% of screen
      }

      return AnimatedPositioned(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        left: 0,
        right: 0,
        bottom: 0,
        height: targetHeight,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(24),
              topRight: Radius.circular(24),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.15),
                blurRadius: 20,
                offset: const Offset(0, -5),
              ),
            ],
          ),
          child: Column(
            children: [
              // مقبض السحب
              Container(
                width: 40,
                height: 5,
                margin: const EdgeInsets.only(
                    top: 4, bottom: 4), // مسافة علوية وسفلية للمقبض
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2.5),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  // ✅ السماح بالسكرول إذا كان المحتوى أكبر من المساحة المتاحة
                  // هذا يضمن أن زر الحفظ سيكون دائمًا مرئيًا عن طريق السكرول إذا لزم الأمر
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // لوحة تأكيد الموقع (تظهر فقط عند تعديل نقطة)
                      if (currentStep.value != 'none')
                        _buildLocationConfirmationSection(),

                      // أزرار تعديل الوجهة وإضافة توقف (تظهر فقط عندما لا يكون هناك تعديل قيد التنفيذ)
                      if (currentStep.value == 'none')
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 10), // مسافة علوية
                            EditModeButtons(
                              currentStep: currentStep,
                              additionalStopsCount: additionalStops.length,
                              onSetMode: (mode) {
                                currentStep.value = mode;
                                // المنطق الإضافي للانتقال على الخريطة تم نقله لـ EditTripLocationView
                              },
                            ),
                            const SizedBox(height: 6),

                            // قائمة نقاط التوقف
                            EditStopsList(
                              additionalStops: additionalStops,
                              currentStep: currentStep,
                              onEdit: (index) => onEditStop(index),
                              onDelete: (index) => onDeleteStop(index),
                            ),
                            const SizedBox(height: 6),

                            // وقت الانتظار الإضافي
                            const Text(
                              'وقت الانتظار الإضافي للرحلة',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87),
                            ),
                            const SizedBox(height: 5),
                            EditWaitingTimeSection(
                              tripWaitingTime: tripWaitingTime,
                            ),
                            const SizedBox(height: 6),

                            // زر حفظ وإرسال التعديل - دائماً في الأسفل المرئي
                            ElevatedButton.icon(
                              onPressed:
                                  isSubmitting.value ? null : onConfirmChanges,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2E7D32),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(double.infinity, 56),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14)),
                                elevation: 3,
                              ),
                              icon: isSubmitting.value
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: Colors.white))
                                  : const Icon(Icons.check_circle, size: 24),
                              label: Text(
                                isSubmitting.value
                                    ? 'جاري الحفظ...'
                                    : 'حفظ وإرسال التعديل',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                            ),
                           ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  // ✅ لوحة تأكيد الموقع
  Widget _buildLocationConfirmationSection() {
    String title = '';
    IconData icon = Icons.location_on;
    Color color = Colors.blue;

    if (currentStep.value == 'destination') {
      title = 'تأكيد الوجهة الجديدة';
      icon = Icons.flag;
      color = Colors.green;
    } else if (currentStep.value == 'additional_stop') {
      title = 'تأكيد نقطة التوقف الجديدة';
      icon = Icons.add_location_alt;
      color = Colors.orange;
    } else if (currentStep.value.startsWith('edit_stop_')) {
      title = 'تأكيد تعديل نقطة التوقف';
      icon = Icons.edit_location;
      color = Colors.purple;
    }

    return Column(
      children: [
        const SizedBox(height: 15), // مسافة علوية
        Row(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              Icon(
                isFetchingAddress.value ? Icons.sync : Icons.location_on,
                color: Colors.grey.shade600,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: isFetchingAddress.value
                    ? const LinearProgressIndicator(
                        backgroundColor: Colors.transparent,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.green),
                      )
                    : Text(
                        centerAddress.value,
                        style: const TextStyle(
                            fontSize: 14, color: Colors.black87),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 2,
                      ),
              ),
              if (isMapMoving.value && !isFetchingAddress.value)
                const Padding(
                  padding: EdgeInsets.only(left: 8.0),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.orange),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 15),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            onPressed: isLoading.value ? null : onConfirmLocation,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E7D32),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              elevation: 3,
            ),
            icon: isLoading.value
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.5, color: Colors.white))
                : const Icon(Icons.check, size: 24),
            label: Text(
              isLoading.value ? 'جاري التثبيت...' : 'تثبيت الموقع',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
        ),
      ],
    );
  }
}

