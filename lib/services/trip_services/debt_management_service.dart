import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:basra_taksi/main.dart';
import 'package:basra_taksi/services/app_settings_service.dart';

/// 🔥 خدمة موحدة لإدارة balance السائق (الرصيد/الديون)
/// ✅ balance سالب = دين | balance موجب = رصيد
class DebtManagementService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// ✅ خصم من balance (عمولة أو دين)
  Future<void> increaseDebt(
    String driverId,
    double amount, {
    String? tripId,
    String description = 'عمولة رحلة',
  }) async {
    try {
      // 1. خصم من balance
      await _firestore.collection('users').doc(driverId).update({
        'balance': FieldValue.increment(-amount.toInt()),
      });

      // 2. تسجيل الخصم في سجل منفصل
      await _firestore.collection('driver_debts').add({
        'driverId': driverId,
        'amount': amount,
        'type': 'trip_commission',
        'description': description,
        'tripId': tripId,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      logger.i('✅ خصم balance: -${amount.toStringAsFixed(0)} د.ع للسائق $driverId ($description)');
    } catch (e) {
      logger.e('❌ خطأ في خصم balance: $e');
      rethrow;
    }
  }

  /// ✅ إضافة لـ balance (دفع أو شحن)
  Future<void> decreaseDebt(String driverId, double amount) async {
    try {
      await _firestore.collection('users').doc(driverId).update({
        'balance': FieldValue.increment(amount.toInt()),
      });

      logger.i('✅ إضافة balance: +${amount.toStringAsFixed(0)} د.ع للسائق $driverId');
    } catch (e) {
      logger.e('❌ خطأ في إضافة balance: $e');
      rethrow;
    }
  }

  /// ✅ جلب balance الحالي (سالب=دين / موجب=رصيد)
  Future<double> getTotalDebt(String driverId) async {
    try {
      final doc = await _firestore.collection('users').doc(driverId).get();
      if (!doc.exists) return 0.0;

      final data = doc.data();
      final balance = (data?['balance'] ?? 0).toDouble();
      
      // ✅ لو سالب يعني دين، نرجع القيمة المطلقة
      return balance < 0 ? balance.abs() : 0.0;
    } catch (e) {
      logger.e('❌ خطأ في جلب balance: $e');
      return 0.0;
    }
  }

  /// ✅ جلب قائمة الديون المعلقة
  Future<List<Map<String, dynamic>>> getPendingDebts(String driverId) async {
    try {
      final snapshot = await _firestore
          .collection('driver_debts')
          .where('driverId', isEqualTo: driverId)
          .where('status', isEqualTo: 'pending')
          .orderBy('createdAt', descending: true)
          .get();

      return snapshot.docs
          .map((doc) => {
                'id': doc.id,
                ...doc.data(),
              })
          .toList();
    } catch (e) {
      logger.e('❌ خطأ في جلب الديون المعلقة: $e');
      return [];
    }
  }

  /// ✅ تسديد دين محدد
  Future<void> payDebt(String debtId, String driverId, double amount) async {
    try {
      // 1. تحديث حالة الدين
      await _firestore.collection('driver_debts').doc(debtId).update({
        'status': 'paid',
        'paidAt': FieldValue.serverTimestamp(),
        'paidAmount': amount,
      });

      // 2. تقليل الدين الإجمالي
      await decreaseDebt(driverId, amount);

      logger.i('✅ تم تسديد الدين: $debtId');
    } catch (e) {
      logger.e('❌ خطأ في تسديد الدين: $e');
      rethrow;
    }
  }

  /// ✅ فحص هل balance السائق يسمح بقبول رحلة جديدة
  Future<bool> canAcceptTrip(String driverId, double tripFare) async {
    try {
      final doc = await _firestore.collection('users').doc(driverId).get();
      if (!doc.exists) return false;

      final data = doc.data();
      final currentBalance = (data?['balance'] ?? 0).toDouble();
      final debtLimit = AppSettingsService.to.driverDebtLimitIqD.toDouble();
      
      // ✅ حساب العمولة المتوقعة
      final estimatedCommission = AppSettingsService.to.calculateCommission(tripFare);
      
      // ✅ balance بعد الخصم = balance الحالي - العمولة
      final projectedBalance = currentBalance - estimatedCommission;
      
      logger.i('🔍 فحص حد الديون: balance حالي=$currentBalance | عمولة=$estimatedCommission | متوقع=$projectedBalance | حد الدين=-$debtLimit');
      
      // ✅ لو balance هيوصل أقل من -debtLimit يبقى ممنوع
      return projectedBalance >= -debtLimit;
    } catch (e) {
      logger.e('❌ خطأ في فحص balance: $e');
      return false;
    }
  }
}
