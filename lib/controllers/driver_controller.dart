
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:get/get.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:get_storage/get_storage.dart';
import 'package:latlong2/latlong.dart';
import 'package:synchronized/synchronized.dart';
import 'package:basra_taksi/controllers/my_map_controller.dart';
import 'package:basra_taksi/models/trip_model.dart';
import 'package:basra_taksi/controllers/auth_controller.dart';
import 'package:basra_taksi/models/user_model.dart';
import 'package:basra_taksi/services/driver_profile_service.dart';
import 'package:basra_taksi/services/location_service.dart';
import 'package:basra_taksi/routes/app_routes.dart';
import '../main.dart';
import '../views/common/chat_service/communication_service.dart' as forChat;
import 'package:basra_taksi/services/trip_services/trip_stream_manager.dart';
import 'package:basra_taksi/services/trip_services/timer_manager.dart';
import 'package:basra_taksi/services/trip_services/trip_request_service.dart';
import 'package:basra_taksi/services/trip_services/trip_history_service.dart';
import 'package:basra_taksi/services/trip_services/trip_stats_service.dart';
import 'package:basra_taksi/services/trip_services/debt_management_service.dart';

class DriverController extends GetxController {
  static DriverController get to => Get.find();

  static const double ADMIN_COMMISSION = 200.0;
  static const double MAX_DEBT_LIMIT = 15000.0;

  final FirebaseFirestore firestore = FirebaseFirestore.instance;
  final AuthController authController = AuthController.to;
  final LocationService locationService = LocationService.to;
  final DriverProfileService profileService = Get.find<DriverProfileService>();
  final forChat.CommunicationService communicationService =
      Get.find<forChat.CommunicationService>();

  final RxBool isOnline = true.obs;
  final RxBool isAvailable = true.obs;
  final RxBool isOnTrip = false.obs;

  final Rx<TripModel?> currentTrip = Rx<TripModel?>(null);

  final RxList<TripModel> tripRequests = <TripModel>[].obs;
  final RxList<String> declinedTrips = <String>[].obs;

  final Rx<LatLng?> currentLocation = Rx<LatLng?>(null);

  // 🔥 مديرين موحدين بدل subscriptions و timers متعددة
  late final TripStreamManager _streamManager;
  late final TimerManager _timerManager;
  late final TripRequestService _requestService;
  late final TripHistoryService _historyService;
  late final TripStatsService _statsService;
  late final DebtManagementService _debtService;

  final mymapController = MyMapController();
  final RxDouble zoom = 15.0.obs;
  MapController mapController = MapController();

  final RxList<TripModel> tripHistory = <TripModel>[].obs;
  final RxBool isLoadingHistory = false.obs;

  final RxDouble todayEarnings = 0.0.obs;
  final RxDouble weekEarnings = 0.0.obs;
  final RxDouble monthEarnings = 0.0.obs;
  final RxDouble currentBalance = 0.0.obs;
     



  final RxInt completedTripsToday = 0.obs;
  final GetStorage storage = GetStorage();
  static const String _ONLINE_STATUS_KEY = 'driver_online_status';

  bool _isInitialized = false;

