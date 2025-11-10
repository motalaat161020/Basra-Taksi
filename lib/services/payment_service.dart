import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:basra_taksi/main.dart';
import 'package:basra_taksi/services/app_settings_service.dart';
import 'package:basra_taksi/utils/iraqi_currency_helper.dart';

/// 🔥 خدمة معالجة المدفوعات والعمولات بشكل موحد
///
/// 💡 آلية العمل مع الخصومات:
/// - الراكب يدفع: السعر بعد الخصم (finalTripFare)
/// - السائق يحصل على: السعر الأصلي - العمولة (originalTripFare - commission)
/// - العمولة تُحسب من: السعر الأصلي قبل الخصم (originalTripFare)
/// - فرق الخصم: تتحمله الشركة كمكافأة للسائق
///
/// 📊 مثال:
/// - سعر أصلي: 5000 دينار
/// - خصم: 1000 دينار
/// - سعر بعد الخصم: 4000 دينار
/// - عمولة (10%): 500 دينار (من 5000)
/// ✅ الراكب يدفع: 4000 دينار
/// ✅ السائق يحصل على: 4500 دينار (5000 - 500)
/// ✅ الشركة تحصل على: 500 دينار عمولة
/// ✅ الشركة تتحمل: 1000 دينار خصم (مصروف)
class PaymentService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final AppSettingsService _settings = AppSettingsService.to;

  /// ✅ معالجة الدفع عند انتهاء الرحلة - مع حماية من التكرار
  ///
  /// 👉 آلية الحسابات:
  /// originalTripFare: السعر الأصلي قبل الخصم (منه بتتحسب العمولة دائماً)
  /// finalTripFare: السعر بعد الخصم (هو اللي بيدفعه الراكب)
  /// commission: العمولة من originalTripFare
  ///
  /// 🎁 حالات الخصم:
  /// 1️⃣ نقدي + خصم:
  ///    - السائق يستلم originalTripFare نقداً (من الراكب)
  ///    - السائق يدفع commission من رصيده
  ///    - الشركة تتحمل الخصم = originalTripFare - finalTripFare
  ///    - مثال: 5000 أصلي - 4000 نهائي = 1000 خصم تتحمله الشركة
  ///
  /// 2️⃣ تطبيق + خصم:
  ///    - الراكب يدفع finalTripFare من رصيده
  ///    - السائق يحصل على (originalTripFare - commission)
  ///    - الشركة تحصل على commission + تتحمل الخصم
  final Set<String> _processedTrips = {};

  Future<void> processTripPayment({
    required String tripId,
    required String driverId,
    required String riderId,
    required double originalTripFare,
    required double finalTripFare,
    required String paymentMethod,
    double? discountAmount,
    String? promoCode,
  }) async {
    if (_processedTrips.contains(tripId)) {
      logger.w('⚠️ الرحلة $tripId تم معالجتها مسبقاً');
      return;
    }
    _processedTrips.add(tripId);

    try {
      // 💰 العمولة تُحسب من السعر الأصلي دائماً
      final int commission = _settings.calculateCommission(originalTripFare);
      final double discountAmt = discountAmount ?? 0;

      logger.i(
          '💰 معالجة دفع: أصلي=$originalTripFare | نهائي=$finalTripFare | خصم=$discountAmt | عمولة=$commission | طريقة=$paymentMethod');

      // ✅ حساب نصيب كل واحد
      final double riderPays = finalTripFare; // الراكب يدفع بعد الخصم
      final double driverGets = originalTripFare - commission; // السائق يحصل على (أصلي - عمولة)
      final double adminGets = commission.toDouble(); // الأدمن يحصل على العمولة
      final double companyCost = discountAmt; // الشركة تتحمل الخصم

      // ✅ حفظ التفاصيل في الرحلة
      await _firestore.collection('trips').doc(tripId).update({
        'originalFare': originalTripFare,
        'finalFare': finalTripFare,
        'commission': commission,
        'riderPays': riderPays,
        'driverGets': driverGets,
        'adminGets': adminGets,
        'companyCost': companyCost,
        'paymentMethod': paymentMethod,
        'paymentProcessedAt': FieldValue.serverTimestamp(),
        'paymentProcessed': true,
        if (discountAmount != null) 'discountAmount': discountAmount,
        if (promoCode != null) 'promoCode': promoCode,
      });

      final driverRef = _firestore.collection('users').doc(driverId);
      final riderRef = _firestore.collection('users').doc(riderId);

      if (paymentMethod == 'app') {
        // 📱 دفع عبر التطبيق
        final roundedFinalFare =
            IraqiCurrencyHelper.roundToNearest250(finalTripFare);
        final roundedOriginalFare =
            IraqiCurrencyHelper.roundToNearest250(originalTripFare);
        final roundedCommission =
            IraqiCurrencyHelper.roundToNearest250(commission.toDouble())
                .toInt();

        // الراكب: يُخصم منه السعر النهائي (بعد الخصم)
        logger.i('👉 خصم من رصيد الراكب: ${roundedFinalFare.toInt()}');
        await riderRef.update({
          'balance': FieldValue.increment(-roundedFinalFare),
        });

        // السائق: يحصل على (السعر الأصلي - العمولة)
        final driverNet = roundedOriginalFare - roundedCommission;
        logger.i('👉 إضافة لرصيد السائق: $driverNet (أصلي ${roundedOriginalFare.toInt()} - عمولة $roundedCommission)');
        await driverRef.update({
          'balance': FieldValue.increment(driverNet),
        });

        // الأدمن: يحصل على العمولة
        await _addAdminEarnings(roundedCommission, tripId, 'app_payment');

        logger.i(
            '✅ تطبيق: راكب-${roundedFinalFare.toInt()} | سائق+$driverNet (أصلي ${roundedOriginalFare.toInt()}-عمولة$roundedCommission) | عمولة+$roundedCommission${discountAmt > 0
                    ? ' | خصم=${discountAmt.toInt()} تتحمله الشركة'
                    : ''}');
      } else {
        // 💵 دفع نقدي
        final roundedCommission =
            IraqiCurrencyHelper.roundToNearest250(commission.toDouble())
                .toInt();

        if (discountAmt > 0) {
          // نقدي+خصم: السائق يدفع عمولة فقط (لأنه استلم المبلغ الكامل نقداً)
          logger.i('👉 خصم من رصيد السائق (نقدي+خصم): $roundedCommission');
          await driverRef.update({
            'balance': FieldValue.increment(-roundedCommission),
          });
          logger.i('✅ نقدي+خصم: سائق balance-$roundedCommission (عمولة فقط)');
        } else {
          // نقدي بدون خصم: السائق يدفع العمولة فقط
          logger.i('👉 خصم من رصيد السائق (نقدي): $roundedCommission');
          await driverRef.update({
            'balance': FieldValue.increment(-roundedCommission),
          });
          logger.i('✅ نقدي: سائق balance-$roundedCommission (عمولة فقط)');
        }

        // الأدمن: يحصل على العمولة
        await _addAdminEarnings(roundedCommission, tripId, 'cash_commission');
      }

      // 🎁 تسجيل الخصم كمصروف للأدمن
      if (discountAmt > 0) {
        final roundedDiscount =
            IraqiCurrencyHelper.roundToNearest250(discountAmt);
        await _addAdminExpense(roundedDiscount, tripId, 'promo_compensation');
      }

      await _logTransaction(
        tripId: tripId,
        driverId: driverId,
        riderId: riderId,
        amount: finalTripFare,
        commission: commission,
        paymentMethod: paymentMethod,
        discountAmount: discountAmt,
      );

      logger.i('✅ معالجة الدفع نجحت');
    } catch (e) {
      _processedTrips.remove(tripId);
      logger.e('❌ خطأ في معالجة الدفع: $e');
      rethrow;
    }
  }

  /// ✅ إضافة إيرادات للأدمن + تحديث الإجمالي
  Future<void> _addAdminEarnings(
      int amount, String tripId, String source) async {
    await _firestore.collection('admin_earnings').add({
      'amount': amount,
      'tripId': tripId,
      'source': source,
      'createdAt': FieldValue.serverTimestamp(),
    });

    // تحديث إجمالي العمولات
    await _firestore.collection('admin_stats').doc('totals').set({
      'totalCommission': FieldValue.increment(amount),
      'lastUpdated': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// ✅ تسجيل مصروف للأدمن (خصومات، مكافئات، إلخ) + تحديث الإجمالي
  Future<void> _addAdminExpense(
      double amount, String tripId, String reason) async {
    await _firestore.collection('admin_expenses').add({
      'amount': amount,
      'tripId': tripId,
      'reason': reason,
      'createdAt': FieldValue.serverTimestamp(),
    });

    // تحديث إجمالي المصروفات (الخصومات)
    await _firestore.collection('admin_stats').doc('totals').set({
      'totalDiscounts': FieldValue.increment(amount),
      'lastUpdated': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// ✅ تسجيل تفاصيل العملية
  Future<void> _logTransaction({
    required String tripId,
    required String driverId,
    required String riderId,
    required double amount,
    required int commission,
    required String paymentMethod,
    double? discountAmount,
  }) async {
    await _firestore.collection('payment_transactions').add({
      'tripId': tripId,
      'driverId': driverId,
      'riderId': riderId,
      'amount': amount,
      'commission': commission,
      'driverEarnings': amount - commission,
      'paymentMethod': paymentMethod,
      'discountAmount': discountAmount ?? 0,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Future<bool> canDriverAcceptTrip(
      String driverId, double estimatedFare) async {
    try {
      final doc = await _firestore.collection('users').doc(driverId).get();
      if (!doc.exists) return false;

      final data = doc.data();
      final currentBalance = (data?['balance'] ?? 0).toDouble();
      final debtLimit = _settings.driverDebtLimitIqD
          .toDouble(); // ده بيكون بالسالب مثلاً -10000

      // 💡 العمولة المتوقعة من السعر الأصلي (قبل أي خصم)
      final estimatedCommission =
          _settings.calculateCommission(estimatedFare).toDouble();

      // 💰 الرصيد المتوقع بعد خصم العمولة
      final projectedBalance = currentBalance - estimatedCommission;

      // ✅ نتحقق إن الرصيد بعد الخصم مش هيعدي الحد المسموح بالسالب
      final canAccept = projectedBalance >= debtLimit;

      logger.i(
          '🔍 فحص الرصيد: حالي=${currentBalance.toInt()} | عمولة متوقعة=${estimatedCommission.toInt()} | بعد الخصم=${projectedBalance.toInt()} | الحد=${debtLimit.toInt()} => $canAccept');

      return canAccept;
    } catch (e) {
      logger.e('❌ خطأ فحص حد الرصيد: $e');
      return false;
    }
  }
}
