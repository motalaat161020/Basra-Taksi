import 'dart:async';

import 'package:basra_taksi/utils/iraqi_currency_helper.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../models/app_settings_model.dart';
import '../main.dart';

class AppSettingsService extends GetxService {
  static AppSettingsService get to => Get.find();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final Rx<AppSettingsModel?> currentSettings = Rx<AppSettingsModel?>(null);
   final RxBool isUpdating = false.obs;
  final RxBool isSettingsLoaded = false.obs; // 🔥 هذا هو مفتاح الحل للـ UI
  final RxBool isLoading = true.obs; // سنستخدم هذا بدلاً من isSettingsLoaded في البداية
  // 1. دالة init أصبحت أبسط بكثير
  @override
  void onInit() {
    super.onInit();
    _listenToPricingDocument(); // نستدعي دالة الاستماع مباشرة
  }  StreamSubscription<DocumentSnapshot>? _settingsSubscription;

  // Future<AppSettingsService> init() async {
 
  //   // await _loadSettings();
  //   // _listenToSettingsChanges();
  //   return this;
  // }
  // 2. دالة واحدة فقط مسؤولة عن كل شيء
  void _listenToPricingDocument() {
    logger.i("🔥 [NEW LOGIC] Starting to listen to 'pricing' document...");
    
    _settingsSubscription?.cancel(); // ألغِ أي استماع قديم

    _settingsSubscription = _firestore
        .collection('app_settings')
        .doc('pricing')
        .snapshots() // snapshots هي التي تعطي تحديثات حية
        .listen((snapshot) {

      // ✅ هذا الجزء سيعمل عند تحميل البيانات أول مرة وعند كل تغيير يحدث في الداشبورد
      if (snapshot.exists && snapshot.data() != null) {
        logger.i("✅ [NEW LOGIC] Pricing document data received!");
        
        final pricingData = snapshot.data() as Map<String, dynamic>;
        
        // نضيف ID يدوياً لأن النموذج يتوقعه وليس موجوداً في المستند
        pricingData['id'] = snapshot.id; 

        // تحويل البيانات إلى النموذج مباشرة
        final newSettings = AppSettingsModel.fromMap(pricingData);
        currentSettings.value = newSettings;
        
        // 🔥🔥🔥 هنا الحل 🔥🔥🔥
        // بعد أن نتأكد 100% أن البيانات وصلت وتم تحويلها، نُعلِم التطبيق بأن الإعدادات جاهزة
        if (!isSettingsLoaded.value) {
           isSettingsLoaded.value = true;
        }

        isLoading.value = false; // توقف عن إظهار شاشة التحميل العامة
        
        logger.i("✅✅ [SUCCESS] Settings are loaded and ready. isSettingsLoaded is now TRUE.");
        logger.d("   -> Loaded baseFare: ${newSettings.baseFare}");
        logger.d("   -> Loaded perKmRate: ${newSettings.perKmRate}");

      } else {
        // في حال تم حذف المستند من Firebase
        logger.e("❌ [FATAL ERROR] 'pricing' document does NOT exist in Firebase!");
        currentSettings.value = null;
        isLoading.value = false; // أوقف التحميل حتى لو فشل
        isSettingsLoaded.value = true; // نعتبره "محمّل" حتى لو بفشل لإظهار رسالة خطأ في الـ UI
      }
    }, onError: (error) {
      // في حال حدوث أي خطأ في الاتصال
      logger.e("❌ [FATAL ERROR] Failed to listen to pricing document: $error");
      isLoading.value = false;
      isSettingsLoaded.value = true;
    });
  }

 
double calculateTotalFare({
  required double distanceKm,
  bool isPlusTrip = false,
  bool isRoundTrip = false,
  int waitingTimeMinutes = 0,
  int additionalStopsCount = 0,
}) {
  if (currentSettings.value == null) {
    logger.e("Cannot calculate fare: Settings are not loaded!");
    return 2000.0; // ✅ الحد الأدنى كبديل آمن
  }
  
  final settings = currentSettings.value!;

  logger.i("Central calculation: Distance=${distanceKm.toStringAsFixed(2)}km, Plus=$isPlusTrip, Round=$isRoundTrip, Wait=$waitingTimeMinutes, Stops=$additionalStopsCount");

  // ✅ 1. حساب السعر الأساسي
  double fareIQD = settings.baseFare + (distanceKm * settings.perKmRate);
  
  // ✅ 2. تطبيق الحد الأدنى الثابت (2000 دينار) أولاً
  const double ABSOLUTE_MINIMUM = 2000.0;
  fareIQD = fareIQD > ABSOLUTE_MINIMUM ? fareIQD : ABSOLUTE_MINIMUM;

  // ✅ 3. إضافة رسوم البلس
  if (isPlusTrip) {
    fareIQD += settings.plusTripSurcharge;
  }

  // ✅ 4. إضافة رسوم الوجهات الإضافية
  fareIQD += additionalStopsCount * settings.additionalStopCost;
  
  // ✅ 5. إضافة رسوم الانتظار
  fareIQD += waitingTimeMinutes * settings.waitingMinuteCost;

  // ✅ 6. تطبيق ضرب ذهاب وعودة (آخر خطوة)
  if (isRoundTrip) {
    fareIQD *= settings.roundTripMultiplier;
  }

  // ✅ 7. تقريب النتيجة النهائية
  double roundedFare = IraqiCurrencyHelper.roundToNearest250(fareIQD);
  
  // ✅ 8. التأكد مرة أخرى أن النتيجة النهائية لا تقل عن 2000
  return roundedFare >= ABSOLUTE_MINIMUM ? roundedFare : ABSOLUTE_MINIMUM;
}
  /// ✅ حساب عمولة الأدمن - نسبة مئوية بحتة بدون حدود
  int calculateCommission(double tripFare) {
    if (currentSettings.value == null) {
      logger.w('⚠️ الإعدادات غير محملة، استخدام عمولة افتراضية 10%');
      return (tripFare * 0.10).round();
    }

    final settings = currentSettings.value!;
    
    // ✅ اختيار النسبة المئوية حسب سعر الرحلة
    double commissionPercentage;
    if (tripFare >= settings.commissionThresholdIqD) {
      commissionPercentage = settings.adminCommissionPercentageAbove;
    } else {
      commissionPercentage = settings.adminCommissionPercentageBelow;
    }

    // ✅ حساب العمولة بنسبة مئوية صرفة (بدون min/max ثابتة)
    int commission = (tripFare * (commissionPercentage / 100.0)).round();
    
    logger.d('💰 عمولة: $commissionPercentage% من ${tripFare.toStringAsFixed(0)} = $commission د.ع');
    
    return commission;
  }

