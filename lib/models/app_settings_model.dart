import 'package:cloud_firestore/cloud_firestore.dart';

class AppSettingsModel {
  final String id;
  final double baseFare;
  final double perKmRate;
  final double minimumFare;
  final double maximumFare;
  final List<String> supportedGovernorates;
  final List<String> unsupportedGovernorates;
  final Map<String, double> governorateRates;
  final bool isActive;
  final DateTime lastUpdated;
  final String updatedBy;
  
  // ✅ معلومات التسعير الإضافي
  final double plusTripSurcharge;
  final double additionalStopCost;
  final double waitingMinuteCost;
  final double roundTripMultiplier;
  
  // ✅ عمولة الأدمن والذروة
  // final double adminCommissionPercentage;
  final int adminCommissionMinIqD;
  final int adminCommissionMaxIqD;
  final double rushHourMultiplier;
  final bool autoRushEnabled;
  final int autoRushThreshold;
  final int driverDebtLimitIqD;
  // ✅ الحقول الجديدة للعمولة المشروطة
  final int commissionThresholdIqD;          // الحد الفاصل للسعر (مثلاً: 5000)
  final double adminCommissionPercentageBelow; // نسبة العمولة للرحلات الأقل من الحد
  final double adminCommissionPercentageAbove; // نسبة العمولة للرحلات الأعلى من الحد
 
  AppSettingsModel({
    required this.id,
    required this.baseFare,
    required this.perKmRate,
    required this.minimumFare,
    required this.maximumFare,
    required this.supportedGovernorates,
    required this.unsupportedGovernorates,
    required this.governorateRates,
    required this.isActive,
    required this.lastUpdated,
    required this.updatedBy,
   required this.plusTripSurcharge ,
  required  this.additionalStopCost,
  required  this.waitingMinuteCost ,
   required this.roundTripMultiplier ,
    // this.adminCommissionPercentage = 10.0,
  required    this.commissionThresholdIqD,
     required this.adminCommissionPercentageBelow ,
  required   this.adminCommissionPercentageAbove ,
  required  this.adminCommissionMinIqD ,
   required this.adminCommissionMaxIqD ,
   required this.rushHourMultiplier ,
   required this.autoRushEnabled ,
   required this.autoRushThreshold ,
  required  this.driverDebtLimitIqD,
  });

factory AppSettingsModel.fromMap(Map<String, dynamic> map) {
    // ✅ دالة صغيرة لمعالجة حقل التاريخ بذكاء
    DateTime parseLastUpdated(dynamic value) {
      if (value == null) {
        return DateTime.now(); // قيمة افتراضية إذا كان الحقل غير موجود
      }
      if (value is Timestamp) {
        return value.toDate(); // إذا كان من نوع فيرستور، حوله إلى تاريخ
      }
      if (value is String) {
        return DateTime.tryParse(value) ?? DateTime.now(); // إذا كان نص، حاول تحليله
      }
      return DateTime.now(); // للحالات الأخرى، استخدم تاريخ الآن
    }
    return AppSettingsModel(
      id: map['id'] ?? '',
      baseFare: (map['baseFare'] as num?)?.toDouble() ?? 0.0,
      // ✅ تم التعديل ليقرأ من الاسم الصحيح في Firebase
      perKmRate: (map['pricePerKm'] as num?)?.toDouble() ?? 0.0,
      minimumFare: (map['minimumFare'] as num?)?.toDouble() ?? 0.0,
      // لاحظ أن هذا الحقل غير موجود في مستند التسعير، قد تحتاج لإضافته أو التعامل معه
      maximumFare: (map['maximumFare'] as num?)?.toDouble() ?? 0.0,
      supportedGovernorates: List<String>.from(map['supportedGovernorates'] ?? []),
      unsupportedGovernorates: List<String>.from(map['unsupportedGovernorates'] ?? []),
      governorateRates: Map<String, double>.from(map['governorateRates'] ?? {}),
      isActive: map['isActive'] ?? true,
      lastUpdated: parseLastUpdated(map['lastUpdated']),
      updatedBy: map['updatedBy'] ?? '',

      // ✅ إعدادات التسعير مع قيم افتراضية آمنة (تم تعديل الأسماء)
      plusTripSurcharge: (map['plusTripFee'] as num?)?.toDouble() ?? 0.0,
      additionalStopCost: (map['additionalStopFee'] as num?)?.toDouble() ?? 0.0,
      waitingMinuteCost: (map['waitingTimeFeePerMinute'] as num?)?.toDouble() ?? 0.0,
      roundTripMultiplier: (map['roundTripMultiplier'] as num?)?.toDouble() ?? 0.0,
      
      // ✅ إعدادات العمولة (الأسماء هنا متطابقة)
      commissionThresholdIqD: (map['commissionThresholdIqD'] as num?)?.toInt() ?? 00,
      adminCommissionPercentageBelow: (map['adminCommissionPercentageBelow'] as num?)?.toDouble() ?? 0.0,
      adminCommissionPercentageAbove: (map['adminCommissionPercentageAbove'] as num?)?.toDouble() ?? 0.0,
      adminCommissionMinIqD: (map['adminCommissionMinIqD'] as num?)?.toInt() ?? 0,
      adminCommissionMaxIqD: (map['adminCommissionMaxIqD'] as num?)?.toInt() ?? 0,
      
      // ✅ إعدادات الذروة والديون (الأسماء هنا متطابقة)
      rushHourMultiplier: (map['rushHourMultiplier'] as num?)?.toDouble() ?? 1.0,
      autoRushEnabled: map['autoRushEnabled'] == true,
      autoRushThreshold: (map['autoRushThreshold'] as num?)?.toInt() ?? 0,
      driverDebtLimitIqD: (map['driverDebtLimitIqD'] as num?)?.toInt() ?? 0,
    );
  } 

  
// ✅ إضافة دالة لتحويل فقط القيم المتعلقة بالأسعار إلى Map
  Map<String, dynamic> toMap() {
    return {
      'baseFare': baseFare,
      'pricePerKm': perKmRate,
      'minimumFare': minimumFare,
      'plusTripFee': plusTripSurcharge,
      'additionalStopFee': additionalStopCost,
      'waitingTimeFeePerMinute': waitingMinuteCost,
      'roundTripMultiplier': roundTripMultiplier,
      'commissionThresholdIqD': commissionThresholdIqD,
      'adminCommissionPercentageBelow': adminCommissionPercentageBelow,
      'adminCommissionPercentageAbove': adminCommissionPercentageAbove,
      'adminCommissionMinIqD': adminCommissionMinIqD,
      'adminCommissionMaxIqD': adminCommissionMaxIqD,
      'rushHourMultiplier': rushHourMultiplier,
      'autoRushEnabled': autoRushEnabled,
      'autoRushThreshold': autoRushThreshold,
      'driverDebtLimitIqD': driverDebtLimitIqD,
      'lastUpdated': lastUpdated.toIso8601String(), // أضف حقل التحديث أيضًا
      'updatedBy': updatedBy,
    };
  }


