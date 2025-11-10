import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';

/// 🔥 مدير موحد للـ Streams - يقلل التكرار
class TripStreamManager {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Map<String, StreamSubscription> _subscriptions = {};

  /// ✅ استماع موحد مع callback
  void listen(
    String key,
    Query query,
    Function(QuerySnapshot) onData, {
    Function(dynamic)? onError,
  }) {
    cancel(key);
    _subscriptions[key] = query.snapshots().listen(
          onData,
          onError: onError,
          cancelOnError: false,
        );
  }

  /// ✅ استماع لوثيقة واحدة
  void listenToDocument(
    String key,
    String collection,
    String docId,
    Function(DocumentSnapshot) onData, {
    Function(dynamic)? onError,
  }) {
    cancel(key);
    _subscriptions[key] = _firestore
        .collection(collection)
        .doc(docId)
        .snapshots()
        .listen(
          onData,
          onError: onError,
          cancelOnError: false,
        );
  }

  /// ✅ إلغاء استماع محدد
  void cancel(String key) {
    _subscriptions[key]?.cancel();
    _subscriptions.remove(key);
  }

  /// ✅ إلغاء جميع الاستماعات
  void cancelAll() {
    for (var sub in _subscriptions.values) {
      sub.cancel();
    }
    _subscriptions.clear();
  }

  /// ✅ فحص إذا في استماع نشط
  bool isListening(String key) => _subscriptions.containsKey(key);
}
