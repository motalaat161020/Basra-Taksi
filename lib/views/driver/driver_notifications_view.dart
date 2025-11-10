import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:basra_taksi/services/notification/notification_service.dart';
import 'package:basra_taksi/controllers/auth_controller.dart';
import 'package:basra_taksi/routes/app_routes.dart';
import 'package:timeago/timeago.dart' as timeago;

class DriverNotificationsView extends StatefulWidget {
  const DriverNotificationsView({super.key});

  @override
  State<DriverNotificationsView> createState() => _DriverNotificationsViewState();
}

class _DriverNotificationsViewState extends State<DriverNotificationsView> {
  final notificationService = NotificationService.to;
  final authController = Get.find<AuthController>();

  @override
  void initState() {
    super.initState();
    timeago.setLocaleMessages('ar', timeago.ArMessages());
  }

  @override
  Widget build(BuildContext context) {
    final userId = authController.currentUser.value?.id;

    if (userId == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('الإشعارات'),
          centerTitle: true,
          backgroundColor: Colors.orange,
          foregroundColor: Colors.white,
        ),
        body: const Center(child: Text('يرجى تسجيل الدخول')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإشعارات'),
        centerTitle: true,
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
        actions: [
          PopupMenuButton(
            icon: const Icon(Icons.more_vert),
            onOpened: () {},
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'mark_all',
                child: const Row(
                  children: [
                    Icon(Icons.done_all, size: 20),
                    SizedBox(width: 8),
                    Text('تعليم الكل كمقروء'),
                  ],
                ),
                onTap: () => _markAllAsRead(userId),
              ),
              PopupMenuItem(
                value: 'clear_all',
                child: const Row(
                  children: [
                    Icon(Icons.clear_all, size: 20, color: Colors.red),
                    SizedBox(width: 8),
                    Text('مسح الكل', style: TextStyle(color: Colors.red)),
                  ],
                ),
                onTap: () => _clearAll(userId),
              ),
            ],
          ),
        ],
      ),
      body: Obx(() {
        if (!notificationService.notifEnabled.value) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.notifications_off, size: 80, color: Colors.grey[400]),
                const SizedBox(height: 16),
                const Text(
                  'الإشعارات متوقفة 🔕',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 8),
                Text(
                  'قم بتفعيل الإشعارات من الإعدادات',
                  style: TextStyle(color: Colors.grey[600]),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () => Get.toNamed(AppRoutes.DRIVER_SETTINGS),
                  icon: const Icon(Icons.settings),
                  label: const Text('الذهاب للإعدادات'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          );
        }

        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('notifications')
              .where('userId', isEqualTo: userId)
              .orderBy('timestamp', descending: true)
              .limit(50)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return Center(child: Text('حدث خطأ: ${snapshot.error}'));
            }

            final notifications = snapshot.data?.docs ?? [];

            if (notifications.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.notifications_none, size: 80, color: Colors.grey[400]),
                    const SizedBox(height: 16),
                    const Text(
                      'لا توجد إشعارات',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'ستظهر إشعارات رحلاتك هنا',
                      style: TextStyle(color: Colors.grey[600]),
                    ),
                  ],
                ),
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: notifications.length,
              separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
              itemBuilder: (context, index) {
                final doc = notifications[index];
                final data = doc.data() as Map<String, dynamic>;
                return _NotificationTile(
                  notifId: doc.id,
                  data: data,
                  userId: userId,
                );
              },
            );
          },
        );
      }),
    );
  }

  void _markAllAsRead(String userId) {
    FirebaseFirestore.instance
        .collection('notifications')
        .where('userId', isEqualTo: userId)
        .where('read', isEqualTo: false)
        .get()
        .then((snapshot) {
      final batch = FirebaseFirestore.instance.batch();
      for (var doc in snapshot.docs) {
        batch.update(doc.reference, {'read': true});
      }
      batch.commit();
    });
  }

  void _clearAll(String userId) {
    Get.dialog(
      AlertDialog(
        title: const Text('مسح جميع الإشعارات'),
        content: const Text('هل أنت متأكد من مسح جميع الإشعارات؟'),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () {
              FirebaseFirestore.instance
                  .collection('notifications')
                  .where('userId', isEqualTo: userId)
                  .get()
                  .then((snapshot) {
                final batch = FirebaseFirestore.instance.batch();
                for (var doc in snapshot.docs) {
                  batch.delete(doc.reference);
                }
                batch.commit();
              });
              Get.back();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('مسح'),
          ),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final String notifId;
  final Map<String, dynamic> data;
  final String userId;

  const _NotificationTile({
    required this.notifId,
    required this.data,
    required this.userId,
  });

  @override
  Widget build(BuildContext context) {
    final type = data['type'] ?? 'general';
    final isRead = data['read'] ?? false;
    final timestamp = data['timestamp'] as Timestamp?;
    
    final icon = _getIcon(type);
    final color = _getColor(type);

    return Container(
      color: isRead ? null : Colors.orange.withOpacity(0.05),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.15),
          child: Icon(icon, color: color, size: 24),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                data['title'] ?? 'إشعار',
                style: TextStyle(
                  fontWeight: isRead ? FontWeight.w500 : FontWeight.bold,
                ),
              ),
            ),
            if (!isRead)
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Colors.orange,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(data['body'] ?? ''),
            const SizedBox(height: 4),
            Text(
              _formatTime(timestamp),
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        onTap: () => _handleTap(context),
      ),
    );
  }

  IconData _getIcon(String type) {
    switch (type) {
      case 'new_trip':
      case 'trip_request':
        return Icons.local_taxi;
      case 'trip_complete':
      case 'payment_received':
        return Icons.check_circle;
      case 'rating':
        return Icons.star;
      case 'bonus':
      case 'incentive':
        return Icons.card_giftcard;
      case 'reminder':
      case 'document_expiry':
        return Icons.info;
      case 'wallet':
      case 'earnings':
        return Icons.account_balance_wallet;
      case 'chat':
        return Icons.chat_bubble;
      default:
        return Icons.notifications;
    }
  }

  Color _getColor(String type) {
    switch (type) {
      case 'new_trip':
      case 'trip_request':
        return Colors.orange;
      case 'trip_complete':
      case 'payment_received':
        return Colors.green;
      case 'rating':
        return Colors.amber;
      case 'bonus':
      case 'incentive':
        return Colors.purple;
      case 'reminder':
      case 'document_expiry':
        return Colors.blue;
      case 'wallet':
      case 'earnings':
        return Colors.teal;
      case 'chat':
        return Colors.cyan;
      default:
        return Colors.grey;
    }
  }

  String _formatTime(Timestamp? timestamp) {
    if (timestamp == null) return '';
    final date = timestamp.toDate();
    return timeago.format(date, locale: 'ar');
  }

  void _handleTap(BuildContext context) {
    // Mark as read
    FirebaseFirestore.instance
        .collection('notifications')
        .doc(notifId)
        .update({'read': true}).catchError((e) {
      // Silent fail if update fails
    });

    // Navigate based on type and action
    final type = data['type'] ?? 'general';
    
    if (type == 'chat') {
      final dataMap = data['data'] as Map<String, dynamic>? ?? {};
      final senderId = dataMap['senderId']?.toString() ?? '';
      final senderName = dataMap['senderName']?.toString() ?? '';
      final senderType = dataMap['senderType']?.toString() ?? '';
      final tripId = dataMap['tripId']?.toString() ?? '';
      
      if (senderId.isNotEmpty && tripId.isNotEmpty) {
        final currentUserType = senderType == 'rider' ? 'driver' : 'rider';
        
        Get.toNamed(AppRoutes.CHAT, arguments: {
          'otherUserId': senderId,
          'otherUserName': senderName.isNotEmpty ? senderName : 'مستخدم',
          'tripId': tripId,
          'currentUserType': currentUserType,
        });
      }
    } else if (type == 'new_trip' || type == 'trip_request') {
      final dataMap = data['data'] as Map<String, dynamic>? ?? {};
      final tripId = dataMap['tripId']?.toString();
      if (tripId != null && tripId.isNotEmpty) {
        Get.toNamed(AppRoutes.DRIVER_TRIP_TRACKING, arguments: {'tripId': tripId});
      }
    } else if (type == 'trip_complete' || type == 'payment_received') {
      Get.toNamed(AppRoutes.DRIVER_WALLET);
    } else if (type == 'rating') {
      Get.toNamed(AppRoutes.DRIVER_TRIP_HISTORY);
    } else if (type == 'document_expiry') {
      Get.toNamed(AppRoutes.DRIVER_DOCUMENTS);
    } else if (type == 'wallet' || type == 'earnings' || type == 'bonus') {
      Get.toNamed(AppRoutes.DRIVER_WALLET);
    }
  }
}