  AppSettingsModel copyWith({
    String? id,
    double? baseFare,
    double? perKmRate,
    double? minimumFare,
    double? maximumFare,
    List<String>? supportedGovernorates,
    List<String>? unsupportedGovernorates,
    Map<String, double>? governorateRates,
    bool? isActive,
    DateTime? lastUpdated,
    String? updatedBy,
    double? plusTripSurcharge,
    double? additionalStopCost,
    double? waitingMinuteCost,
    double? roundTripMultiplier,
    double? adminCommissionPercentage,

    int? commissionThresholdIqD,
    double? adminCommissionPercentageBelow,
    double? adminCommissionPercentageAbove, 

    int? adminCommissionMinIqD,
    int? adminCommissionMaxIqD,
    double? rushHourMultiplier,
    bool? autoRushEnabled,
    int? autoRushThreshold,
    int? driverDebtLimitIqD,
  }) {
    return AppSettingsModel(
      id: id ?? this.id,
      baseFare: baseFare ?? this.baseFare,
      perKmRate: perKmRate ?? this.perKmRate,
      minimumFare: minimumFare ?? this.minimumFare,
      maximumFare: maximumFare ?? this.maximumFare,
      supportedGovernorates: supportedGovernorates ?? this.supportedGovernorates,
      unsupportedGovernorates: unsupportedGovernorates ?? this.unsupportedGovernorates,
      governorateRates: governorateRates ?? this.governorateRates,
      isActive: isActive ?? this.isActive,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      updatedBy: updatedBy ?? this.updatedBy,
      plusTripSurcharge: plusTripSurcharge ?? this.plusTripSurcharge,
      additionalStopCost: additionalStopCost ?? this.additionalStopCost,
      waitingMinuteCost: waitingMinuteCost ?? this.waitingMinuteCost,
      roundTripMultiplier: roundTripMultiplier ?? this.roundTripMultiplier,
      // adminCommissionPercentage: adminCommissionPercentage ?? this.adminCommissionPercentage,
      commissionThresholdIqD: commissionThresholdIqD ?? this.commissionThresholdIqD,
      adminCommissionPercentageBelow: adminCommissionPercentageBelow ?? this.adminCommissionPercentageBelow,
      adminCommissionPercentageAbove: adminCommissionPercentageAbove ?? this.adminCommissionPercentageAbove,
      adminCommissionMinIqD: adminCommissionMinIqD ?? this.adminCommissionMinIqD,
      adminCommissionMaxIqD: adminCommissionMaxIqD ?? this.adminCommissionMaxIqD,
      rushHourMultiplier: rushHourMultiplier ?? this.rushHourMultiplier,
      autoRushEnabled: autoRushEnabled ?? this.autoRushEnabled,
      autoRushThreshold: autoRushThreshold ?? this.autoRushThreshold,
      driverDebtLimitIqD: driverDebtLimitIqD ?? this.driverDebtLimitIqD,
    );
  }

