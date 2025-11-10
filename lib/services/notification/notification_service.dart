import 'dart:async';
import 'dart:convert';
import 'dart:typed_data'; // ✅ لـ Int64List
import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:basra_taksi/routes/app_routes.dart';
import '../../main.dart';
import '../../controllers/auth_controller.dart';
import '../../models/user_model.dart';

/// 🔔 خدمة إشعارات موحدة (دمج FCM + Local)
class NotificationService extends GetxService {
  static NotificationService get to => Get.find();

  late FirebaseMessaging _fcm;
  late FlutterLocalNotificationsPlugin _local;
  late AudioPlayer _audio;

  final notifEnabled = true.obs;
  final soundEnabled = true.obs;
  final vibEnabled = true.obs;

  String? _openChatId;
  StreamSubscription<User?>? _authSubscription;
  final List<StreamSubscription> _listeners = [];

  @override
  Future<void> onInit() async {
    super.onInit();
    await _init();
    _setupAuthListener(); // 🔥 مراقبة حالة تسجيل الدخول
  }

  Future<void> _init() async {
    try {
      _fcm = FirebaseMessaging.instance;
      _local = FlutterLocalNotificationsPlugin();
      _audio = AudioPlayer();

      await _loadSettings();
      await _requestPerms();
      await _initLocal();
      await _createChannels();
      _setupHandlers();
      await _getToken();

      logger.i('✅ الإشعارات جاهزة');
    } catch (e) {
      logger.e('❌ خطأ: $e');
    }
  }
/// 🔥 إشعار ذو أولوية عالية مع حذف تلقائي بعد 25 ثانية
Future<void> _showHighPriorityNotification({
  required String title,
  required String body,
  Map<String, dynamic>? data,
}) async {
  final notificationId = DateTime.now().millisecondsSinceEpoch.remainder(100000);
  
  final android = AndroidNotificationDetails(
    'critical',
    'حرجة',
    importance: Importance.max,
    priority: Priority.max,
    playSound: true,
    enableVibration: true,
    sound: const RawResourceAndroidNotificationSound('notification'),
    audioAttributesUsage: AudioAttributesUsage.alarm,
    vibrationPattern: Int64List.fromList([0, 1000, 500, 1000]),
    channelShowBadge: true,
    visibility: NotificationVisibility.public,
    fullScreenIntent: true,
    category: AndroidNotificationCategory.call,
    autoCancel: true,
    timeoutAfter: 25000, // 🔥 حذف تلقائي بعد 25 ثانية
  );

  await _local.show(
    notificationId,
    title,
    body,
    NotificationDetails(
      android: android,
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        sound: 'notification.mp3',
        interruptionLevel: InterruptionLevel.critical,
      ),
    ),
    payload: jsonEncode(data ?? {}),
  );

  // 🔊 تشغيل صوت إضافي لضمان التنبيه
  await _playSound('notification');
  