  Future<bool> updateSettings({
    double? baseFare,
    double? perKmRate,
    double? minimumFare,
    double? maximumFare,
    List<String>? supportedGovernorates,
    List<String>? unsupportedGovernorates,
    Map<String, double>? governorateRates,
    bool? isActive,
    String? updatedBy,
  }) async {
    try {
      isUpdating.value = true;

      if (currentSettings.value == null) {
        throw Exception('الإعدادات غير محملة');
      }

      AppSettingsModel updatedSettings = currentSettings.value!.copyWith(
        baseFare: baseFare,
        perKmRate: perKmRate,
        minimumFare: minimumFare,
        maximumFare: maximumFare,
        supportedGovernorates: supportedGovernorates,
        unsupportedGovernorates: unsupportedGovernorates,
        governorateRates: governorateRates,
        isActive: isActive,
        lastUpdated: DateTime.now(),
        updatedBy: updatedBy ?? 'admin',
      );

      await _firestore
          .collection('app_settings')
          .doc('main_settings')
          .update(updatedSettings.toMap());

      Get.snackbar(
        'تم التحديث',
        'تم تحديث إعدادات التطبيق بنجاح',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.green,
        colorText: Colors.white,
      );

      return true;
    } catch (e) {
      logger.e('خطأ في تحديث الإعدادات: $e');
      Get.snackbar(
        'خطأ',
        'تعذر تحديث الإعدادات',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
      return false;
    } finally {
      isUpdating.value = false;
    }
  }

  Future<bool> addSupportedGovernorate(String governorate,
      {String? updatedBy}) async {
    if (currentSettings.value == null) return false;

    List<String> updatedSupported =
        currentSettings.value!.addSupportedGovernorate(governorate);

    return await updateSettings(
      supportedGovernorates: updatedSupported,
      updatedBy: updatedBy,
    );
  }

  Future<bool> removeSupportedGovernorate(String governorate,
      {String? updatedBy}) async {
    if (currentSettings.value == null) return false;

    List<String> updatedSupported =
        currentSettings.value!.removeSupportedGovernorate(governorate);

    return await updateSettings(
      supportedGovernorates: updatedSupported,
      updatedBy: updatedBy,
    );
  }

  Future<bool> addUnsupportedGovernorate(String governorate,
      {String? updatedBy}) async {
    if (currentSettings.value == null) return false;

    List<String> updatedUnsupported =
        currentSettings.value!.addUnsupportedGovernorate(governorate);

    return await updateSettings(
      unsupportedGovernorates: updatedUnsupported,
      updatedBy: updatedBy,
    );
  }

  Future<bool> removeUnsupportedGovernorate(String governorate,
      {String? updatedBy}) async {
    if (currentSettings.value == null) return false;

    List<String> updatedUnsupported =
        currentSettings.value!.removeUnsupportedGovernorate(governorate);

    return await updateSettings(
      unsupportedGovernorates: updatedUnsupported,
      updatedBy: updatedBy,
    );
  }

  Future<bool> updateGovernorateRate(String governorate, double rate,
      {String? updatedBy}) async {
    if (currentSettings.value == null) return false;

    Map<String, double> updatedRates =
        Map.from(currentSettings.value!.governorateRates);
    updatedRates[governorate] = rate;

    return await updateSettings(
      governorateRates: updatedRates,
      updatedBy: updatedBy,
    );
  }

  Future<bool> removeGovernorateRate(String governorate,
      {String? updatedBy}) async {
    if (currentSettings.value == null) return false;

    Map<String, double> updatedRates =
        Map.from(currentSettings.value!.governorateRates);
    updatedRates.remove(governorate);

    return await updateSettings(
      governorateRates: updatedRates,
      updatedBy: updatedBy,
    );
  }

  double calculateFare(double distanceKm, String? governorate) {
    if (currentSettings.value == null) {
      return 1.0 + (distanceKm * 1.0);
    }

    return currentSettings.value!.calculateFare(distanceKm, governorate);
  }

  int get driverDebtLimitIqD =>
      currentSettings.value?.driverDebtLimitIqD ?? 1;

  double get rushHourMultiplier =>
      currentSettings.value?.rushHourMultiplier ?? 1.0;

  bool get isAutoRushEnabled => currentSettings.value?.autoRushEnabled ?? false;

  int get autoRushThreshold => currentSettings.value?.autoRushThreshold ?? 1;

  bool isGovernorateSupported(String governorate) {
    if (currentSettings.value == null) return true;

    return currentSettings.value!.isGovernorateSupported(governorate);
  }

  List<String> getSupportedGovernorates() {
    if (currentSettings.value == null) {
      return IraqiGovernorates.defaultSupported;
    }

    return currentSettings.value!.supportedGovernorates;
  }

  List<String> getUnsupportedGovernorates() {
    if (currentSettings.value == null) {
      return IraqiGovernorates.defaultUnsupported;
    }

    return currentSettings.value!.unsupportedGovernorates;
  }

  Future<bool> resetToDefaults({String? updatedBy}) async {
    return await updateSettings(
      baseFare: 1.0,
      perKmRate: 1.0,
      minimumFare: 1.0,
      maximumFare: 100000.0,
      supportedGovernorates: IraqiGovernorates.defaultSupported,
      unsupportedGovernorates: IraqiGovernorates.defaultUnsupported,
      governorateRates: {},
      isActive: true,
      updatedBy: updatedBy,
    );
  }

  @override
  void onClose() {
    _settingsSubscription?.cancel();
    super.onClose();
  }
}