  @override
  void onInit() {
    super.onInit();
    logger.i('🚀 بدء تهيئة DriverController');

    // 🔥 تهيئة المديرين
    _streamManager = TripStreamManager();
    _timerManager = TimerManager();
    _requestService = TripRequestService();
    _historyService = TripHistoryService();
    _statsService = TripStatsService();
    _debtService = DebtManagementService();

    _loadSavedOnlineStatus();

    // ✅ التأكد من التهيئة بعد build الأول
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPaymentStatusAndInitialize();
    });

    // ✅ مراقبة التغييرات في حالة الاتصال
    ever(isOnline, _handleOnlineStatusChange);
  }

  void _handleOnlineStatusChange(bool online) {
    // ✅ تجنب التكرار في حالة التهيئة الأولية
    if (!_isInitialized) return;

    if (online && !isOnTrip.value) {
      logger.i('🚀 بدء الاستماع بعد تغيير الحالة لمتصل');
      _safelyStartListening();
    } else {
      logger.i('🛑 إيقاف الاستماع (غير متصل أو في رحلة)');
      _cleanupRequestsListener();
      _timerManager.cancel('location_updates');
    }
  }

  void _safelyStartListening() {
    // ✅ تأخير قصير لتجنب التداخل
    Future.delayed(const Duration(milliseconds: 100), () {
      if (isOnline.value && !isOnTrip.value && isAvailable.value) {
        startListeningForRequests();
        startLocationUpdates();
      }
    });
  }

  @override
  void onReady() {
    super.onReady();
    _isInitialized = true;
    fetchEarningsOverview();

    // ✅ بدء الاستماع إذا كان السائق متصل
    if (isOnline.value && !isOnTrip.value && isAvailable.value) {
      logger.i('🔄 onReady: بدء الاستماع');
      _safelyStartListening();
    }

    // ✅ تأكد إنك بتبدأ الاستماع لو السائق أونلاين فعلاً
    ever(isOnline, (online) {
      if (online && !isOnTrip.value) {
        logger.i('🚀 Auto-starting listeners after state restore');
        startListeningForRequests();
        startLocationUpdates();
      } else {
        logger.i('🛑 Auto-stop listeners (offline or in trip)');
        _streamManager.cancel('trip_requests');
        _timerManager.cancel('location_updates');
      }
    });

    // ✅ في حالة فتح التطبيق لأول مرة بعد الإغلاق
    Future.delayed(const Duration(milliseconds: 500), () {
      if (isOnline.value && !isOnTrip.value) {
        logger.i('🎧 Reinitializing listeners after cold start');
        startListeningForRequests();
        startLocationUpdates();
      }
    });
  }

  Future<void> _checkPaymentStatusAndInitialize() async {
    try {
      final paymentLock = storage.read('paymentLock');

      if (paymentLock != null && paymentLock['status'] == 'pending') {
        logger.i(
            '💳 Payment pending detected - forcing navigation to payment page');
        await surePayment();
        return;
      }

      logger.i('🚦 No payment pending. Full initialization.');
      isAvailable.value = true;

      await _initializeDriverController();
      _startUnifiedMaintenanceTimer(); // ✅ موحد
      _updateDriverLocationOnInit();
      _initializeDebtListener();

      ever(currentTrip, (TripModel? trip) {
        if (trip != null) {
          if (trip.status == TripStatus.completed ||
              trip.status == TripStatus.cancelled) {
            logger.i('🧹 تنظيف الماركرز بعد انتهاء الرحلة');
            _cleanupDriverMarkersAfterTripEnd();
          }
        }
      });

      // ✅ بدء الاستماع فوراً بعد التهيئة
      if (isOnline.value && !isOnTrip.value && isAvailable.value) {
        logger.i('🎧 بدء الاستماع للطلبات مباشرة');
        Future.delayed(const Duration(milliseconds: 500), () {
          startListeningForRequests();
          startLocationUpdates();
        });
      }
    } catch (e) {
      logger.e('❌ خطأ في التهيئة: $e');
    }
  }

  Future<void> surePayment() async {
    final paymentLock = storage.read('paymentLock');

    logger.i('💳 surePayment check: $paymentLock');

    if (paymentLock == null || paymentLock['status'] != 'pending') {
      logger.i('🚦 No valid payment pending.');
      return;
    }

    final tripId = paymentLock['tripId'];

    try {
      final tripDoc = await firestore.collection('trips').doc(tripId).get();

      if (!tripDoc.exists) {
        logger.w('🚦 Trip not found. Cleaning storage.');
        storage.remove('paymentLock');
        Get.offAllNamed(AppRoutes.DRIVER_HOME);
        return;
      }

      final trip = TripModel.fromMap(tripDoc.data()!);
      currentTrip.value = trip;

      logger.i('💳 Forcing navigation to payment page...');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Get.offAllNamed(
          AppRoutes.DRIVER_PAYMENT_CONFIRMATION,
          arguments: {'trip': trip},
        );
      });
    } catch (e) {
      logger.e('❌ surePayment error: $e');
      storage.remove('paymentLock');
      Get.offAllNamed(AppRoutes.DRIVER_HOME);
    }
  }

  /// ✅ تحميل الرحلة النشطة للسائق (إن وجدت)
  Future<void> checkActiveTrip() async {
    try {
      final driverId = authController.currentUser.value?.id;
      if (driverId == null) {
        logger.w('⚠️ لا يوجد معرف سائق - تخطي checkActiveTrip');
        return;
      }

      logger.i('🔍 فحص الرحلة النشطة للسائق: $driverId');

      // ✅ البحث عن رحلة نشطة للسائق (ليست ملغاة أو مكتملة)
      final snapshot = await firestore
          .collection('trips')
          .where('driverId', isEqualTo: driverId)
          .where('status', whereIn: [
            TripStatus.accepted.name,
            TripStatus.driverArrived.name,
            TripStatus.inProgress.name,
          ])
          .orderBy('createdAt', descending: true)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        final tripData = snapshot.docs.first.data();
        final trip = TripModel.fromMap(tripData);

        currentTrip.value = trip;
        isOnTrip.value = true;
        isAvailable.value = false;

        logger
            .i('✅ تم تحميل رحلة نشطة: ${trip.id} (حالة: ${trip.status.name})');

        // ✅ بدء الاستماع لتحديثات الرحلة بدون navigation
        _startCurrentTripListener(trip.id);
      } else {
        logger.i('🏠 لا توجد رحلة نشطة للسائق');
        currentTrip.value = null;
        isOnTrip.value = false;
        isAvailable.value = true;
      }
    } catch (e) {
      logger.e('❌ خطأ في فحص الرحلة النشطة: $e');
      currentTrip.value = null;
      isOnTrip.value = false;
      isAvailable.value = true;
    }
  }

  void _loadSavedOnlineStatus() {
    // ✅ فحص إذا كانت أول مرة يفتح فيها التطبيق
    if (!storage.hasData(_ONLINE_STATUS_KEY)) {
      // ✅ أول مرة: السائق غير متصل بشكل افتراضي
      isOnline.value = false;
      _saveOnlineStatus(false);
      logger.i('🆕 أول تشغيل - السائق غير متصل افتراضياً');
    } else {
      // ✅ تحميل الحالة المحفوظة
      final savedStatus = storage.read(_ONLINE_STATUS_KEY);
      isOnline.value = savedStatus ?? false;
      logger.i(
          '✅ تم تحميل حالة الاتصال: ${isOnline.value ? "متصل" : "غير متصل"}');
    }
  }

  Future<void> toggleOnlineStatus() async {
    try {
      final newStatus = !isOnline.value;
      final oldStatus = isOnline.value;

      isOnline.value = newStatus;
      _saveOnlineStatus(newStatus);

      final driverId = authController.currentUser.value?.id;
      if (driverId != null) {
        await firestore.collection('users').doc(driverId).set({
          'additionalData': {'isOnline': newStatus},
          'lastSeen': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        if (newStatus && !isOnTrip.value) {
          logger.i('🟢 تحويل لمتصل - بدء الاستماع');
          // ✅ تأخير قصير للتأكد من تحديث Firebase
          await Future.delayed(const Duration(milliseconds: 500));
          startListeningForRequests();
          startLocationUpdates();
        } else if (!newStatus) {
          logger.i('🔴 تحويل لغير متصل - إيقاف الاستماع');
          _stopListeningForRequests();
          _timerManager.cancel('location_updates');
        }
      }

      Get.snackbar(
        'الحالة',
        newStatus ? 'أنت الآن متصل ✅' : 'أنت الآن غير متصل ❌',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: newStatus ? Colors.green : Colors.red,
        colorText: Colors.white,
      );
    } catch (e) {
      logger.e('❌ خطأ في تبديل حالة الاتصال: $e');
      // ✅ استرجاع الحالة السابقة عند الفشل
      isOnline.value = !isOnline.value;
    }
  }

  // ✅ دمج الدالتين في دالة واحدة
  Future<void> loadEarningsData() async {
    try {
      final driverId = authController.currentUser.value?.id;
      if (driverId == null) return;

      final now = DateTime.now();
      final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final todayDoc = await firestore.collection('driver_earnings').doc('${driverId}_$today').get();

      if (todayDoc.exists) {
        final data = todayDoc.data()!;
        todayEarnings.value = (data['totalEarnings'] ?? 0.0).toDouble();
        completedTripsToday.value = (data['tripsCount'] ?? 0).toInt();
      } else {
        todayEarnings.value = 0.0;
        completedTripsToday.value = 0;
      }

      weekEarnings.value = 0.0;
      monthEarnings.value = 0.0;
    } catch (e) {
      logger.w('خطأ في تحميل بيانات الأرباح: $e');
    }
  }

  /// ✅ حفظ حالة الاتصال
  void _saveOnlineStatus(bool status) {
    try {
      storage.write(_ONLINE_STATUS_KEY, status);
      logger.i('✅ تم حفظ حالة الاتصال: $status');
    } catch (e) {
      logger.e('❌ خطأ في حفظ حالة الاتصال: $e');
    }
  }

  void _clearCurrentTripState() {
    _streamManager.cancel('current_trip');
    currentTrip.value = null;
    isOnTrip.value = false;
    isAvailable.value = true;
    logger.i('Cleared current trip state.');
    if (isOnline.value && isAvailable.value) {
      startListeningForRequests();
    }
  }



  void startLocationUpdates() {
    // ✅ CRITICAL FIX: التأكد من أن المستخدم سائق وليس راكب
    final currentUser = authController.currentUser.value;
    if (currentUser?.userType != UserType.driver) {
      logger.w('🛑 startLocationUpdates تم منعه - المستخدم راكب وليس سائق');
      return;
    }

    _timerManager.startPeriodic(
      'location_updates',
      const Duration(seconds: 10),
      (timer) async {
      try {
        // ✅ التأكد مرة أخرى أثناء التشغيل
        final user = authController.currentUser.value;
        if (user?.userType != UserType.driver) {
          logger.w('🛑 إيقاف location updates - المستخدم ليس سائق');
          _timerManager.cancel('location_updates');
          return;
        }

        if (!isOnline.value) {
          _timerManager.cancel('location_updates');
          return;
        }
        await _updateCurrentLocation();
      } catch (e) {
        logger.w('⚠️ خطأ أثناء تحديث الموقع: $e');
      }
    },
    );
  }

  Future<void> _updateCurrentLocation() async {
    try {
      // ✅ CRITICAL: لا تحدث موقع السائق لو المستخدم راكب
      final currentUser = authController.currentUser.value;
      if (currentUser?.userType != UserType.driver) {
        logger.w('🛑 _updateCurrentLocation تم منعه - المستخدم راكب');
        return;
      }

      final location = await locationService.getCurrentLocation();
      if (location != null) {
        currentLocation.value = location;

        final driverId = currentUser?.id;
        if (driverId != null) {
          await firestore.collection('users').doc(driverId).update({
            'currentLat': location.latitude,
            'currentLng': location.longitude,
            'currentLatitude': location.latitude,
            'currentLongitude': location.longitude,
            'additionalData.currentLat': location.latitude,
            'additionalData.currentLng': location.longitude,
            'additionalData.lastLocationUpdate': FieldValue.serverTimestamp(),
            'lastSeen': FieldValue.serverTimestamp(),
          });

          logger.i(
              '✅ [DRIVER ONLY] تم تحديث موقع السائق: ${location.latitude}, ${location.longitude}');
        }
      }
    } catch (e) {
      logger.w('خطأ في تحديث الموقع: $e');
    }
  }
  
  Future<void> _updateDriverLocationOnInit() async {
    try {
      LatLng? location = await locationService.getCurrentLocation();
      if (location != null) {
        currentLocation.value = location;

        logger.i(
            'تم الحصول على الموقع الحالي: ${location.latitude}, ${location.longitude}');
      }
    } catch (e) {
      logger.w('خطأ في الحصول على الموقع الأولي: $e');
    }
  }

  void ignoreTrip(String tripId) {
    declinedTrips.add(tripId);
    tripRequests.removeWhere((trip) => trip.id == tripId);
  }

  // ✅ دمج cleanup و auto-cancel في timer واحد
  void _startUnifiedMaintenanceTimer() {
    _timerManager.startPeriodic(
      'maintenance',
      const Duration(minutes: 5),
      (_) {
        _cleanupExpiredRequests();
        _checkStuckTrips();
      },
    );
  }

  void _cleanupExpiredRequests() {
    final now = DateTime.now();
    tripRequests.removeWhere((trip) {
      final elapsed = now.difference(trip.createdAt).inSeconds;
      final isExpired = elapsed > 25;
      if (isExpired) {
        logger.i('🗑️ إزالة طلب منتهي الصلاحية: ${trip.id}');
        declinedTrips.remove(trip.id);
      }
      return isExpired;
    });
  }

  // ✅ دمج auto-cancel logic
  Future<void> _checkStuckTrips() async {
    if (currentTrip.value != null) {
      final trip = currentTrip.value!;
      if (trip.status != TripStatus.driverArrived && trip.status != TripStatus.inProgress) {
        final elapsed = DateTime.now().difference(trip.createdAt);
        if (elapsed.inMinutes >= 30) {
          logger.w('⚠️ إلغاء رحلة متعلقة بعد 30 دقيقة');
          await firestore.collection('trips').doc(trip.id).update({
            'status': TripStatus.cancelled.name,
            'cancelledAt': FieldValue.serverTimestamp(),
            'cancelReason': 'auto_cancelled_timeout'
          });
          _clearCurrentTripState();
        }
      }
    }
  }

  bool canAcceptTrip(TripModel trip) {
    // ✅ balance سالب = دين | الحد الأقصى للدين: -15000
    if (currentBalance.value < -MAX_DEBT_LIMIT) {
      logger.w('⚠️ تجاوز حد الدين المسموح: balance=${currentBalance.value.toInt()} < -${MAX_DEBT_LIMIT.toInt()}');
      
      Get.snackbar(
        'تجاوزت حد الدين',
        'لا يمكنك قبول رحلات جديدة. يرجى سداد الديون أو شحن المحفظة',
        snackPosition: SnackPosition.TOP,
        backgroundColor: Colors.red,
        colorText: Colors.white,
        duration: const Duration(seconds: 5),
      );

      Get.toNamed(AppRoutes.DRIVER_WALLET);
      return false;
    }
    
    return true;
  }



  Future<void> _initializeDriverController() async {
    try {
      logger.i('📋 فحص اكتمال البروفايل...');
      final canReceiveRequests = await _checkProfileCompletion();
      if (!canReceiveRequests) {
        isAvailable.value = false;
        logger.w('❌ البروفايل غير مكتمل');
        return;
      }

      logger.i('📊 تحميل حالة السائق...');
      await _loadDriverStatus();

      logger.i('🔍 فحص الرحلة النشطة...');
      await checkActiveTrip();

      logger.i('💰 تحميل بيانات الأرباح...');
      await loadEarningsData();

      // ✅ بدء الاستماع فوراً بعد التهيئة
      if (isOnline.value && !isOnTrip.value && isAvailable.value) {
        logger.i('🎧 بدء الاستماع للطلبات بعد التهيئة مباشرة');
        startListeningForRequests();
        startLocationUpdates();
      }

      logger.i('✅ السائق جاهز 100%');
    } catch (e) {
      logger.e('❌ خطأ في تهيئة السائق: $e');
    }
  }

  Future<void> _loadDriverStatus() async {
    try {
      final driverId = authController.currentUser.value?.id;
      if (driverId == null) return;

      DocumentSnapshot doc =
          await firestore.collection('users').doc(driverId).get();

      // تحديث الموقع إذا كان موجود
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        final additionalData = data['additionalData'] as Map<String, dynamic>?;

        if (additionalData?['currentLat'] != null &&
            additionalData?['currentLng'] != null) {
          currentLocation.value = LatLng(
            additionalData!['currentLat'].toDouble(),
            additionalData['currentLng'].toDouble(),
          );
        }
      }

      // تحديث الحالة في Firebase حسب الحالة المحفوظة
      await firestore.collection('users').doc(driverId).set({
        'additionalData': {
          'isOnline': isOnline.value,
          'isAvailable': true,
        },
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      logger
          .i('✅ تم تحميل حالة السائق: ${isOnline.value ? "متصل" : "غير متصل"}');
    } catch (e) {
      logger.w('خطأ في تحميل حالة السائق: $e');
    }
  }

  Future<bool> _checkProfileCompletion() async {
    try {
      final authController = Get.find<AuthController>();
      final userId = authController.currentUser.value?.id;

      if (userId == null) return false;

      final isComplete = await profileService.isProfileComplete(userId);
      if (!isComplete && UserType.driver == UserType.driver) {
        Get.snackbar(
          'تحذير',
          'يرجى إكمال بيانات البروفايل أولاً',
          snackPosition: SnackPosition.TOP,
          backgroundColor: Colors.orange,
          colorText: Colors.white,
        );
        return false;
      }

      final isApproved = await profileService.isDriverApproved(userId);
      if (!isApproved) {
        Get.snackbar(
          'تحذير',
          'حسابك قيد المراجعة من قبل الإدارة. سيتم إشعارك عند الموافقة.',
          snackPosition: SnackPosition.TOP,
          backgroundColor: Colors.orange,
          colorText: Colors.white,
        );
        return false;
      }

      return true;
    } catch (e) {
      logger.w('خطأ في التحقق من اكتمال البروفايل: $e');
      return false;
    }
  }

 
  // ✅ تم دمجها مع acceptTripRequest لاحقاً
  Future<void> acceptTrip(TripModel trip) async {
    await acceptTripRequest(trip);
  }

  // ✅ تم دمجها مع declineTripRequest لاحقاً
  Future<void> declineTrip(TripModel trip) async {
    await declineTripRequest(trip);
  }

  Future<void> notifyArrival() async {
    try {
      if (currentTrip.value == null) return;

      await firestore.collection('trips').doc(currentTrip.value!.id).set({
        'status': TripStatus.driverArrived.name,
        'driverArrivedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (currentTrip.value != null) {
        currentTrip.value = currentTrip.value!.copyWith(
          status: TripStatus.driverArrived,
        );
        currentTrip.refresh();
      }

      Get.snackbar(
        'تم الإعلام',
        'تم إعلام الراكب بوصولك',
        snackPosition: SnackPosition.TOP,
        backgroundColor: Colors.blue,
        colorText: Colors.white,
      );
    } catch (e) {
      logger.w('خطأ في إعلام الوصول: $e');
    }
  }

  // هذه الدالة كانت مكررة مع _startCurrentTripListener – تم توحيدها
  void startTripListener(String tripId) {
    _startCurrentTripListener(tripId);
  }

  Future<void> _acceptTrip(TripModel trip) async {
    try {
      _isAcceptingTrip = true; // ✅ تفعيل الحماية

      final driverId = authController.currentUser.value?.id;
      if (driverId == null) {
        logger.e('❌ لا يوجد معرف سائق');
        _isAcceptingTrip = false;
        return;
      }

      final user = authController.currentUser.value;
      if (user == null) {
        logger.e('❌ لا توجد بيانات مستخدم');
        _isAcceptingTrip = false;
        return;
      }

      logger.i('🎯 بدء قبول الرحلة: ${trip.id}');

      // ✅ 1. جلب بيانات الراكب من Firebase
      UserModel? riderUser;
      if (trip.riderId != null && trip.riderId!.isNotEmpty) {
        riderUser = await authController.getUserById(trip.riderId!);
        logger.i('✅ تم جلب بيانات الراكب: ${riderUser?.name}');
      }

      // ✅ 2. إنشاء كائن السائق الكامل
      final UserModel driverUser = UserModel(
        id: driverId,
        name: user.name,
        phone: user.phone,
        profileImage: user.profileImage ?? '',
        email: user.email ?? '',
        rating: user.rating ?? 0.0,
        userType: UserType.driver,
        vehicleType: user.vehicleType,
        plateNumber: user.plateNumber,
        plateLetter: user.plateLetter,
        provinceCode: user.provinceCode,
        createdAt: DateTime.now(),
      );

      // ✅ 2. تحديث currentTrip محلياً قبل أي شيء
      final TripModel acceptedTrip = trip.copyWith(
        driverId: driverId,
        status: TripStatus.accepted,
        driver: driverUser,
        rider: riderUser, // ✅ إضافة بيانات الراكب
      );

      currentTrip.value = acceptedTrip;
      isOnTrip.value = true;
      isAvailable.value = false;

      logger.i('✅ تم تحديث currentTrip محلياً');
      logger.i('   Trip ID: ${acceptedTrip.id}');
      logger.i('   Driver: ${acceptedTrip.driver?.name}');
      logger.i('   Rider: ${acceptedTrip.rider?.name}'); // ✅ log للتأكد
      logger.i('   Status: ${acceptedTrip.status.name}');

      // ✅ 3. انتظار بسيط للتأكد من التحديث
      await Future.delayed(const Duration(milliseconds: 100));

      // ✅ 4. تحديث Firebase
      await firestore.collection('trips').doc(trip.id).set({
        'driverId': driverId,
        'status': TripStatus.accepted.name,
        'acceptedAt': FieldValue.serverTimestamp(),
        'driverName': user.name,
        'driverPhone': user.phone,
        'driverPhoto': user.profileImage ?? '',
        'driverEmail': user.email ?? '',
        'driverRating': user.rating ?? 0.0,
        'driverVehicleType': user.vehicleType?.name ?? 'غير محدد',
        'driverVehicleNumber':
            "${user.plateNumber ?? ''} ${user.plateLetter ?? ''} ${user.provinceCode ?? ''}"
                .trim(),
        'driverLocation': {
          'lat': currentLocation.value?.latitude,
          'lng': currentLocation.value?.longitude,
        }
      }, SetOptions(merge: true));

      logger.i('✅ تم تحديث Firebase للرحلة');

      // ✅ 5. بدء الاستماع لتحديثات الرحلة
      _startCurrentTripListener(trip.id);

      // ✅ 6. إيقاف الاستماع لطلبات جديدة
      _stopListeningForRequests();

      // ✅ 7. تأخير بسيط لضمان حفظ البيانات
      await Future.delayed(const Duration(milliseconds: 500));
      
      // ✅ 8. الانتقال للصفحة مع arguments
      logger.i('📍 الانتقال إلى صفحة التتبع...');
      await Get.offNamed(
        AppRoutes.DRIVER_TRIP_TRACKING,
        arguments: {'trip': acceptedTrip}, // 🔥 تمرير الرحلة كـ argument
      );

      // ✅ إيقاف الحماية بعد التنقل
      await Future.delayed(const Duration(milliseconds: 500));
      _isAcceptingTrip = false;
      logger.i('✅ تم إيقاف حماية القبول');

      logger.i('✅ تم قبول الرحلة بنجاح');
    } catch (e) {
      _isAcceptingTrip = false; // ✅ إيقاف عند الخطأ
      logger.e('❌ خطأ في _acceptTrip: $e');
      // إعادة تعيين الحالة عند الفشل
      currentTrip.value = null;
      isOnTrip.value = false;
      isAvailable.value = true;

      Get.snackbar(
        'خطأ',
        'فشل قبول الرحلة. حاول مرة أخرى',
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    }
  }

  Future<void> markAsArrived() async {
    try {
      if (currentTrip.value == null) return;

      final trip = currentTrip.value!;
      // final user = authController.currentUser.value; // غير مستخدم

      await firestore.collection('trips').doc(trip.id).set({
        'status': TripStatus.driverArrived.name,
        'driverArrivedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      Get.snackbar('وصلت', 'أُخبرنا الراكب');
    } catch (e) {
      logger.e('خطأ: $e');
    }
  }

  Future<void> startTrip(String tripId) async {
    try {
      if (tripId.isEmpty) return;

      // final user = authController.currentUser.value; // غير مستخدم

      await firestore.collection('trips').doc(tripId).set({
        'status': TripStatus.inProgress.name,
        'startedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      logger.e('خطأ: $e');
    }
  }

  Future<void> loadTripHistory() async {
    final driverId = authController.currentUser.value?.id;
    if (driverId == null) return;

    try {
      isLoadingHistory.value = true;
      tripHistory.value = await _historyService.loadDriverHistory(driverId);
      logger.i('✅ تم تحميل ${tripHistory.length} رحلة');
    } catch (e) {
      logger.w('خطأ في تحميل تاريخ الرحلات: $e');
      Get.snackbar('خطأ', 'تعذر تحميل تاريخ الرحلات', snackPosition: SnackPosition.TOP);
    } finally {
      isLoadingHistory.value = false;
    }
  }

  Map<String, dynamic> getDriverStatistics() {
    return _statsService.calculateDriverStats(tripHistory, commissionRate: 0.8);
  }
  
  Future<void> processCompletionWithPrice(String tripId, double finalPrice,
      double originalPrice, String paymentMethod) async {
    try {
      final priceDifference = finalPrice - originalPrice;
      const commissionPercentage = 0.20;
      final adminCommission = finalPrice * commissionPercentage;
      final driverEarnings = finalPrice - adminCommission;

      await firestore.collection('trips').doc(tripId).set({
        'status': TripStatus.completed.name,
        'completedAt': FieldValue.serverTimestamp(),
        'finalPrice': finalPrice,
        'originalPrice': originalPrice,
        'priceDifference': priceDifference,
        'adminCommission': adminCommission,
        'driverEarnings': driverEarnings,
        'paymentMethod': paymentMethod,
      }, SetOptions(merge: true));

      if (paymentMethod == 'cash') {
    await _debtService.increaseDebt(
  authController.currentUser.value!.id,
  adminCommission,
  tripId: tripId,
  description: 'عمولة رحلة - دفع نقدي',
);

await _updateDriverEarnings(
  authController.currentUser.value!.id,
  driverEarnings,
);

        if (priceDifference < 0) {
          final refundAmount = priceDifference.abs();
          await _refundRider(currentTrip.value!.riderId!, refundAmount);
        }
      } else {
        await _processElectronicPayment(currentTrip.value!.riderId!, finalPrice,
            driverEarnings, adminCommission);

        if (priceDifference != 0) {
          await _handleElectronicPriceDifference(
              currentTrip.value!.riderId!, priceDifference);
        }
      }

      await _updateTripStatistics(finalPrice, driverEarnings);

      logger.i('✅ تم إكمال الرحلة بنجاح - السعر النهائي: $finalPrice د.ع');
    } catch (e) {
      logger.e('خطأ في معالجة إكمال الرحلة: $e');
      throw Exception('فشل في إكمال الرحلة: $e');
    }
  }
 
  Future<void> _updateDriverEarnings(String driverId, double earnings) async {
    try {
      final today = DateTime.now();
      final todayStr =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      await firestore
          .collection('driver_earnings')
          .doc('${driverId}_$todayStr')
          .set({
        'driverId': driverId,
        'date': todayStr,
        'totalEarnings': FieldValue.increment(earnings),
        'tripsCount': FieldValue.increment(1),
        'lastUpdated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      todayEarnings.value += earnings;
      completedTripsToday.value += 1;
    } catch (e) {
      logger.w('خطأ في تحديث أرباح السائق: $e');
    }
  }

  Future<void> _refundRider(String riderId, double amount) async {
    try {
      await firestore.collection('users').doc(riderId).update({
        'balance': FieldValue.increment(amount),
      });

      await firestore.collection('transactions').add({
        'userId': riderId,
        'type': 'trip_refund',
        'amount': amount,
        'description': 'استرداد من رحلة - السعر النهائي أقل من المتوقع',
        'status': 'completed',
        'createdAt': FieldValue.serverTimestamp(),
        'tripId': currentTrip.value?.id,
      });
    } catch (e) {
      logger.w('خطأ في استرداد المبلغ للراكب: $e');
    }
  }

  Future<void> _processElectronicPayment(String riderId, double totalAmount,
      double driverEarnings, double adminCommission) async {
    try {
      await firestore.collection('users').doc(riderId).update({
        'balance': FieldValue.increment(-totalAmount),
      });

      await authController.updateBalance(driverEarnings);

      await firestore.collection('admin_earnings').add({
        'amount': adminCommission,
        'source': 'trip_commission',
        'tripId': currentTrip.value?.id,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      logger.w('خطأ في معالجة الدفع الإلكتروني: $e');
    }
  }

  Future<void> _handleElectronicPriceDifference(
      String riderId, double difference) async {
    try {
      if (difference > 0) {
        await firestore.collection('users').doc(riderId).update({
          'balance': FieldValue.increment(-difference),
        });

        await firestore.collection('transactions').add({
          'userId': riderId,
          'type': 'trip_extra_charge',
          'amount': -difference,
          'description': 'رسوم إضافية - السعر النهائي أعلى من المتوقع',
          'status': 'completed',
          'createdAt': FieldValue.serverTimestamp(),
          'tripId': currentTrip.value?.id,
        });
      } else {
        final refundAmount = difference.abs();
        await firestore.collection('users').doc(riderId).update({
          'balance': FieldValue.increment(refundAmount),
        });

        await firestore.collection('transactions').add({
          'userId': riderId,
          'type': 'trip_refund',
          'amount': refundAmount,
          'description': 'استرداد من رحلة - السعر النهائي أقل من المتوقع',
          'status': 'completed',
          'createdAt': FieldValue.serverTimestamp(),
          'tripId': currentTrip.value?.id,
        });
      }
    } catch (e) {
      logger.w('خطأ في معالجة فرق السعر: $e');
    }
  }

  Future<void> _updateTripStatistics(
      double finalPrice, double driverEarnings) async {
    try {
      final today = DateTime.now();
      final todayStr =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      await firestore.collection('daily_statistics').doc(todayStr).set({
        'date': todayStr,
        'totalTrips': FieldValue.increment(1),
        'totalRevenue': FieldValue.increment(finalPrice),
        'totalDriverEarnings': FieldValue.increment(driverEarnings),
        'totalAdminEarnings': FieldValue.increment(finalPrice - driverEarnings),
        'lastUpdated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      logger.w('خطأ في تحديث الإحصائيات: $e');
    }
  }

  bool _isStartingListener = false;
  final _lock = Lock();

  Future<void> startListeningForRequests() async {
    await _lock.synchronized(() async {
      if (_isStartingListener) {
        logger.w('⚠️ محاولة بدء الاستماع مرة أخرى أثناء التهيئة');
        return;
      }
      _isStartingListener = true;

      try {
        // ✅ إلغاف الاشتراك السابق
        _streamManager.cancel('trip_requests');
        tripRequests.clear();

        final driverId = authController.currentUser.value?.id;
        if (driverId == null) {
          logger.w('⚠️ لا يمكن بدء الاستماع: معرف السائق غير موجود');
          return;
        }

        if (isOnTrip.value) {
          logger.i('🔇 السائق في رحلة، تم إيقاف الاستماع لطلبات جديدة');
          return;
        }

        if (!isOnline.value) {
          logger.i('🔇 السائق غير متصل، لن يتم الاستماع لطلبات جديدة');
          return;
        }

        logger.i(
            '🎧 [${DateTime.now()}] بدء الاستماع لطلبات الرحلات للسائق: $driverId');
        logger.i(
            '   📍 الحالة: متصل=${isOnline.value}, متاح=${isAvailable.value}, في رحلة=${isOnTrip.value}');

        _streamManager.listen(
          'trip_requests',
          firestore
              .collection('trip_requests')
              .where('driverId', isEqualTo: driverId)
              .where('status', isEqualTo: 'pending'),
          (snapshot) {
            if (snapshot.metadata.hasPendingWrites) {
              logger.d('⏳ تجاهل التغييرات المحلية');
              return;
            }

            if (snapshot.docs.isEmpty) {
              logger.d('📭 لا توجد طلبات حالياً');
              if (tripRequests.isNotEmpty) {
                tripRequests.clear();
              }
            } else {
              logger.i(
                  '📨 [${DateTime.now()}] استلام ${snapshot.docs.length} طلب من Firestore');
              _handleTripRequestsUpdate(snapshot);
            }
          },
          onError: (error) {
            logger.e('❌ خطأ في الاستماع: $error');
            _streamManager.cancel('trip_requests');

            // ✅ إعادة المحاولة بشكل ذكي
            Future.delayed(const Duration(seconds: 3), () {
              if (isOnline.value &&
                  !isOnTrip.value &&
                  !_streamManager.isListening('trip_requests')) {
                logger.i('🔄 إعادة محاولة الاستماع...');
                startListeningForRequests();
              }
            });
          },
        );

        logger.i('✅ تم بدء الاستماع بنجاح');
      } catch (e) {
        logger.e('❌ فشل بدء الاستماع: $e');
      } finally {
        _isStartingListener = false;
      }
    });
  }

  void _cleanupRequestsListener() {
    logger.i('🛑 إيقاف الاستماع للطلبات');
    _streamManager.cancel('trip_requests');
    tripRequests.value = [];
  }

  void _handleTripRequestsUpdate(QuerySnapshot snapshot) async {
    try {
      logger.i('📨 تم استلام ${snapshot.docs.length} طلب رحلة');

      final List<TripModel> newRequests = [];

      for (var doc in snapshot.docs) {
        try {
          final data = doc.data() as Map<String, dynamic>;
          final tripId = data['tripId'] as String;

          final expiresAt = data['expiresAt'] as Timestamp?;
          if (expiresAt != null &&
              expiresAt.toDate().isBefore(DateTime.now())) {
            logger.i('⏰ طلب منتهي الصلاحية: $tripId');

            doc.reference.delete();
            continue;
          }

          if (declinedTrips.contains(tripId)) {
            logger.i('❌ طلب مرفوض مسبقاً: $tripId');
            continue;
          }

          final tripDoc = await firestore.collection('trips').doc(tripId).get();
          if (!tripDoc.exists) {
            logger.w('⚠️ رحلة غير موجودة: $tripId');
            continue;
          }

          final tripData = tripDoc.data() as Map<String, dynamic>;

          if (tripData['status'] != 'pending') {
            logger.i('✅ رحلة تم قبولها أو إلغاؤها: $tripId');

            doc.reference.delete();
            continue;
          }

          // ✅ إضافة riderType من tripDetails لو موجود
          final tripDetails = data['tripDetails'] as Map<String, dynamic>?;
          if (tripDetails != null && tripDetails['riderType'] != null) {
            tripData['riderType'] = tripDetails['riderType'];
          }

          final trip = TripModel.fromMap(tripData);
          newRequests.add(trip);

          logger.i(
              '✨ طلب رحلة صالح: ${trip.id} - من ${trip.pickupLocation.address} إلى ${trip.destinationLocation.address}');
        } catch (e) {
          logger.w('خطأ في معالجة طلب رحلة: $e');
        }
      }

      _updateTripRequestsList(newRequests);
    } catch (e) {
      logger.e('خطأ في معالجة تحديثات طلبات الرحلات: $e');
    }
  }

  void handleTripNotification(TripModel trip) {
    _showNewTripRequestNotification(1);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Get.currentRoute != AppRoutes.DRIVER_HOME) {
        Get.toNamed(AppRoutes.DRIVER_HOME, arguments: {'tripId': trip.id});
      }
    });
  }

  void _updateTripRequestsList(List<TripModel> newRequests) {
    // ✅ تنظيف القائمة القديمة تحت حماية GetX
    tripRequests.value = [];

    final uniqueRequests = <TripModel>[];
    final seen = <String>{};

    // ✅ تصفية الطلبات المكررة
    for (var trip in newRequests) {
      if (!seen.contains(trip.id)) {
        seen.add(trip.id);
        uniqueRequests.add(trip);
      }
    }

    // ✅ إضافة الطلبات الجديدة تحت حماية GetX
    tripRequests.value = uniqueRequests;

    logger.i('📋 عدد طلبات الرحلات الحالية: ${tripRequests.length}');

    if (tripRequests.isNotEmpty &&
        isOnline.value &&
        isAvailable.value &&
        !isOnTrip.value) {
      handleTripNotification(tripRequests.last);
    }
  }
void _initializeDebtListener() {
  final driverId = authController.currentUser.value?.id;
  if (driverId == null) return;

  logger.i('🔊 بدء الاستماع لتحديثات balance (الرصيد/الديون)');

  double? lastBalance;

  firestore.collection('users').doc(driverId).snapshots().listen((snapshot) {
    if (!snapshot.exists) return;

    final data = snapshot.data();
    final balance = (data?['balance'] ?? 0).toDouble();

    // 🔒 تجاهل التحديث لو القيمة ما تغيّرت
    if (lastBalance != null && balance == lastBalance) return;

    lastBalance = balance;
    currentBalance.value = balance;

    if (balance < 0) {
      logger.d('💰 تحديث: دين=${balance.abs().toInt()} د.ع');
    } else {
      logger.d('💰 تحديث: رصيد=+${balance.toInt()} د.ع');
    }
  });
}

  // void _initializeDebtListener() {
  //   final driverId = authController.currentUser.value?.id;
  //   if (driverId == null) return;

  //   logger.i('🔊 بدء الاستماع لتحديثات balance (الرصيد/الديون)');

  //   firestore.collection('users').doc(driverId).snapshots().listen((snapshot) {
  //     if (!snapshot.exists) return;
      
  //     final data = snapshot.data();
  //     final balance = (data?['balance'] ?? 0).toDouble();

  //     currentBalance.value = balance;

  //     // ✅ السالب = دين | الموجب = رصيد
  //     if (balance < 0) {
  //       logger.d('💰 تحديث: دين=${balance.abs().toInt()} د.ع');
  //     } else {
  //       logger.d('💰 تحديث: رصيد=+${balance.toInt()} د.ع');
  //     }
  //   });
  // }

  final isEndingTrip = false.obs;
  
  Future<void> endTrip(String tripId) async {
    try {
      if (tripId.isEmpty || currentTrip.value == null) {
        logger.w('⚠️ لا يمكن إنهاء الرحلة');
        return;
      }

      final trip = currentTrip.value!;
      isEndingTrip.value = true;

      logger.i('🏁 إنهاء الرحلة: $tripId');

      _streamManager.cancel('current_trip');

      // ✅ 1. تحديث حالة الرحلة أولاً
      await firestore.collection('trips').doc(tripId).update({
        'status': TripStatus.completed.name,
        'completedAt': FieldValue.serverTimestamp(),
      });

      logger.i('✅ تم تحديث حالة الرحلة إلى completed');

      currentTrip.value = null;
      isOnTrip.value = false;
      isAvailable.value = false;

      if (Get.isRegistered<MyMapController>()) {
        Get.find<MyMapController>().clearTripMarkers(tripId: tripId);
      }

      // 💳 2. حفظ حالة الدفع المعلق لضمان إظهار الصفحة
      try {
        storage.write('paymentLock', {
          'tripId': trip.id,
          'status': 'pending',
          'timestamp': DateTime.now().toIso8601String(),
        });
        logger.i('💳 Payment lock saved for trip: ${trip.id}');
      } catch (e) {
        logger.w('⚠️ تعذر حفظ حالة الدفع: $e');
      }

      // 👉 3. الانتقال لصفحة الدفع
      logger.i('💳 الانتقال لصفحة الدفع');
      await Get.offAllNamed(
        AppRoutes.DRIVER_PAYMENT_CONFIRMATION,
        arguments: {'trip': trip},
      );

      // ✅ 4. تنظيف الحالة بعد الانتقال
      Future.delayed(const Duration(milliseconds: 500), () {
        currentTrip.value = null;
        isOnTrip.value = false;
        isAvailable.value = false;
      });

      isEndingTrip.value = false;

      // ✅ 5. إعادة تفعيل الاستماع للطلبات الجديدة
      if (isOnline.value && !isOnTrip.value) {
        isAvailable.value = true;
        startListeningForRequests();
        startLocationUpdates();
      }

      logger.i('✅ تم إنهاء الرحلة');
    } catch (e) {
      isEndingTrip.value = false;
      logger.e('❌ خطأ: $e');
      Get.snackbar('خطأ', 'فشل إنهاء الرحلة',
          backgroundColor: Colors.red, colorText: Colors.white);
    }
  }
 

  void _stopListeningForRequests() {
    logger.i('🛑 إيقاف الاستماع للطلبات');
    _streamManager.cancel('trip_requests');
    tripRequests.value = [];
  }

  DateTime _lastNotificationTime = DateTime.now().subtract(const Duration(minutes: 1));

  void _showNewTripRequestNotification(int count) {
    final now = DateTime.now();
    if (now.difference(_lastNotificationTime).inSeconds < 5) return;
    _lastNotificationTime = now;

    // // Only show if app is in foreground and no other snackbar is visible
    // if (!Get.isSnackbarOpen) {
    //   Get.snackbar(
    //     '🚗 طلب رحلة جديد!',
    //     count == 1 ? 'لديك طلب رحلة جديد' : 'لديك $count طلبات رحلة جديدة',
    //     snackPosition: SnackPosition.TOP,
    //     backgroundColor: Colors.green.shade600,
    //     colorText: Colors.white,
    //     duration: const Duration(seconds: 3),
    //     margin: const EdgeInsets.all(16),
    //     borderRadius: 12,
    //     icon: const Icon(Icons.directions_car, color: Colors.white),
    //     shouldIconPulse: true,
    //     onTap: (_) => Get.offAllNamed('/driverHome'),
    //   );
    // }

    // // تشغيل الصوت
    // Future.microtask(() async {
    //   try {
    //     final player = AudioPlayer();
    //     await player.play(AssetSource('sounds/message.mp3'));
    //     logger.w('🔊 تم تشغيل صوت الإشعار');
    //   } catch (e) {
    //     logger.w('⚠️ خطأ أثناء تشغيل الصوت: $e');
    //   }
    // });
  }

  // ✅ دالة قبول موحدة
  Future<void> acceptTripRequest(TripModel trip) async {
    try {
      final canReceiveRequests = await _checkProfileCompletion();
      if (!canReceiveRequests || !canAcceptTrip(trip)) return;
      await _acceptTrip(trip);
    } catch (e) {
      logger.e('خطأ في قبول الرحلة: $e');
      Get.snackbar('خطأ', 'تعذر قبول الرحلة: ${e.toString()}',
          snackPosition: SnackPosition.TOP, backgroundColor: Colors.red, colorText: Colors.white);
    }
  }

  // ✅ دالة رفض موحدة
  Future<void> declineTripRequest(TripModel trip) async {
    try {
      logger.i('❌ رفض طلب الرحلة: ${trip.id}');
      final driverId = authController.currentUser.value?.id;
      if (driverId == null) return;

      declinedTrips.add(trip.id);
      tripRequests.removeWhere((t) => t.id == trip.id);
      await firestore.collection('trip_requests').doc('${trip.id}_$driverId').delete();
      logger.i('✅ تم رفض الطلب وحذفه من القائمة');
    } catch (e) {
      logger.w('خطأ في رفض الرحلة: $e');
    }
  }

  bool _isAcceptingTrip = false; // ✅ Flag لمنع race condition

  void _startCurrentTripListener(String tripId) {
    logger.i('🎧 بدء الاستماع لتحديثات الرحلة: $tripId');

    _streamManager.listenToDocument(
      'current_trip',
      'trips',
      tripId,
      (snapshot) async {
      // ✅ تجاهل أي تحديثات أثناء عملية القبول
      if (_isAcceptingTrip) {
        logger.d('⚠️ تجاهل التحديث أثناء عملية القبول');
        return;
      }

      if (!snapshot.exists) {
        logger.w('الرحلة $tripId حُذفت، جاري تنظيف الحالة...');
        _clearCurrentTripState();
        return;
      }

      final data = snapshot.data()!;
      TripModel updatedTrip = TripModel.fromMap(data as Map<String, dynamic>);

      // ✅ جلب بيانات الراكب والسائق عند كل تحديث للرحلة
      if (updatedTrip.riderId != null &&
          updatedTrip.riderId!.isNotEmpty &&
          updatedTrip.rider == null) {
        UserModel? fetchedRider =
            await authController.getUserById(updatedTrip.riderId!);
        if (fetchedRider != null) {
          updatedTrip = updatedTrip.copyWith(rider: fetchedRider);
          logger.d('Updated trip with fetched rider: ${fetchedRider.name}');
        }
      }

      if (updatedTrip.driverId != null &&
          updatedTrip.driverId!.isNotEmpty &&
          updatedTrip.driver == null) {
        UserModel? fetchedDriver =
            await authController.getUserById(updatedTrip.driverId!);
        if (fetchedDriver != null) {
          updatedTrip = updatedTrip.copyWith(driver: fetchedDriver);
          logger.d('Updated trip with fetched driver: ${fetchedDriver.name}');
        }
      }

      // تحديث Rx<TripModel?>
      currentTrip.value = updatedTrip;
      isOnTrip.value = updatedTrip.isActive;

      logger.i(
          '✅ تم تحديث حالة الرحلة في DriverController: ${updatedTrip.status.name}');

      // ✅ معالجة حالة الإلغاء فقط (ليس completed)
      if (updatedTrip.status == TripStatus.cancelled && !isEndingTrip.value) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (Get.currentRoute == AppRoutes.DRIVER_TRIP_TRACKING) {
            Get.offAllNamed(AppRoutes.DRIVER_HOME);
            Get.snackbar(
              'تم الإلغاء',
              'الراكب ألغى الرحلة',
              backgroundColor: Colors.orange,
              colorText: Colors.white,
            );

            // ✅ إعادة تفعيل الاستماع بعد الإلغاء
            if (isOnline.value) {
              isAvailable.value = true;
              startListeningForRequests();
              startLocationUpdates();
            }
          }
        });
        _clearCurrentTripState();
      }

      // ❌ لا نعالج completed هنا نهائياً - endTrip() هي المسؤولة
    },
      onError: (error) {
        logger.e('خطأ في الاستماع لتحديثات الرحلة: $error');
        _clearCurrentTripState();
      },
    );
  }



  bool canCompleteTrip(TripModel trip, String paymentMethod) {
    final currentBalance = authController.currentUser.value?.balance ?? 0.0;
    final tripFare = trip.fare;

    if (paymentMethod == 'cash') {
      return true;
    } else {
      return currentBalance >= tripFare;
    }
  }

  Map<String, bool> getAvailablePaymentMethods(TripModel trip) {
    final currentBalance = authController.currentUser.value?.balance ?? 0.0;
    final tripFare = trip.fare;

    return {
      'cash': true,
      'app': currentBalance >= tripFare,
    };
  }

  Future<void> completeTripWithPayment(
      TripModel trip, String paymentMethod) async {
    try {
      final tripFare = trip.fare;
      final appCommission = tripFare * 0.2;
      final driverShare = tripFare - appCommission;

      if (paymentMethod == 'cash') {
        // ✅ السائق يدفع العمولة من رصيده
        await firestore.collection('users').doc(trip.driverId).update({
          'balance': FieldValue.increment(-appCommission),
        });
        
        await _updateTripStatus(trip.id, 'completed', paymentMethod);

        Get.snackbar(
          'تم إكمال الرحلة',
          'رحلة نقدية - احصل على ${tripFare.toStringAsFixed(0)} د.ع من الراكب\nتم خصم عمولة ${appCommission.toStringAsFixed(0)} د.ع من رصيدك',
          snackPosition: SnackPosition.TOP,
          backgroundColor: Colors.green,
          colorText: Colors.white,
          duration: const Duration(seconds: 5),
        );
      } else {
        // ✅ دفع عبر التطبيق - payment_service يتولى كل شيء
        Get.snackbar(
          'معلومة',
          'الدفع عبر التطبيق يتم معالجته تلقائياً',
          snackPosition: SnackPosition.TOP,
          backgroundColor: Colors.blue,
          colorText: Colors.white,
        );
        return;
      }

      await loadEarningsData();
    } catch (e) {
      Get.snackbar(
        'خطأ',
        'حدث خطأ أثناء إكمال الرحلة: $e',
        snackPosition: SnackPosition.TOP,
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    }
  }



  Future<void> _recordPaymentTransaction(
      String userId, double amount, String type, String description) async {
    try {
      await FirebaseFirestore.instance.collection('payments').add({
        'userId': userId,
        'amount': amount,
        'type': type,
        'description': description,
        'method': amount > 0 ? 'wallet_credit' : 'wallet_debit',
        'status': 'completed',
        'createdAt': DateTime.now(),
      });
    } catch (e) {
      logger.w('خطأ في تسجيل المعاملة: $e');
    }
  }

  Future<void> _updateTripStatus(
      String tripId, String status, String paymentMethod) async {
    try {
      await FirebaseFirestore.instance.collection('trips').doc(tripId).set({
        'status': status,
        'paymentMethod': paymentMethod,
        'completedAt': DateTime.now(),
        'updatedAt': DateTime.now(),
      
      }, SetOptions(merge: true));
    } catch (e) {
      logger.w('خطأ في تحديث حالة الرحلة: $e');
    }
  }

  void showTripCompletionDialog(TripModel trip) {
    final paymentMethod = RxString('cash');

    Get.dialog(
      AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green, size: 24),
            SizedBox(width: 8),
            Text('إكمال الرحلة'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('قيمة الرحلة: ${trip.fare.toStringAsFixed(2)} د.ع'),
            Text('حصة السائق: ${(trip.fare * 0.8).toStringAsFixed(2)} د.ع'),
            Text('عمولة التطبيق: ${(trip.fare * 0.2).toStringAsFixed(2)} د.ع'),
            const SizedBox(height: 16),
            const Text('طريقة الدفع:',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Obx(() => Column(
                  children: [
                    RadioListTile<String>(
                      title: const Row(
                        children: [
                          Icon(Icons.payments, size: 20),
                          SizedBox(width: 8),
                          Text('نقدي'),
                        ],
                      ),
                      subtitle:
                          const Text('السائق يحصل على المال من الراكب مباشرة'),
                      value: 'cash',
                      groupValue: paymentMethod.value,
                      onChanged: (value) => paymentMethod.value = value!,
                      dense: true,
                    ),
                    RadioListTile<String>(
                      title: const Row(
                        children: [
                          Icon(Icons.account_balance_wallet, size: 20),
                          SizedBox(width: 8),
                          Text('عبر التطبيق'),
                        ],
                      ),
                      subtitle: const Text('يتم الدفع من محفظة الراكب'),
                      value: 'app',
                      groupValue: paymentMethod.value,
                      onChanged: (value) {
                        final currentBalance =
                            authController.currentUser.value?.balance ?? 0.0;
                        if (currentBalance >= trip.fare) {
                          paymentMethod.value = value!;
                        } else {
                          Get.snackbar(
                            'رصيد غير كافٍ',
                            'الرصيد الحالي ${currentBalance.toStringAsFixed(2)} د.ع غير كافٍ للدفع من محفظة الراكب',
                            snackPosition: SnackPosition.TOP,
                            backgroundColor: Colors.orange,
                            colorText: Colors.white,
                          );
                        }
                      },
                      dense: true,
                    ),
                  ],
                )),
            Obx(() => paymentMethod.value == 'cash'
                ? Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(top: 8),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      border: Border.all(color: Colors.amber.shade200),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info,
                            color: Colors.amber.shade700, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'تأكد من تحصيل المبلغ من الراكب نقداً',
                            style: TextStyle(
                              color: Colors.amber.shade700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox()),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              Get.back();
              await completeTripWithPayment(trip, paymentMethod.value);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: const Text('إكمال الرحلة'),
          ),
        ],
      ),
    );
  }

  Future<void> markDriverArrived(String tripId) async {
    try {
      final trip = currentTrip.value;
      if (trip == null) return;

      await firestore.collection('trips').doc(tripId).set({
        'status': 'driverArrived',
        'driverArrivedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // ✅ إرسال إشعار للراكب
      if (trip.riderId != null) {
        await firestore.collection('notifications').add({
          'userId': trip.riderId,
          'title': '✅ السائق وصل',
          'body': 'السائق ${trip.driver?.name ?? "السائق"} وصل إلى موقعك',
          'type': 'driver_arrived',
          'tripId': tripId,
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      if (currentTrip.value != null) {
        currentTrip.value = currentTrip.value!.copyWith(
          status: TripStatus.driverArrived,
        );
        currentTrip.refresh();
      }

      Get.snackbar(
        'تم الوصول',
        'تم إعلام الراكب بوصولك.',
        snackPosition: SnackPosition.TOP,
        backgroundColor: Colors.green.withOpacity(0.8),
        colorText: Colors.white,
      );
    } catch (e) {
      Get.snackbar(
        'خطأ',
        'حدث خطأ أثناء تحديث الحالة: $e',
        snackPosition: SnackPosition.TOP,
        backgroundColor: Colors.red.withOpacity(0.8),
        colorText: Colors.white,
      );
    }
  }

  // ✅ تم دمجها في _startUnifiedMaintenanceTimer()

  /// ✅ تنظيف شامل لجميع ماركرات الرحلة بعد الانتهاء (سائق)
  void _cleanupDriverMarkersAfterTripEnd() {
    logger.i('🧹 [سائق] بدء تنظيف ماركرات الرحلة بعد الانتهاء...');

    if (Get.isRegistered<MyMapController>()) {
      final mapCtrl = Get.find<MyMapController>();

      // ✅ مسح جميع ماركرات الرحلة
      mapCtrl.clearTripMarkers();

      // ✅ مسح polylines
      mapCtrl.polylines.clear();

      // ✅ إعادة إضافة ماركر السيارة فقط
      if (currentLocation.value != null) {
        mapCtrl.updateDriverLocationMarker(
          currentLocation.value!,
          bearing: 0.0,
        );
      }

      logger.i('✅ [سائق] تم تنظيف جميع ماركرات الرحلة');
    }

    // ✅ الرجوع للهوم فوراً
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Get.currentRoute != AppRoutes.DRIVER_HOME) {
        Get.offAllNamed(AppRoutes.DRIVER_HOME);
        logger.i('➡️ [سائق] تم الرجوع للهوم');
      }
    });
  }

 Future<void> fetchEarningsOverview() async {
  if (authController.currentUser.value == null) return;
  final driverId = authController.currentUser.value!.id;

  final now = DateTime.now();
  final startOfDay = DateTime(now.year, now.month, now.day);
  final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
  final startOfMonth = DateTime(now.year, now.month, 1);

  try {
    double todayTotal = 0;
    double weekTotal = 0;
    double monthTotal = 0;

    // === من مجموعة payment_transactions ===
    final paymentsSnap = await firestore
        .collection('payment_transactions')
        .where('driverId', isEqualTo: driverId)
        .where('timestamp', isGreaterThanOrEqualTo: Timestamp.fromDate(startOfMonth))
        .get();

    for (var doc in paymentsSnap.docs) {
      final ts = (doc['timestamp'] as Timestamp).toDate();
      final earnings = (doc['driverEarnings'] ?? 0).toDouble();

      if (ts.isAfter(startOfDay)) todayTotal += earnings;
      if (ts.isAfter(startOfWeek)) weekTotal += earnings;
      monthTotal += earnings;
    }

    // === من مجموعة driver_debts (لو فيها رحلات نقدية تخص السائق) ===
    final debtsSnap = await firestore
        .collection('driver_debts')
        .where('driverId', isEqualTo: driverId)
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(startOfMonth))
        .get();

    for (var doc in debtsSnap.docs) {
      final ts = (doc['createdAt'] as Timestamp).toDate();
      final amount = (doc['amount'] ?? 0).toDouble();
      // هنا ممكن تكون "عمولة" أو خصم، فبنطرحها من الأرباح
      if (ts.isAfter(startOfDay)) todayTotal -= amount;
      if (ts.isAfter(startOfWeek)) weekTotal -= amount;
      monthTotal -= amount;
    }

    // === من مجموعة balance_transactions (زي فكة الرحلة) ===
    final balanceSnap = await firestore
        .collection('balance_transactions')
        .where('userId', isEqualTo: driverId)
        .where('timestamp', isGreaterThanOrEqualTo: Timestamp.fromDate(startOfMonth))
        .get();

    for (var doc in balanceSnap.docs) {
      final ts = (doc['timestamp'] as Timestamp).toDate();
      final received = (doc['receivedAmount'] ?? 0).toDouble();
      if (ts.isAfter(startOfDay)) todayTotal += received;
      if (ts.isAfter(startOfWeek)) weekTotal += received;
      monthTotal += received;
    }

    // === تحديث القيم ===
    todayEarnings.value = todayTotal;
    weekEarnings.value = weekTotal;
    monthEarnings.value = monthTotal;

    // === عدد الرحلات المكتملة اليوم ===
    final tripsSnap = await firestore
        .collection('trips')
        .where('driverId', isEqualTo: driverId)
        .where('status', isEqualTo: 'completed')
        .where('completedAt', isGreaterThanOrEqualTo: Timestamp.fromDate(startOfDay))
        .get();

    completedTripsToday.value = tripsSnap.docs.length;

  } catch (e) {
    print('❌ خطأ في جلب الأرباح: $e');
  }
}
  @override
  void onClose() {
    _streamManager.cancelAll();
    _timerManager.cancelAll();
    super.onClose();
  }
}