  double calculateFare(double distanceKm, String? governorate) {
    double fare = baseFare + (distanceKm * perKmRate);

    if (governorate != null && governorateRates.containsKey(governorate)) {
      fare = baseFare + (distanceKm * governorateRates[governorate]!);
    }

    if (fare < minimumFare) fare = minimumFare;
    if (fare > maximumFare) fare = maximumFare;

    return fare;
  }

 

/// حساب عمولة الأدمن بناءً على سعر الرحلة
  int calculateAdminCommission(double tripFare) {
    // final commission = (tripFare * (adminCommissionPercentage / 100)).round();
    double percentage;
    if (tripFare < commissionThresholdIqD) {
      percentage = adminCommissionPercentageBelow;
    } else {
      percentage = adminCommissionPercentageAbove;
    }
    final commission = (tripFare * (percentage / 100)).round();

    if (commission < adminCommissionMinIqD) return adminCommissionMinIqD;
    if (commission > adminCommissionMaxIqD) return adminCommissionMaxIqD;
    return commission;
  }
  
    bool isGovernorateSupported(String governorate) {
    return supportedGovernorates.contains(governorate) &&
        !unsupportedGovernorates.contains(governorate);
  }

  List<String> addSupportedGovernorate(String governorate) {
    List<String> updated = List.from(supportedGovernorates);
    if (!updated.contains(governorate)) {
      updated.add(governorate);
    }
    unsupportedGovernorates.remove(governorate);
    return updated;
  }

  List<String> removeSupportedGovernorate(String governorate) {
    List<String> updated = List.from(supportedGovernorates);
    updated.remove(governorate);
    return updated;
  }

  List<String> addUnsupportedGovernorate(String governorate) {
    List<String> updated = List.from(unsupportedGovernorates);
    if (!updated.contains(governorate)) {
      updated.add(governorate);
    }
    supportedGovernorates.remove(governorate);
    return updated;
  }

  List<String> removeUnsupportedGovernorate(String governorate) {
    List<String> updated = List.from(unsupportedGovernorates);
    updated.remove(governorate);
    return updated;
  }
}

class IraqiGovernorates {
  static const List<String> allGovernorates = [
    'البصرة',
    'بغداد',
    'الموصل',
    'أربيل',
    'السليمانية',
    'دهوك',
    'كركوك',
    'الأنبار',
    'بابل',
    'النجف',
    'كربلاء',
    'واسط',
    'ميسان',
    'ذي قار',
    'القادسية',
    'الديوانية',
    'صلاح الدين',
    'ديالى',
    'النجف الأشرف',
  ];

  static const List<String> defaultSupported = [
    'البصرة',
    'بغداد',
    'الموصل',
    'أربيل',
    'السليمانية',
    'دهوك',
  ];

  static const List<String> defaultUnsupported = [
    'كركوك',
    'الأنبار',
    'بابل',
    'النجف',
    'كربلاء',
    'واسط',
    'ميسان',
    'ذي قار',
    'القادسية',
    'الديوانية',
    'صلاح الدين',
    'ديالى',
  ];
}
