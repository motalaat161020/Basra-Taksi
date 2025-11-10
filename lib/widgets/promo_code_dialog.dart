import 'package:basra_taksi/services/discount_code_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
 
/// 🎁 Dialog لإدخال كود الخصم قبل طلب الرحلة
/// 
/// يظهر بعد الضغط على زر "طلب رحلة" ويسأل المستخدم:
/// "هل لديك كود خصم؟"
/// 
/// المزايا:
/// - 🔒 الخصم محمي ولا يتأثر بأي تغيير في تفاصيل الرحلة
/// - ⚡ تجربة مستخدم أفضل وأوضح
/// - 📱 تصميم نظيف ومنفصل
class PromoCodeDialog {
  /// عرض Dialog كود الخصم
  /// 
  /// [currentFare]: السعر الأصلي للرحلة قبل أي خصم
  /// [onApplied]: callback يُستدعى عند تطبيق الخصم بنجاح (يرجع الكود المطبق)
  /// [onSkipped]: callback يُستدعى عند تخطي الخصم
  static void show({
    required double currentFare,
    required Function(String promoCode, double discountAmount, double finalFare) onApplied,
    required VoidCallback onSkipped,
  }) {
    final promoCodeController = TextEditingController();
    final RxBool isLoading = false.obs;
    final RxString errorMessage = ''.obs;

    Get.dialog(
      WillPopScope(
        onWillPop: () async => !isLoading.value, // منع الإغلاق أثناء التحميل
        child: Obx(() => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.discount, color: Colors.green.shade700, size: 28),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'هل لديك كود خصم؟',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'أدخل الكود للحصول على خصم على رحلتك',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 20),
                
                // حقل إدخال الكود
                TextField(
                  controller: promoCodeController,
                  enabled: !isLoading.value,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: 'كود الخصم',
                    hintText: 'مثال: SAVE20',
                    prefixIcon: const Icon(Icons.confirmation_number),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    errorText: errorMessage.value.isEmpty ? null : errorMessage.value,
                  ),
                  onChanged: (_) {
                    if (errorMessage.value.isNotEmpty) {
                      errorMessage.value = '';
                    }
                  },
                ),
                
                const SizedBox(height: 16),
                
                // معلومة السعر الحالي
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'سعر الرحلة الحالي:',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.blue.shade900,
                        ),
                      ),
                      Text(
                        '${currentFare.toStringAsFixed(0)} د.ع',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade900,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            // زر التخطي
            TextButton(
              onPressed: isLoading.value ? null : () {
                Get.back();
                onSkipped();
              },
              child: Text(
                'تخطي',
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 16,
                ),
              ),
            ),
            
            // زر التطبيق
            ElevatedButton(
              onPressed: isLoading.value ? null : () async {
                final code = promoCodeController.text.trim().toUpperCase();
                
                if (code.isEmpty) {
                  errorMessage.value = 'يرجى إدخال كود الخصم';
                  return;
                }
                
                isLoading.value = true;
                errorMessage.value = '';
                
                try {
              // ✅ التصحيح هنا
final result = await DiscountCodeService.to.validateDiscountCode(
  code,
  currentFare,
);

if (result.isValid) {
  final discountCode = result.code!;
  final discountAmount = discountCode.calculateDiscount(currentFare);
  final finalFare = currentFare - discountAmount;

  Get.back();
  Get.snackbar(
    'تم التطبيق بنجاح! 🎉',
    'تم تطبيق خصم ${discountAmount.toStringAsFixed(0)} دينار',
    backgroundColor: Colors.green,
    colorText: Colors.white,
    snackPosition: SnackPosition.TOP,
    duration: const Duration(seconds: 3),
    icon: const Icon(Icons.check_circle, color: Colors.white),
  );

  onApplied(code, discountAmount, finalFare);
} else {
  errorMessage.value = result.message ?? 'كود خصم غير صالح';
}

                } catch (e) {
                  errorMessage.value = 'حدث خطأ، يرجى المحاولة لاحقاً';
                } finally {
                  isLoading.value = false;
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: isLoading.value
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text(
                      'تطبيق',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
            ),
          ],
        )),
      ),
      barrierDismissible: false, // لا يمكن الإغلاق بالضغط خارج الـ Dialog
    );
  }
}
