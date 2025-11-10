import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:basra_taksi/controllers/auth_controller.dart';
import 'package:basra_taksi/main.dart';
import 'package:basra_taksi/views/rider/rider_wallet_view.dart';

class WalletController extends GetxController {
  static WalletController get to => Get.find();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final AuthController _authController = Get.find<AuthController>();

  final RxBool isLoading = false.obs;
  final RxBool isLoadingTransactions = false.obs;

  final RxList<TransactionModel> transactions = <TransactionModel>[].obs;

  DocumentSnapshot? _lastDocument;
  final RxBool hasMoreTransactions = true.obs;
  final int _pageSize = 20;

  @override
  void onInit() {
    super.onInit();
    loadTransactions();
  }

  Future<void> loadTransactions({bool refresh = false}) async {
    if (refresh) {
      _lastDocument = null;
      transactions.clear();
      hasMoreTransactions.value = true;
    }

    if (isLoadingTransactions.value || !hasMoreTransactions.value) return;

    final userId = _authController.currentUser.value?.id;
    if (userId == null) return;

    isLoadingTransactions.value = true;

    try {
      // ✅ 1. جلب المعاملات من transactions (أكواد الشحن والاستردادات)
      final transactionsQuery = await _firestore
          .collection('transactions')
          .where('userId', isEqualTo: userId)
          .orderBy('createdAt', descending: true)
          .limit(50)
          .get();

      // ✅ 2. جلب معاملات الرحلات من payment_transactions
      final paymentTransactionsQuery = await _firestore
          .collection('payment_transactions')
          .where('riderId', isEqualTo: userId)
          .orderBy('timestamp', descending: true)
          .limit(50)
          .get();

      // ✅ 3. جلب رحلات الراكب (لخصم قيمة الرحلة)
      final riderTripsQuery = await _firestore
          .collection('trips')
          .where('riderId', isEqualTo: userId)
          .where('status', isEqualTo: 'completed')
          .orderBy('completedAt', descending: true)
          .limit(50)
          .get();

      // ✅ 4. جلب معاملات الرصيد من balance_transactions (الفكة)
      final balanceTransactionsQuery = await _firestore
          .collection('balance_transactions')
          .where('userId', isEqualTo: userId)
          .orderBy('timestamp', descending: true)
          .limit(50)
          .get();

      List<TransactionModel> allTransactions = [];

      // ✅ معالجة transactions
      for (var doc in transactionsQuery.docs) {
        final data = doc.data();
        allTransactions.add(TransactionModel(
          id: doc.id,
          userId: userId,
          amount: (data['amount'] ?? 0.0).toDouble(),
          type: data['type'] ?? 'credit',
          status: data['status'] ?? 'completed',
          description: data['description'] ?? 'معاملة مالية',
          createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
          metadata: data['metadata'],
        ));
      }

      // ✅ معالجة payment_transactions (رحلات مدفوعة من التطبيق)
      for (var doc in paymentTransactionsQuery.docs) {
        final data = doc.data();
        final paymentMethod = data['paymentMethod'] ?? 'unknown';
        
        // فقط الرحلات المدفوعة من المحفظة (خصم من الرصيد)
        if (paymentMethod == 'app') {
          allTransactions.add(TransactionModel(
            id: doc.id,
            userId: userId,
            amount: (data['amount'] ?? 0.0).toDouble(),
            type: 'trip_payment',
            status: 'completed',
            description: 'دفع رحلة #${(data['tripId'] ?? '').substring(0, 8)}',
            createdAt: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
            metadata: {'tripId': data['tripId']},
          ));
        }
      }

      // ✅ معالجة balance_transactions (رد الفكة)
      for (var doc in balanceTransactionsQuery.docs) {
        final data = doc.data();
        final type = data['type'] ?? '';
        
        if (type == 'change_refund') {
          allTransactions.add(TransactionModel(
            id: doc.id,
            userId: userId,
            amount: (data['amount'] ?? 0.0).toDouble(),
            type: 'refund',
            status: 'completed',
            description: data['description'] ?? 'استرداد فكة من رحلة',
            createdAt: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
            metadata: {'tripId': data['tripId']},
          ));
        }
      }

      // ✅ ترتيب المعاملات من الأحدث للأقدم
      allTransactions.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      // ✅ أخذ أول 20 معاملة فقط
      if (allTransactions.length > _pageSize) {
        allTransactions = allTransactions.sublist(0, _pageSize);
      }

      if (refresh) {
        transactions.assignAll(allTransactions);
      } else {
        transactions.addAll(allTransactions);
      }

      hasMoreTransactions.value = allTransactions.length == _pageSize;
    } catch (e) {
      logger.e('خطأ في تحميل العمليات المالية: $e');
      Get.snackbar(
        'خطأ',
        'فشل في تحميل العمليات المالية',
        snackPosition: SnackPosition.TOP,
      );
    } finally {
      isLoadingTransactions.value = false;
    }
  }

