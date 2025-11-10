import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:basra_taksi/models/trip_model.dart';
import 'package:basra_taksi/main.dart';

/// 🔥 خدمة موحدة لطلبات الرحلات - تستخدم من الراكب والسائق
class TripRequestService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// ✅ إنشاء طلبات لسائقين محددين
  Future<int> createRequestsForDrivers({
    required TripModel trip,
    required List<String> driverIds,
    required Duration expiresAfter,
  }) async {
    try {
      final expiresAt = DateTime.now().add(expiresAfter);
      final batch = _firestore.batch();
      int count = 0;

      for (var driverId in driverIds) {
        final requestRef = _firestore
            .collection('trip_requests')
            .doc('${trip.id}_$driverId');

        batch.set(requestRef, {
          'tripId': trip.id,
          'driverId': driverId,
          'riderId': trip.riderId,
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
          'expiresAt': Timestamp.fromDate(expiresAt),
          'tripDetails': _buildTripDetails(trip),
        });
        count++;
      }

      await batch.commit();
      logger.i('✅ تم إنشاء $count طلب رحلة');
      return count;
    } catch (e) {
      logger.e('❌ خطأ في إنشاء الطلبات: $e');
      return 0;
    }
  }

  /// ✅ حذف جميع طلبات رحلة محددة
  Future<void> deleteAllRequestsForTrip(String tripId) async {
    try {
      final requests = await _firestore
          .collection('trip_requests')
          .where('tripId', isEqualTo: tripId)
          .get();

      if (requests.docs.isEmpty) return;

      final batch = _firestore.batch();
      for (var doc in requests.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      logger.i('🧹 تم حذف ${requests.docs.length} طلب للرحلة $tripId');
    } catch (e) {
      logger.w('⚠️ خطأ في حذف الطلبات: $e');
    }
  }

  /// ✅ حذف الطلبات المنتهية
  Future<int> cleanupExpiredRequests() async {
    try {
      final now = DateTime.now();
      final expired = await _firestore
          .collection('trip_requests')
          .where('expiresAt', isLessThan: Timestamp.fromDate(now))
          .where('status', isEqualTo: 'pending')
          .get();

      if (expired.docs.isEmpty) return 0;

      final batch = _firestore.batch();
      for (var doc in expired.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      logger.i('🧹 تم حذف ${expired.docs.length} طلب منتهي');
      return expired.docs.length;
    } catch (e) {
      logger.w('⚠️ خطأ في التنظيف: $e');
      return 0;
    }
  }

  /// ✅ حذف طلب واحد
  Future<void> deleteRequest(String tripId, String driverId) async {
    try {
      await _firestore
          .collection('trip_requests')
          .doc('${tripId}_$driverId')
          .delete();
      logger.i('✅ تم حذف طلب الرحلة $tripId للسائق $driverId');
    } catch (e) {
      logger.w('⚠️ خطأ في حذف الطلب: $e');
    }
  }

  /// 🔧 بناء تفاصيل الرحلة للطلب
  Map<String, dynamic> _buildTripDetails(TripModel trip) {
    return {
      'pickupAddress': trip.pickupLocation.address,
      'pickupLat': trip.pickupLocation.lat,
      'pickupLng': trip.pickupLocation.lng,
      'destinationAddress': trip.destinationLocation.address,
      'destinationLat': trip.destinationLocation.lat,
      'destinationLng': trip.destinationLocation.lng,
      'fare': trip.fare,
      'distance': trip.distance,
      'estimatedDuration': trip.estimatedDuration,
      'riderName': trip.riderName,
      'riderType': trip.riderType.name,
      'isPlusTrip': trip.isPlusTrip ,
      'isRush': trip.isRush,
      'additionalStops': trip.additionalStops.map((s) => s.toMap()).toList(),
      'isRoundTrip': trip.isRoundTrip,
      'waitingTime': trip.waitingTime,
    };
  }
}
