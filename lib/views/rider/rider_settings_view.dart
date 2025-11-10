import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:basra_taksi/services/notification/notification_service.dart';
import 'package:basra_taksi/controllers/auth_controller.dart';

class RiderSettingsView extends StatefulWidget {
  const RiderSettingsView({super.key});

  @override
  State<RiderSettingsView> createState() => _RiderSettingsViewState();
}

class _RiderSettingsViewState extends State<RiderSettingsView> {
  final notificationService = NotificationService.to;
  final authController = Get.find<AuthController>();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات'),
        centerTitle: true,
      ),
      body: ListView(
        children: [
          // ✅ الإشعارات - شغالة 100%
          _buildSection(
            'الإشعارات',
            [
              Obx(() => SwitchListTile(
                    secondary: Icon(Icons.notifications_active, color: Colors.blue[700]),
                    title: const Text('تفعيل الإشعارات'),
                    subtitle: const Text('استقبال جميع الإشعارات'),
                    value: notificationService.notifEnabled.value,
                    onChanged: (v) => notificationService.updateSettings(notif: v),
                  )),
              Obx(() => SwitchListTile(
                    secondary: Icon(Icons.volume_up, color: Colors.blue[700]),
                    title: const Text('الصوت'),
                    subtitle: const Text('تشغيل صوت الإشعارات'),
                    value: notificationService.soundEnabled.value,
                    onChanged: notificationService.notifEnabled.value
                        ? (v) => notificationService.updateSettings(sound: v)
                        : null,
                  )),
              Obx(() => SwitchListTile(
                    secondary: Icon(Icons.vibration, color: Colors.blue[700]),
                    title: const Text('الاهتزاز'),
                    subtitle: const Text('اهتزاز عند وصول إشعار'),
                    value: notificationService.vibEnabled.value,
                    onChanged: notificationService.notifEnabled.value
                        ? (v) => notificationService.updateSettings(vib: v)
                        : null,
                  )),
            ],
          ),
          
          // ✅ الدعم والمساعدة - شغال
          _buildSection(
            'الدعم والمساعدة',
            [
              ListTile(
                leading: Icon(Icons.help_outline, color: Colors.blue[700]),
                title: const Text('مركز المساعدة'),
                subtitle: const Text('الأسئلة الشائعة والدعم'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => Get.toNamed('/rider-help'),
              ),
            ],
          ),
          
          // ✅ معلومات التطبيق
          _buildSection(
            'معلومات التطبيق',
            [
              ListTile(
                leading: Icon(Icons.info_outline, color: Colors.blue[700]),
                title: const Text('عن التطبيق'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => Get.toNamed('/rider-about'),
              ),
              const ListTile(
                leading: Icon(Icons.verified, color: Colors.grey),
                title: Text('الإصدار'),
                subtitle: Text('1.0.0'),
              ),
            ],
          ),
          
          const SizedBox(height: 24),
          
          // ✅ حذف الحساب - شغال
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              onPressed: () => authController.showDeleteAccountDialog(userType: 'rider'),
              icon: const Icon(Icons.delete_forever, color: Colors.red),
              label: const Text('حذف الحساب', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.red),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          
          const SizedBox(height: 32),
          
          // 🎨 المعلق للمستقبل
          ExpansionTile(
            leading: Icon(Icons.construction, color: Colors.grey[400]),
            title: Text('خواص قادمة', style: TextStyle(color: Colors.grey[600])),
            subtitle: Text('سيتم إضافتها لاحقاً', style: TextStyle(fontSize: 12, color: Colors.grey[500])),
            children: [
              _buildDisabledTile('اللغة', Icons.language),
              _buildDisabledTile('نوع السيارة المفضل', Icons.directions_car),
              _buildDisabledTile('سجل المواقع', Icons.location_history),
              _buildDisabledTile('حفظ وسائل الدفع', Icons.credit_card),
              _buildDisabledTile('تغيير رقم الهاتف', Icons.lock),
              _buildDisabledTile('الدردشة المباشرة', Icons.chat_bubble_outline),
              _buildDisabledTile('سياسة الخصوصية', Icons.policy),
              _buildDisabledTile('الشروط والأحكام', Icons.description),
            ],
          ),
          
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey[700],
            ),
          ),
        ),
        ...children,
        const Divider(height: 24, thickness: 6),
      ],
    );
  }

  Widget _buildDisabledTile(String title, IconData icon) {
    return ListTile(
      leading: Icon(icon, color: Colors.grey[400]),
      title: Text(title, style: TextStyle(color: Colors.grey[500])),
      trailing: Chip(
        label: const Text('قريباً', style: TextStyle(fontSize: 10)),
        backgroundColor: Colors.grey[200],
        padding: EdgeInsets.zero,
      ),
      enabled: false,
    );
  }
}