  Future<void> refreshTransactions() async {
    await loadTransactions(refresh: true);
  }

  Future<void> loadMoreTransactions() async {
    await loadTransactions();
  }

  Future<void> redeemVoucher(String voucherCode) async {
    if (voucherCode.trim().isEmpty) {
      Get.snackbar(
        'خطأ',
        'يرجى إدخال كود الشحن',
        snackPosition: SnackPosition.TOP,
      );
      return;
    }

    final userId = _authController.currentUser.value?.id;
    if (userId == null) return;

    isLoading.value = true;

    try {
      final voucherQuery = await _firestore
          .collection('vouchers')
          .where('code', isEqualTo: voucherCode.toUpperCase())
          .where('isUsed', isEqualTo: false)
          .limit(1)
          .get();

      if (voucherQuery.docs.isEmpty) {
        Get.snackbar(
          'كود غير صحيح',
          'كود الشحن غير صحيح أو مستخدم من قبل',
          snackPosition: SnackPosition.TOP,
          backgroundColor: Colors.red,
          colorText: Colors.white,
        );
        return;
      }

      final voucherDoc = voucherQuery.docs.first;
      final voucherData = voucherDoc.data();
      final amount = (voucherData['amount'] ?? 0.0).toDouble();

      await _firestore.runTransaction((transaction) async {
        transaction.update(voucherDoc.reference, {
          'isUsed': true,
          'usedBy': userId,
          'usedAt': FieldValue.serverTimestamp(),
        });

        final userRef = _firestore.collection('users').doc(userId);
        final userSnapshot = await transaction.get(userRef);

        if (!userSnapshot.exists) {
          throw 'المستخدم غير موجود';
        }

        final currentBalance =
            (userSnapshot.data()?['balance'] ?? 0.0).toDouble();
        final newBalance = currentBalance + amount;

        transaction.update(userRef, {
          'balance': newBalance,
          'lastUpdated': FieldValue.serverTimestamp(),
        });

        final transactionRef = _firestore.collection('transactions').doc();
        transaction.set(transactionRef, {
          'userId': userId,
          'amount': amount,
          'type': 'credit',
          'status': 'completed',
          'description': 'شحن رصيد بكود: $voucherCode',
          'createdAt': FieldValue.serverTimestamp(),
          'metadata': {
            'voucherCode': voucherCode,
            'voucherId': voucherDoc.id,
          },
        });
      });

      // ✅ تحديث الرصيد باستخدام copyWith
      if (_authController.currentUser.value != null) {
        final currentBalance = _authController.currentUser.value!.balance;
        _authController.currentUser.value = _authController.currentUser.value!.copyWith(
          balance: currentBalance + amount,
        );
      }

      refreshTransactions();

      Get.snackbar(
        'تم بنجاح',
        'تم إضافة ${amount.toStringAsFixed(2)} د.ع إلى رصيدك',
        snackPosition: SnackPosition.TOP,
        backgroundColor: Colors.green,
        colorText: Colors.white,
        duration: const Duration(seconds: 3),
      );
    } catch (e) {
      logger.e('خطأ في استخدام كود الشحن: $e');
      Get.snackbar(
        'خطأ',
        'فشل في استخدام كود الشحن. يرجى المحاولة مرة أخرى',
        snackPosition: SnackPosition.TOP,
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> createTripPayment({
    required String tripId,
    required double amount,
    required String description,
  }) async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null) return false;

    isLoading.value = true;

    try {
      final userRef = _firestore.collection('users').doc(userId);
      final userSnapshot = await userRef.get();

      if (!userSnapshot.exists) {
        throw 'المستخدم غير موجود';
      }

      final currentBalance =
          (userSnapshot.data()?['balance'] ?? 0.0).toDouble();

      if (currentBalance < amount) {
        Get.snackbar(
          'رصيد غير كافي',
          'رصيدك الحالي غير كافي لدفع تكلفة الرحلة',
          snackPosition: SnackPosition.TOP,
          backgroundColor: Colors.red,
          colorText: Colors.white,
        );
        return false;
      }

      await _firestore.runTransaction((transaction) async {
        final newBalance = currentBalance - amount;

        transaction.update(userRef, {
          'balance': newBalance,
          'lastUpdated': FieldValue.serverTimestamp(),
        });

        final transactionRef = _firestore.collection('transactions').doc();
        transaction.set(transactionRef, {
          'userId': userId,
          'amount': amount,
          'type': 'trip_payment',
          'status': 'completed',
          'description': description,
          'createdAt': FieldValue.serverTimestamp(),
          'metadata': {
            'tripId': tripId,
          },
        });
      });

      // ✅ تحديث الرصيد باستخدام copyWith
      if (_authController.currentUser.value != null) {
        final currentBalance = _authController.currentUser.value!.balance;
        _authController.currentUser.value = _authController.currentUser.value!.copyWith(
          balance: currentBalance - amount,
        );
      }

      refreshTransactions();

      return true;
    } catch (e) {
      logger.e('خطأ في إنشاء عملية الدفع: $e');
      Get.snackbar(
        'خطأ في الدفع',
        'فشل في دفع تكلفة الرحلة',
        snackPosition: SnackPosition.TOP,
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> createRefund({
    required String tripId,
    required double amount,
    required String reason,
  }) async {
    final userId = _authController.currentUser.value?.id;
    if (userId == null) return;

    try {
      await _firestore.runTransaction((transaction) async {
        final userRef = _firestore.collection('users').doc(userId);
        final userSnapshot = await transaction.get(userRef);

        if (!userSnapshot.exists) {
          throw 'المستخدم غير موجود';
        }

        final currentBalance =
            (userSnapshot.data()?['balance'] ?? 0.0).toDouble();
        final newBalance = currentBalance + amount;

        transaction.update(userRef, {
          'balance': newBalance,
          'lastUpdated': FieldValue.serverTimestamp(),
        });

        final transactionRef = _firestore.collection('transactions').doc();
        transaction.set(transactionRef, {
          'userId': userId,
          'amount': amount,
          'type': 'refund',
          'status': 'completed',
          'description': 'استرداد: $reason',
          'createdAt': FieldValue.serverTimestamp(),
          'metadata': {
            'tripId': tripId,
            'reason': reason,
          },
        });
      });

      // ✅ تحديث الرصيد باستخدام copyWith
      if (_authController.currentUser.value != null) {
        final currentBalance = _authController.currentUser.value!.balance;
        _authController.currentUser.value = _authController.currentUser.value!.copyWith(
          balance: currentBalance + amount,
        );
      }

      refreshTransactions();

      Get.snackbar(
        'تم الاسترداد',
        'تم إضافة ${amount.toStringAsFixed(2)} د.ع إلى رصيدك',
        snackPosition: SnackPosition.TOP,
        backgroundColor: Colors.green,
        colorText: Colors.white,
      );
    } catch (e) {
      logger.e('خطأ في عملية الاسترداد: $e');
      Get.snackbar(
        'خطأ',
        'فشل في عملية الاسترداد',
        snackPosition: SnackPosition.TOP,
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    }
  }

  bool hasEnoughBalance(double amount) {
    final currentBalance = _authController.currentUser.value?.balance ?? 0.0;
    return currentBalance >= amount;
  }

  double get currentBalance {
    return _authController.currentUser.value?.balance ?? 0.0;
  }

  Future<VoucherModel?> validateVoucher(String voucherCode) async {
    try {
      final voucherQuery = await _firestore
          .collection('vouchers')
          .where('code', isEqualTo: voucherCode.toUpperCase())
          .where('isUsed', isEqualTo: false)
          .limit(1)
          .get();

      if (voucherQuery.docs.isEmpty) {
        return null;
      }

      final voucherDoc = voucherQuery.docs.first;
      return VoucherModel.fromMap(voucherDoc.data(), voucherDoc.id);
    } catch (e) {
      logger.e('خطأ في التحقق من كود الشحن: $e');
      return null;
    }
  }
}

class VoucherModel {
  final String id;
  final String code;
  final double amount;
  final bool isUsed;
  final String? usedBy;
  final DateTime? usedAt;
  final DateTime createdAt;
  final DateTime? expiresAt;

  VoucherModel({
    required this.id,
    required this.code,
    required this.amount,
    required this.isUsed,
    this.usedBy,
    this.usedAt,
    required this.createdAt,
    this.expiresAt,
  });

  factory VoucherModel.fromMap(Map<String, dynamic> map, String id) {
    return VoucherModel(
      id: id,
      code: map['code'] ?? '',
      amount: (map['amount'] ?? 0.0).toDouble(),
      isUsed: map['isUsed'] ?? false,
      usedBy: map['usedBy'],
      usedAt: map['usedAt']?.toDate(),
      createdAt: map['createdAt']?.toDate() ?? DateTime.now(),
      expiresAt: map['expiresAt']?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'code': code,
      'amount': amount,
      'isUsed': isUsed,
      'usedBy': usedBy,
      'usedAt': usedAt,
      'createdAt': createdAt,
      'expiresAt': expiresAt,
    };
  }

  bool get isExpired {
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt!);
  }
}