  // 🚀 فتح التطبيق مباشرة (حل بديل لـ fullScreenIntent)
  if (data != null) {
    await Future.delayed(const Duration(milliseconds: 500));
    _navigate(data);
  }
}
  Future<void> _requestPerms() async {
    // ✅ طلب أذونات FCM
    final settings = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      criticalAlert: true,
    );
    
    logger.i('🔔 FCM Permission: ${settings.authorizationStatus}');

    // ✅ أذونات Android Local
    final android = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    
    if (android != null) {
      final granted = await android.requestNotificationsPermission();
      logger.i('🔔 Android Local Permission: $granted');
      
      // 🔥 Android 12+ - طلب Exact Alarm للإشعارات الحرجة
      final canSchedule = await android.canScheduleExactNotifications();
      if (canSchedule == false) {
        await android.requestExactAlarmsPermission();
      }
    }
  }

  Future<void> _initLocal() async {
    const android = AndroidInitializationSettings('@mipmap/launcher_icon');
    const ios = DarwinInitializationSettings(requestAlertPermission: true, requestBadgePermission: true, requestSoundPermission: true);
    await _local.initialize(
      const InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: _onTap,
    );
  }

  Future<void> _createChannels() async {
    final plugin = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (plugin == null) return;

    // 🔥 قناة حرجة مع تجاوز Doze Mode
    await plugin.createNotificationChannel(
      const AndroidNotificationChannel(
        'critical',
        'حرجة',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        sound: RawResourceAndroidNotificationSound('notification'),
        showBadge: true,
        enableLights: true,
      ),
    );
    
    await plugin.createNotificationChannel(
      const AndroidNotificationChannel(
        'chat',
        'رسائل',
        importance: Importance.high,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('message'),
      ),
    );
  }

  void _setupHandlers() {
    FirebaseMessaging.onMessage.listen(_onForeground);
    FirebaseMessaging.onMessageOpenedApp.listen(_onBackgroundTap);
    _fcm.getInitialMessage().then((msg) { if (msg != null) _onBackgroundTap(msg); });
  }

  Future<void> _onForeground(RemoteMessage msg) async {
    if (!notifEnabled.value) return;

    final type = msg.data['type'] ?? 'general';
    final chatId = msg.data['chatId'];

    // 🔇 لو في الشات نفسه، صوت خفيف فقط
    if (type == 'chat' && chatId == _openChatId) {
      await _playSound('message');
      return;
    }

    // ✅ حالات الإشعارات مع الصوت الصحيح
    String sound = 'message';
    if (type == 'new_trip' || type == 'trip_accepted' || type == 'driver_arrived') {
      sound = 'notification';
    }

    await _show(msg);
    await _playSound(sound);
  }

  Future<void> _show(RemoteMessage msg) async {
    final notif = msg.notification;
    if (notif == null) return;

    final type = msg.data['type'] ?? 'general';
    final isCrit = type == 'new_trip' || type == 'driver_arrived';

    final android = AndroidNotificationDetails(
      isCrit ? 'critical' : 'chat',
      isCrit ? 'حرجة' : 'رسائل',
      importance: isCrit ? Importance.max : Importance.high,
      priority: isCrit ? Priority.max : Priority.high,
      playSound: soundEnabled.value,
      enableVibration: vibEnabled.value,
      sound: isCrit ? const RawResourceAndroidNotificationSound('notification') : const RawResourceAndroidNotificationSound('message'),
    );

    await _local.show(
      msg.hashCode,
      notif.title,
      notif.body,
      NotificationDetails(android: android, iOS: const DarwinNotificationDetails()),
      payload: jsonEncode(msg.data),
    );
  }

  Future<void> _playSound(String name) async {
    if (!soundEnabled.value) return;
    try {
      await _audio.play(AssetSource('sounds/$name.mp3'));
    } catch (_) {}
  }

  void _onBackgroundTap(RemoteMessage msg) => _navigate(msg.data);
  void _onTap(NotificationResponse res) {
    if (res.payload != null) _navigate(jsonDecode(res.payload!));
  }
 void _navigate(Map<String, dynamic> data) {
    final action = data['action'];
    
    // 🚀 التأكد من أن Get جاهز
    if (!Get.isRegistered<NotificationService>()) {
      logger.w('⚠️ Get not ready, scheduling navigation...');
      Future.delayed(const Duration(seconds: 1), () => _navigate(data));
      return;
    }
    
    if (action == 'open_chat') {
      Get.toNamed(AppRoutes.CHAT, arguments: data);
    } else if (action == 'new_trip_request') {
      Get.toNamed(AppRoutes.DRIVER_TRIP_TRACKING, arguments: data);
    } else if (action == 'open_tracking') {
      Get.toNamed('/trip-tracking', arguments: data);
    }
  }
  // void _navigate(Map<String, dynamic> data) {
  //   final action = data['action'];
  //   if (action == 'open_chat') {
  //     Get.toNamed('/chat', arguments: data);
  //   } else if (action == 'new_trip_request') Get.toNamed('/driver-trip-request', arguments: data);
  //   else if (action == 'open_tracking') Get.toNamed('/trip-tracking', arguments: data);
  // }

  Future<void> _getToken() async {
    final token = await _fcm.getToken();
    if (token != null) await _saveToken(token);
    _fcm.onTokenRefresh.listen(_saveToken);
  }

  Future<void> _saveToken(String token) async {
    final userId = AuthController.to.currentUser.value?.id;
    if (userId != null) {
      await FirebaseFirestore.instance.collection('users').doc(userId).update({'fcmToken': token, 'lastTokenUpdate': FieldValue.serverTimestamp()});
    }
    GetStorage().write('fcm_token', token);
  }

  void setOpenChatId(String? id) => _openChatId = id;

  /// 🔍 فحص حالة الأذونات
  Future<bool> areNotificationsEnabled() async {
    final android = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    
    if (android != null) {
      final enabled = await android.areNotificationsEnabled();
      logger.i('🔔 الإشعارات مفعّلة: $enabled');
      return enabled ?? false;
    }
    return true;
  }

  /// ⚠️ إعادة طلب الأذونات (للمستخدم يدوياً)
  Future<void> retryPermissions() async {
    await _requestPerms();
  }
  
  /// 🔋 طلب إيقاف Battery Optimization (مهم للإشعارات في Background)
  /// 💡 يجب استدعاءه عند أول فتح للتطبيق
  Future<bool> requestDisableBatteryOptimization() async {
    try {
      // 📦 فحص إذا كان مُستثنى من Battery Optimization
      final box = GetStorage();
      final alreadyAsked = box.read('battery_opt_asked') ?? false;
      
      if (alreadyAsked) {
        logger.i('✅ تم طلب إيقاف Battery Optimization مسبقاً');
        return true;
      }

      logger.i('🔋 طلب إيقاف Battery Optimization للمرة الأولى');
      
      // 🔥 عرض حوار للمستخدم
      final result = await Get.dialog<bool>(
        AlertDialog(
          title: const Text('🔋 تحسين الإشعارات'),
          content: const Text(
            'لضمان وصول الإشعارات بشكل فوري، يُفضّل تعطيل Battery Optimization لهذا التطبيق.\n\nهل تريد فتح الإعدادات؟',
            textAlign: TextAlign.right,
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              child: const Text('لاحقاً'),
            ),
            ElevatedButton(
              onPressed: () => Get.back(result: true),
              child: const Text('نعم'),
            ),
          ],
        ),
        barrierDismissible: false,
      );

      if (result == true) {
        // 📦 فتح إعدادات Battery Optimization
        // ملاحظة: يتطلب إضافة Native Code في Kotlin
        logger.i('🔥 فتح إعدادات Battery Optimization');
      }
      
      box.write('battery_opt_asked', true);
      return true;
    } catch (e) {
      logger.e('❌ خطأ في طلب Battery Optimization: $e');
      return false;
    }
  }

  /// 🔔 فحص جودة الإشعارات وعرض تنبيه إذا لزم
  Future<void> checkNotificationHealth() async {
    try {
      final enabled = await areNotificationsEnabled();
      
      if (!enabled) {
        logger.w('⚠️ الإشعارات معطّلة!');
        
        Get.snackbar(
          '⚠️ الإشعارات معطّلة',
          'يرجى تفعيل الإشعارات للحصول على تحديثات فورية',
          snackPosition: SnackPosition.TOP,
          backgroundColor: Colors.orange,
          colorText: Colors.white,
          duration: const Duration(seconds: 5),
          mainButton: TextButton(
            onPressed: () => retryPermissions(),
            child: const Text('تفعيل', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        );
      } else {
        logger.i('✅ الإشعارات مُفعّلة وتعمل بشكل صحيح');
      }
    } catch (e) {
      logger.e('❌ خطأ في فحص الإشعارات: $e');
    }
  }

  Future<void> _loadSettings() async {
    final s = GetStorage();
    notifEnabled.value = s.read('notif_enabled') ?? true;
    soundEnabled.value = s.read('sound_enabled') ?? true;
    vibEnabled.value = s.read('vib_enabled') ?? true;
  }

  Future<void> updateSettings({bool? notif, bool? sound, bool? vib}) async {
    final s = GetStorage();
    if (notif != null) { notifEnabled.value = notif; await s.write('notif_enabled', notif); }
    if (sound != null) { soundEnabled.value = sound; await s.write('sound_enabled', sound); }
    if (vib != null) { vibEnabled.value = vib; await s.write('vib_enabled', vib); }
  }

 /// 🔥 الاستماع الذكي لتغييرات Firestore (بديل Cloud Functions)
/// ⚠️ ملاحظة: الـ Listeners قد تتوقف في Background بسبب Battery Optimization
/// 💡 للحل النهائي: استخدم Cloud Functions لإرسال FCM مباشرة
void _setupAuthListener() {
  _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
    if (user != null) {
      _setupSmartListeners();
    } else {
      _cancelAllListeners();
    }
  });
}

