import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class RiderHelpView extends StatelessWidget {
  const RiderHelpView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المساعدة والدعم'),
        centerTitle: true,
      ),
      body: ListView(
        children: [
          _buildSection(
            'تواصل معنا',
            [
              _buildContactTile(
                icon: Icons.phone,
                title: 'الاتصال الهاتفي',
                subtitle: '+964 123 456 789',
                onTap: () => _launchPhone('+964123456789'),
              ),
              _buildContactTile(
                icon: Icons.email,
                title: 'البريد الإلكتروني',
                subtitle: 'support@basrataksi.iq',
                onTap: () => _launchEmail('support@basrataksi.iq'),
              ),
              _buildContactTile(
                icon: Icons.chat,
                title: 'الدردشة المباشرة',
                subtitle: 'متاح 24/7',
                onTap: () {
                  // Open chat
                },
              ),
            ],
          ),
          _buildSection(
            'الأسئلة الشائعة',
            [
              _buildFaqTile(
                'كيف أطلب رحلة؟',
                'حدد موقع الانطلاق والوجهة على الخريطة، ثم اضغط على "طلب رحلة".',
              ),
              _buildFaqTile(
                'كيف أدفع تكلفة الرحلة؟',
                'يمكنك الدفع نقداً للسائق أو عبر المحفظة الإلكترونية في التطبيق.',
              ),
              _buildFaqTile(
                'ماذا أفعل إذا نسيت شيئاً في السيارة؟',
                'تواصل مع السائق مباشرة عبر التطبيق أو اتصل بخدمة العملاء.',
              ),
              _buildFaqTile(
                'كيف أقيّم السائق؟',
                'بعد انتهاء الرحلة، يمكنك تقييم السائق من 1 إلى 5 نجوم وكتابة تعليق.',
              ),
              _buildFaqTile(
                'هل يمكنني إلغاء الرحلة؟',
                'نعم، يمكنك إلغاء الرحلة قبل وصول السائق، لكن قد تُفرض رسوم إلغاء.',
              ),
            ],
          ),
          _buildSection(
            'الإبلاغ عن مشكلة',
            [
              ListTile(
                leading: Icon(Icons.report_problem, color: Colors.red[700]),
                title: const Text('مشكلة في الرحلة'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () {},
              ),
              ListTile(
                leading: Icon(Icons.attach_money, color: Colors.blue[700]),
                title: const Text('مشكلة في الدفع'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () {},
              ),
              ListTile(
                leading: Icon(Icons.feedback, color: Colors.blue[700]),
                title: const Text('اقتراح أو ملاحظة'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () {},
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              color: Colors.blue[50],
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Icon(Icons.support_agent, size: 60, color: Colors.blue[700]),
                    const SizedBox(height: 12),
                    const Text(
                      'فريق الدعم متاح لمساعدتك',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'نحن هنا لخدمتك على مدار الساعة',
                      style: TextStyle(color: Colors.grey[700]),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        ...children,
        const Divider(height: 24, thickness: 6),
      ],
    );
  }

  Widget _buildContactTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: Colors.blue[700]),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
      onTap: onTap,
    );
  }

  Widget _buildFaqTile(String question, String answer) {
    return ExpansionTile(
      leading: Icon(Icons.help_outline, color: Colors.blue[700]),
      title: Text(question),
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            answer,
            style: const TextStyle(height: 1.5),
          ),
        ),
      ],
    );
  }

  void _launchPhone(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _launchEmail(String email) async {
    final uri = Uri.parse('mailto:$email');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }
}
