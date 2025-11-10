import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:basra_taksi/services/notification/notification_service.dart';
import 'package:basra_taksi/controllers/auth_controller.dart';
import 'package:basra_taksi/controllers/driver_controller.dart';
import 'package:url_launcher/url_launcher.dart';

class DriverSettingsView extends StatefulWidget {
  const DriverSettingsView({super.key});

  @override
  State<DriverSettingsView> createState() => _DriverSettingsViewState();
}

class _DriverSettingsViewState extends State<DriverSettingsView> {
  final notificationService = NotificationService.to;
  final authController = Get.find<AuthController>();
  final driverController = Get.find<DriverController>();

  bool navigationVoice = true;
  String navigationApp = 'خرائط جوجل';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات'),
        centerTitle: true,
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        children: [
          // ✅ الإشعارات - شغالة 100%
          _buildSection(
            'الإشعارات',
            [
              Obx(() => SwitchListTile(
                    secondary: Icon(Icons.notifications_active, color: Colors.orange[700]),
                    title: const Text('تفعيل الإشعارات'),
                    subtitle: const Text('استقبال طلبات الرحلات'),
                    value: notificationService.notifEnabled.value,
                    onChanged: (v) => notificationService.updateSettings(notif: v),
                  )),
              Obx(() => SwitchListTile(
                    secondary: Icon(Icons.volume_up, color: Colors.orange[700]),
                    title: const Text('الصوت'),
                    subtitle: const Text('تشغيل صوت الإشعارات'),
                    value: notificationService.soundEnabled.value,
                    onChanged: notificationService.notifEnabled.value
                        ? (v) => notificationService.updateSettings(sound: v)
                        : null,
                  )),
              Obx(() => SwitchListTile(
                    secondary: Icon(Icons.vibration, color: Colors.orange[700]),
                    title: const Text('الاهتزاز'),
                    subtitle: const Text('اهتزاز عند طلب جديد'),
                    value: notificationService.vibEnabled.value,
                    onChanged: notificationService.notifEnabled.value
                        ? (v) => notificationService.updateSettings(vib: v)
                        : null,
                  )),
            ],
          ),
          
          // ✅ الرحلات - شغال جزئياً
          _buildSection(
            'الرحلات',
            [
              ListTile(
                leading: Icon(Icons.navigation, color: Colors.orange[700]),
                title: const Text('تطبيق الملاحة'),
                subtitle: Text(navigationApp),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => _showNavigationAppDialog(),
              ),
              SwitchListTile(
                secondary: Icon(Icons.record_voice_over, color: Colors.orange[700]),
                title: const Text('التوجيه الصوتي'),
                subtitle: const Text('إرشادات صوتية أثناء القيادة'),
                value: navigationVoice,
                onChanged: (v) => setState(() => navigationVoice = v),
              ),
            ],
          ),
          
          // ✅ الحساب والمركبة - شغال
          _buildSection(
            'الحساب والمركبة',
            [
              ListTile(
                leading: Icon(Icons.person, color: Colors.orange[700]),
                title: const Text('الملف الشخصي'),
                subtitle: Text(authController.currentUser.value?.name ?? ''),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => Get.toNamed('/driver-profile'),
              ),
              ListTile(
                leading: Icon(Icons.directions_car, color: Colors.orange[700]),
                title: const Text('معلومات المركبة'),
                subtitle: const Text('تفاصيل السيارة والوثائق'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => Get.toNamed('/driver-vehicle'),
              ),
              ListTile(
                leading: Icon(Icons.document_scanner, color: Colors.orange[700]),
                title: const Text('الوثائق'),
                subtitle: const Text('رخصة القيادة، تأمين المركبة'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => Get.toNamed('/driver-documents'),
              ),
            ],
          ),
          
          // ✅ الدعم والمساعدة - شغال
          _buildSection(
            'الدعم والمساعدة',
            [
              ListTile(
                leading: Icon(Icons.help_outline, color: Colors.orange[700]),
                title: const Text('مركز المساعدة'),
                subtitle: const Text('الأسئلة الشائعة والدعم'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => Get.toNamed('/driver-help'),
              ),
              ListTile(
                leading: Icon(Icons.chat_bubble_outline, color: Colors.orange[700]),
                title: const Text('الدعم الفني'),
                subtitle: const Text('تواصل مع فريق الدعم'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () async {
                  Get.back();
                  final whatsappUrl = Uri.parse("https://wa.me/9647712998898");
                  if (await canLaunchUrl(whatsappUrl)) {
                    await launchUrl(whatsappUrl, mode: LaunchMode.externalApplication);
                  } else {
                    Get.snackbar("خطأ", "لا يمكن فتح WhatsApp");
                  }
                },
              ),
            ],
          ),
          
          // ✅ معلومات التطبيق
          _buildSection(
            'معلومات التطبيق',
            [
              ListTile(
                leading: Icon(Icons.info_outline, color: Colors.orange[700]),
                title: const Text('عن التطبيق'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => Get.toNamed('/driver-about'),
              ),
              const ListTile(
                leading: Icon(Icons.verified, color: Colors.grey),
                title: Text('الإصدار'),
                subtitle: Text('1.0.0 - نسخة السائقين'),
              ),
            ],
          ),
          
          const SizedBox(height: 24),
          
          // ✅ حذف الحساب - شغال
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              onPressed: () => authController.showDeleteAccountDialog(userType: 'driver'),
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
              _buildDisabledTile('قبول تلقائي للرحلات', Icons.auto_awesome),
              _buildDisabledTile('اللغة', Icons.language),
              _buildDisabledTile('ساعات العمل المفضلة', Icons.access_time),
              _buildDisabledTile('تغيير رقم الهاتف', Icons.lock),
              _buildDisabledTile('الحساب البنكي', Icons.account_balance),
              _buildDisabledTile('سجل الأرباح', Icons.receipt_long),
              _buildDisabledTile('مشاركة الرحلة', Icons.security),
              _buildDisabledTile('جهات الاتصال الطارئة', Icons.emergency),
              _buildDisabledTile('سياسة السائقين', Icons.policy),
              _buildDisabledTile('إيقاف الحساب مؤقتاً', Icons.remove_circle_outline),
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

  void _showNavigationAppDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('اختر تطبيق الملاحة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<String>(
              title: const Text('خرائط جوجل'),
              value: 'خرائط جوجل',
              groupValue: navigationApp,
              onChanged: (v) {
                setState(() => navigationApp = v!);
                Navigator.pop(context);
              },
            ),
            RadioListTile<String>(
              title: const Text('Waze'),
              value: 'Waze',
              groupValue: navigationApp,
              onChanged: (v) {
                setState(() => navigationApp = v!);
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}
