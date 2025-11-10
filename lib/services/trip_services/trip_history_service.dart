import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:basra_taksi/models/trip_model.dart';
import 'package:basra_taksi/main.dart';

/// 🔥 خدمة موحدة لتاريخ الرحلات - تستخدم من الراكب والسائق
class TripHistoryService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// ✅ تحميل تاريخ الرحلات للراكب
  Future<List<TripModel>> loadRiderHistory(
    String riderId, {
    int limit = 50,
  }) async {
    try {
      final snapshot = await _firestore
          .collection('trips')
          .where('riderId', isEqualTo: riderId)
          .where('status', whereIn: ['completed', 'cancelled'])
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .get();

      return _parseTrips(snapshot);
    } catch (e) {
      logger.e('❌ خطأ في تحميل تاريخ الراكب: $e');
      return [];
    }
  }

  /// ✅ تحميل تاريخ الرحلات للسائق
  Future<List<TripModel>> loadDriverHistory(
    String driverId, {
    int limit = 50,
  }) async {
    try {
      final snapshot = await _firestore
          .collection('trips')
          .where('driverId', isEqualTo: driverId)
          .where('status', whereIn: ['completed', 'cancelled'])
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .get();

      return _parseTrips(snapshot);
    } catch (e) {
      logger.e('❌ خطأ في تحميل تاريخ السائق: $e');
      return [];
    }
  }

  /// ✅ جلب رحلة واحدة بالـ ID
  Future<TripModel?> getTripById(String tripId) async {
    try {
      final doc = await _firestore.collection('trips').doc(tripId).get();
      if (!doc.exists) return null;
      return TripModel.fromMap(doc.data()!);
    } catch (e) {
      logger.e('❌ خطأ في جلب الرحلة: $e');
      return null;
    }
  }

  /// 🔧 تحويل QuerySnapshot لقائمة رحلات
  List<TripModel> _parseTrips(QuerySnapshot snapshot) {
    final List<TripModel> trips = [];
    for (var doc in snapshot.docs) {
      try {
        trips.add(TripModel.fromMap(doc.data() as Map<String, dynamic>));
      } catch (e) {
        logger.w('⚠️ خطأ في تحويل رحلة: $e');
      }
    }
    return trips;
  }
}
