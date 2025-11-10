import 'package:basra_taksi/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
// import 'package:android_intent_plus/android_intent.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:get_storage/get_storage.dart';
import 'dart:io';

/// 🔔 دليل تفعيل الإشعارات الفورية
class NotificationPermissionGuide extends StatefulWidget {
  const NotificationPermissionGuide({super.key});

  @override
  State<NotificationPermissionGuide> createState() =>
      _NotificationPermissionGuideState();
}

class _NotificationPermissionGuideState
    extends State<NotificationPermissionGuide> {
  int _currentStep = 0;
  int _androidVersion = 0;

  @override
  void initState() {
    super.initState();
    _getAndroidVersion();
  }

  Future<void> _getAndroidVersion() async {
    if (Platform.isAndroid) {
      final deviceInfo = DeviceInfoPlugin();
      final androidInfo = await deviceInfo.androidInfo;
      setState(() {
        _androidVersion = androidInfo.version.sdkInt;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // لو Android 11 وأقل - مش محتاجين الدليل
    if (_androidVersion > 0 && _androidVersion < 31) {
      return _buildSimpleSuccess();
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              // Header
              _buildHeader(),

              // Steps
              SizedBox(
                height: MediaQuery.of(context).size.height *
                    0.5, // أو أي نسبة مناسبة

                child: PageView(
                  onPageChanged: (index) =>
                      setState(() => _currentStep = index),
                  children: [
                    _buildStep1(),
                    _buildStep2(),
                    _buildStep3(),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              // Progress Indicators
              _buildProgressIndicators(),
              // Action Buttons
              _buildActionButtons(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.orange.shade700, Colors.orange.shade500],
        ),
      ),
      child: Column(
        children: [
          // const Icon(Icons.notifications_active, size: 60, color: Colors.white),
          const SizedBox(height: 10),
          const Text(
            '🚗 استلام طلبات الرحلات فوراً',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 5),
          Text(
            'خطوة واحدة بسيطة للحصول على جميع الطلبات',
            style: TextStyle(
              fontSize: 14,
              color: Colors.white.withOpacity(0.9),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStep1() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            'assets/images/notification_guide_1.png', // ضيف صورة توضيحية
            height: 50,
            errorBuilder: (_, __, ___) => Container(
              height: 50,
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.smartphone, size: 80, color: Colors.blue),
            ),
          ),
          const SizedBox(height: 30),
          const Text(
            '📱 لماذا هذه الخطوة مهمة؟',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 15),
          _buildBenefit('⚡', 'استلام الطلبات فوراً حتى لو الشاشة مقفلة'),
          _buildBenefit('🔊', 'صوت عالي واهتزاز قوي لضمان عدم الفوات'),
          _buildBenefit('💰', 'عدم تفويت أي رحلة = دخل أكثر'),
        ],
      ),
    );
  }

  Widget _buildStep2() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // صورة توضيحية متحركة
          // _buildAnimatedPhone(),
          const SizedBox(height: 8),
          const Text(
            '⚙️ الخطوات البسيطة',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          _buildStep('1️⃣', 'اضغط على زر "فتح الإعدادات" بالأسفل'),
          _buildStep('2️⃣', 'ابحث عن "عرض على الشاشة بالكامل"'),
          _buildStep('3️⃣', 'فعّل الخيار'),
          _buildStep('✅', 'ارجع للتطبيق - انتهينا!'),
        ],
      ),
    );
  }

  Widget _buildStep3() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(30),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.check_circle,
              size: 50,
              color: Colors.green.shade600,
            ),
          ),
          const SizedBox(height: 15),
          const Text(
            '🎉 كل شيء جاهز!',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 15),
          Text(
            'الآن ستستلم جميع طلبات الرحلات فوراً\nحتى لو كان هاتفك مقفلاً',
            style: TextStyle(fontSize: 16, color: Colors.grey.shade700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 30),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Column(
              children: [
                const Text(
                  '💡 نصيحة ذهبية',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'احتفظ بهاتفك بجانبك دائماً\nمع تشغيل الصوت والاهتزاز',
                  style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSimpleSuccess() {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(30),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_circle,
                  size: 100,
                  color: Colors.green.shade600,
                ),
              ),
              const SizedBox(height: 30),
              const Text(
                '✅ جهازك جاهز!',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 15),
              Text(
                'جهازك يدعم الإشعارات الفورية تلقائياً\nلا حاجة لإعدادات إضافية',
                style: TextStyle(fontSize: 16, color: Colors.grey.shade700),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 40),
              ElevatedButton(
                onPressed: () {
                  GetStorage().write('notification_guide_completed', true);
                  Get.back();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 50, vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
                child: const Text(
                  'ابدأ العمل',
                  style: TextStyle(fontSize: 18, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBenefit(String emoji, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 24)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep(String number, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(number, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }

  // Widget _buildAnimatedPhone() {
  //   return TweenAnimationBuilder(
  //     tween: Tween<double>(begin: 0, end: 1),
  //     duration: const Duration(seconds: 2),
  //     builder: (context, double value, child) {
  //       return Transform.scale(
  //         scale: 0.8 + (value * 0.2),
  //         child: Container(
  //           width: 200,
  //           height: 300,
  //           decoration: BoxDecoration(
  //             color: Colors.grey.shade900,
  //             borderRadius: BorderRadius.circular(30),
  //             boxShadow: [
  //               BoxShadow(
  //                 color: Colors.blue.withOpacity(0.3),
  //                 blurRadius: 20,
  //                 spreadRadius: 5,
  //               ),
  //             ],
  //           ),
  //           child: Column(
  //             mainAxisAlignment: MainAxisAlignment.center,
  //             children: [
  //               Icon(
  //                 Icons.notifications_active,
  //                 size: 60,
  //                 color: Colors.blue.shade300,
  //               ),
  //               const SizedBox(height: 10),
  //               const Text(
  //                 'طلب رحلة جديد!',
  //                 style: TextStyle(color: Colors.white, fontSize: 16),
  //               ),
  //             ],
  //           ),
  //         ),
  //       );
  //     },
  //   );
  // }

  Widget _buildProgressIndicators() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(3, (index) {
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: _currentStep == index ? 24 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: _currentStep == index ? Colors.blue : Colors.grey.shade300,
              borderRadius: BorderRadius.circular(4),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          if (_currentStep < 2) ...[
            // زر فتح الإعدادات
            ElevatedButton(
              onPressed: _openNotificationSettings,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                minimumSize: const Size(double.infinity, 50),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.settings, color: Colors.white),
                  SizedBox(width: 10),
                  Text(
                    'فتح الإعدادات',
                    style: TextStyle(fontSize: 18, color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // زر تخطي
            TextButton(
              onPressed: () {
                GetStorage().write('notification_guide_completed', true);
                Get.back();
              },
              child: Text(
                'سأفعلها لاحقاً',
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ),
          ] else ...[
            // زر الانتهاء
            ElevatedButton(
              onPressed: () {
                GetStorage().write('notification_guide_completed', true);
                Get.back();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                minimumSize: const Size(double.infinity, 50),
              ),
              child: const Text(
                '✅ تم - ابدأ العمل',
                style: TextStyle(fontSize: 18, color: Colors.white),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Future<void> _openNotificationSettings() async {
  //   if (Platform.isAndroid) {
  //     try {
  //       // فتح إعدادات الإشعارات للتطبيق مباشرة
  //       const intent = AndroidIntent(
  //         action: 'android.settings.APP_NOTIFICATION_SETTINGS',
  //         arguments: <String, dynamic>{
  //           'android.provider.extra.APP_PACKAGE': 'transport.app.com', // ⚠️ غيّر هذا لـ package name تبعك
  //         },
  //       );
  //       await intent.launch();

  //       // الانتقال للخطوة الأخيرة
  //       setState(() => _currentStep = 2);
  //     } catch (e) {
  //       // fallback: فتح الإعدادات العامة
  //       try {
  //         const intent = AndroidIntent(action: 'android.settings.SETTINGS');
  //         await intent.launch();
  //       } catch (e) {
  //         Get.snackbar(
  //           'تنبيه',
  //           'افتح الإعدادات يدوياً:\nالإعدادات → التطبيقات → تكسي البصرة → الإشعارات',
  //           snackPosition: SnackPosition.BOTTOM,
  //           backgroundColor: Colors.orange,
  //           colorText: Colors.white,
  //           duration: const Duration(seconds: 5),
  //         );
  //       }
  //     }
  //   }
  // }

  Future<void> _openNotificationSettings() async {
    // تعريف القناة بنفس الاسم الذي سنستخدمه في Kotlin
    const platform = MethodChannel('com.transport.app/notifications');

    if (Platform.isAndroid) {
      try {
        // استدعاء الدالة الموجودة في كود Kotlin
        await platform.invokeMethod('openNotificationSettings');

        // الانتقال للخطوة الأخيرة بعد فتح الإعدادات
        setState(() => _currentStep = 2);
      } on PlatformException catch (e) {
        logger.w("Failed to open settings: '${e.message}'.");
        // Fallback: في حال فشل الكود الأصلي لأي سبب
        Get.snackbar(
          'تنبيه',
          'افتح الإعدادات يدوياً:\nالإعدادات → التطبيقات → تكسي البصرة → الإشعارات',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.green,
          colorText: Colors.white,
          duration: const Duration(seconds: 5),
        );
      }
    }
  }
}