void _cancelAllListeners() {
  for (var sub in _listeners) {
    sub.cancel();
  }
  _listeners.clear();
  GetStorage().write('listeners_initialized', false);
  logger.i('🔇 تم إلغاء جميع الـ Listeners');
}

void _setupSmartListeners() {
  final userId = AuthController.to.currentUser.value?.id;
  if (userId == null) {
    logger.w('⚠️ لا يوجد userId - تم تخطي إعداد الـ Listeners');
    return;
  }

  _cancelAllListeners();

  final box = GetStorage();
  final userType = AuthController.to.currentUser.value?.userType;

  // 🔐 منع الاشتراك المتكرر في نفس الـ Session
const alreadySetupKey = 'listeners_initialized';
if (box.read(alreadySetupKey) == true) {
  logger.i('✅ Listeners مفعلة مسبقًا - لن يتم تكرارها');
  return;
}
box.write(alreadySetupKey, true);
 
  // 🚗 إشعارات الرحلة
  _listeners.add(FirebaseFirestore.instance
      .collection('trips')
      .where('riderId', isEqualTo: userId)
      .snapshots(includeMetadataChanges: false)
      .listen((snap) {
    for (var change in snap.docChanges) {
      if (change.type == DocumentChangeType.modified) {
        final data = change.doc.data()!;
        final status = data['status'];
        final tripId = data['id'] ?? change.doc.id;
        final timestamp = data['updatedAt'];
        final driverApproved = data['driverApproved'];
        final driverApprovedAt = data['driverApprovedAt'];

        // 🔐 منع تكرار إشعارات تغيير الحالة
        final statusKey = 'trip_status_${tripId}_$status';
        final lastStatusTimestamp = box.read(statusKey);
        if (lastStatusTimestamp == timestamp) continue;

        // 🔥 إشعار موافقة/رفض السائق على تعديل الوجهة
        if (driverApproved != null) {
          final currentTimestamp = driverApprovedAt ?? timestamp ?? DateTime.now().millisecondsSinceEpoch;
          final approvalKey = 'trip_approval_${tripId}_$driverApproved';
          final lastApprovalTimestamp = box.read(approvalKey);
          
          if (lastApprovalTimestamp != currentTimestamp) {
            box.write(approvalKey, currentTimestamp);
            _showLocalNotification(
              title: driverApproved ? '✅ تم قبول التعديل' : '❌ تم رفض التعديل',
              body: driverApproved
                  ? 'وافق السائق على تعديل الوجهة'
                  : 'رفض السائق تعديل الوجهة',
              sound: 'notification',
            );
          }
        }

        // ✅ إشعارات تغيير حالة الرحلة
        box.write(statusKey, timestamp);
        
        if (status == 'accepted') {
          _showLocalNotification(
            title: '🚗 تم قبول الرحلة',
            body: 'السائق ${data['driverName']} في الطريق إليك',
            sound: 'notification',
          );
        } else if (status == 'driverArrived') {
          _showLocalNotification(
            title: '✅ السائق وصل!',
            body: '${data['driverName']} ينتظرك',
            sound: 'notification',
          );
        } else if (status == 'inProgress') {
          _showLocalNotification(
            title: '🚀 بدأت رحلتك',
            body: 'أنت في الطريق',
            sound: 'message',
          );
        }
      }
    }
  }, onError: (e) => logger.e('❌ خطأ في مراقبة الرحلات: $e')));

  // 💬 إشعارات الشات - بدون collectionGroup لتجنب index
  // 🔍 نتابع المحادثات التي المستخدم مشارك فيها
  _listeners.add(FirebaseFirestore.instance
      .collection('trip_chats')
      .where('participants.$userId', isNotEqualTo: null)
      .snapshots(includeMetadataChanges: false)
      .listen((chatSnap) {
    for (var chatDoc in chatSnap.docs) {
      final chatId = chatDoc.id;
      
      // 🔥 نستمع للرسائل في هذه المحادثة فقط
      chatDoc.reference
          .collection('messages')
          .where('receiverId', isEqualTo: userId)
          .orderBy('timestamp', descending: true)
          .limit(1)
          .snapshots(includeMetadataChanges: false)
          .listen((msgSnap) {
        for (var change in msgSnap.docChanges) {
          if (change.type == DocumentChangeType.added) {
            final data = change.doc.data();
            if (data == null) continue;

            final messageId = change.doc.id;
            final timestamp = data['timestamp'];
            
            // 🔇 تجاهل لو المستخدم في نفس الشات
            if (chatId == _openChatId) continue;
            
            // 🔇 منع التكرار باستخدام timestamp
            final msgKey = 'chat_msg_${chatId}_$messageId';
            final lastMsgTimestamp = box.read(msgKey);
            if (lastMsgTimestamp == timestamp) continue;

            box.write(msgKey, timestamp);
            _showLocalNotification(
              title: '💬 ${data['senderName'] ?? 'رسالة جديدة'}',
              body: data['message'] ?? '',
              sound: 'message',
            );
          }
        }
      }, onError: (e) => logger.e('❌ خطأ في مراقبة رسائل $chatId: $e'));
    }
  }, onError: (e) => logger.e('❌ خطأ في مراقبة المحادثات: $e')));

  
  // 🎉 إشعار موافقة الحساب (مرة واحدة فقط)
  _listeners.add(FirebaseFirestore.instance
      .collection('users')
      .doc(userId)
      .snapshots(includeMetadataChanges: false)
      .listen((snap) {
    if (!snap.exists) return;
    final data = snap.data()!;
    final isApproved = data['isApproved'] ?? false;
    final updatedAt = data['updatedAt'];
    final prevKey = 'prev_isApproved_$updatedAt';

    // ❌ منع التكرار
    if (box.read(prevKey) == true) return;

    if (isApproved == true) {
      _showLocalNotification(
        title: '🎉 تمت الموافقة!',
        body: 'مرحباً بك في تكسي البصرة',
        sound: 'notification',
      );
      box.write(prevKey, true);
    }
  }, onError: (e) => logger.e('❌ خطأ في مراقبة حالة الحساب: $e')));

  // 🚕 إشعارات طلبات الرحلة للسائقين
   if (userType == UserType.driver) {
    _listeners.add(FirebaseFirestore.instance
        .collection('trip_requests')
        .where('driverId', isEqualTo: userId)
        .where('status', isEqualTo: 'pending')
        .snapshots(includeMetadataChanges: false)
        .listen((snap) {
      for (var change in snap.docChanges) {
        if (change.type == DocumentChangeType.added) {
          final data = change.doc.data()!;
          final requestId = change.doc.id;
          final createdAt = data['createdAt'];

          // 🧠 امنع تكرار نفس الطلب
          final reqKey = 'shown_trip_req_${requestId}_$createdAt';
          if (box.read(reqKey) == true) continue;
          box.write(reqKey, true);

          final details = data['tripDetails'] as Map<String, dynamic>;
  
          // 🔥 إشعار بفتح تلقائي للتطبيق
          _showHighPriorityNotification(
            title: '🚗 طلب رحلة جديد',
            body: 'من ${details['pickupAddress']} إلى ${details['destinationAddress']}',
            data: {
              'tripId': requestId,
              'action': 'new_trip_request',
            },
          );
        }
      }
    }, onError: (e) => logger.e('❌ خطأ في مراقبة طلبات الرحلات: $e')));
  }

  // 🔔 إشعارات الأدمن (الـ Dashboard)
  // 🎯 نستخدم Query مُحسّن لتقليل استهلاك الموارد
  var adminQuery = FirebaseFirestore.instance
      .collection('notifications')
      .where('type', isEqualTo: 'admin_notification')
      .orderBy('createdAt', descending: true)
      .limit(20); // آخر 20 إشعار فقط

  // 🎯 تحسين الفلترة حسب نوع المستخدم
  if (userType == UserType.driver) {
    adminQuery = FirebaseFirestore.instance
        .collection('notifications')
        .where('type', isEqualTo: 'admin_notification')
        .where('target', whereIn: ['all', 'drivers'])
        .orderBy('createdAt', descending: true)
        .limit(20);
  } else if (userType == UserType.rider) {
    adminQuery = FirebaseFirestore.instance
        .collection('notifications')
        .where('type', isEqualTo: 'admin_notification')
        .where('target', whereIn: ['all', 'riders'])
        .orderBy('createdAt', descending: true)
        .limit(20);
  }

  _listeners.add(adminQuery.snapshots(includeMetadataChanges: false).listen((snap) {
    final now = DateTime.now().millisecondsSinceEpoch;
    
    for (var change in snap.docChanges) {
      if (change.type == DocumentChangeType.added) {
        final data = change.doc.data();
        if (data == null) continue;

        final notifId = change.doc.id;
        final target = data['target'];
        final specificUserId = data['userId'];
        final expiresAt = (data['expiresAt'] as Timestamp?)?.millisecondsSinceEpoch;
        final createdAt = (data['createdAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
        
        // ⏰ تجاهل المنتهية
        if (expiresAt != null && now > expiresAt) {
          logger.d('⏰ إشعار منتهي: $notifId');
          continue;
        }
        
        // 🕐 تجاهل الإشعارات القديمة جداً (أكثر من ساعة)
        if (createdAt > 0 && (now - createdAt) > 3600000) {
          logger.d('⏰ إشعار قديم: $notifId');
          continue;
        }
        
        // 🎯 فلترة حسب المستخدم
        bool shouldShow = false;
        if (target == 'all') {
          shouldShow = true;
        } else if (target == 'drivers' && userType == UserType.driver) {
          shouldShow = true;
        } else if (target == 'riders' && userType == UserType.rider) {
          shouldShow = true;
        } else if (target == 'user' && specificUserId == userId) {
          shouldShow = true;
        }

        if (!shouldShow) {
          logger.d('🎯 إشعار غير مستهدف: $notifId');
          continue;
        }

        // 🔐 منع التكرار المطلق
        final notifKey = 'admin_notif_$notifId';
        if (box.read(notifKey) == true) {
          logger.d('🔐 إشعار سبق عرضه: $notifId');
          continue;
        }
        box.write(notifKey, true);

        logger.i('🔔 عرض إشعار أدمن: ${data['title']}');
        _showLocalNotification(
          title: data['title'] ?? 'إشعار',
          body: data['message'] ?? '',
          sound: 'notification',
        );
      }
    }
  }, onError: (e) => logger.e('❌ خطأ في مراقبة إشعارات الأدمن: $e')));

  logger.i('✅ تم تفعيل الاستماع الذكي للإشعارات بدون تكرار');
}

  

  /// 🔔 إظهار إشعار محلي مع صوت
  Future<void> _showLocalNotification({
    required String title,
    required String body,
    required String sound,
  }) async {
    if (!notifEnabled.value) return;

    final isCritical = sound == 'notification';

    await _local.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          isCritical ? 'critical' : 'chat',
          isCritical ? 'حرجة' : 'رسائل',
          importance: isCritical ? Importance.max : Importance.high,
          priority: isCritical ? Priority.max : Priority.high,
          playSound: soundEnabled.value,
          sound: RawResourceAndroidNotificationSound(sound),
        ),
        iOS: const DarwinNotificationDetails(),
      ),
    );

    await _playSound(sound);
  }

  @override
  void onClose() {
    _authSubscription?.cancel();
    _cancelAllListeners();
    _audio.dispose();
    super.onClose();
  }
}
