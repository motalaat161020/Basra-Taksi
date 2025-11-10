import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:basra_taksi/main.dart';

/// 🔧 سكريبت لإصلاح حسابات السائقين القديمة
class DriverMigrationService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// ✅ إصلاح جميع حسابات السائقين القديمة
  Future<void> fixOldDriverAccounts() async {
    try {
      logger.i('🔧 بدء إصلاح حسابات السائقين القديمة...');

      // جلب جميع السائقين
      final driversSnapshot = await _firestore
          .collection('users')
          .where('userType', isEqualTo: 'driver')
          .get();

      int fixed = 0;
      int skipped = 0;

      for (var doc in driversSnapshot.docs) {
        final data = doc.data();
        final additionalData = data['additionalData'] as Map<String, dynamic>?;

        bool needsUpdate = false;
        Map<String, dynamic> updates = {};

        // ✅ لو additionalData مش موجود خالص
        if (additionalData == null) {
        updates['additionalData'] = {
        'isOnline': false,
        'isAvailable': true,
        'isOnTrip': false,
        'currentLat': data['currentLat'] ?? data['currentLatitude'],
        'currentLng': data['currentLng'] ?? data['currentLongitude'],
        'lastSeen': FieldValue.serverTimestamp(),
        };
        needsUpdate = true;
        } else {
          // ✅ additionalData موجود لكن ناقص حقول
        final Map<String, dynamic> additionalUpdates = {};

        if (!additionalData.containsKey('isAvailable')) {
          additionalUpdates['additionalData.isAvailable'] = true;
        needsUpdate = true;
        }

        if (!additionalData.containsKey('isOnline')) {
          additionalUpdates['additionalData.isOnline'] = false;
        needsUpdate = true;
        }

        if (!additionalData.containsKey('isOnTrip')) {
          additionalUpdates['additionalData.isOnTrip'] = false;
        needsUpdate = true;
        }

          // إضافة الموقع لو مش موجود في additionalData
          if (!additionalData.containsKey('currentLat') && data.containsKey('currentLat')) {
            additionalUpdates['additionalData.currentLat'] = data['currentLat'];
            needsUpdate = true;
          }

          if (!additionalData.containsKey('currentLng') && data.containsKey('currentLng')) {
            additionalUpdates['additionalData.currentLng'] = data['currentLng'];
            needsUpdate = true;
          }

          updates.addAll(additionalUpdates);
        }

        if (needsUpdate) {
          await _firestore.collection('users').doc(doc.id).update(updates);
          fixed++;
          logger.i('✅ تم إصلاح: ${doc.id}');
        } else {
          skipped++;
        }
      }

      logger.i('✅ اكتمل الإصلاح: $fixed حساب تم إصلاحه | $skipped بدون تغيير');
    } catch (e) {
      logger.e('❌ خطأ في الإصلاح: $e');
    }
  }

  /// ✅ إصلاح حساب سائق واحد
  Future<bool> fixSingleDriver(String driverId) async {
    try {
      final doc = await _firestore.collection('users').doc(driverId).get();
      if (!doc.exists) return false;

      final data = doc.data()!;
      final additionalData = data['additionalData'] as Map<String, dynamic>?;

      Map<String, dynamic> updates = {};

      if (additionalData == null) {
        updates['additionalData'] = {
          'isOnline': false,
          'isAvailable': true,
          'isOnTrip': false,
          'currentLat': data['currentLat'] ?? data['currentLatitude'],
          'currentLng': data['currentLng'] ?? data['currentLongitude'],
          'lastSeen': FieldValue.serverTimestamp(),
        };
      } else {
        if (!additionalData.containsKey('isAvailable')) {
          updates['additionalData.isAvailable'] = true;
        }
        if (!additionalData.containsKey('isOnline')) {
          updates['additionalData.isOnline'] = false;
        }
      }

      if (updates.isNotEmpty) {
        await _firestore.collection('users').doc(driverId).update(updates);
        logger.i('✅ تم إصلاح السائق: $driverId');
        return true;
      }

      return false;
    } catch (e) {
      logger.e('❌ خطأ في إصلاح السائق $driverId: $e');
      return false;
    }
  }
}
