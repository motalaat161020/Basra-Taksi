import 'package:flutter/material.dart';

class DriverDocumentsView extends StatelessWidget {
  const DriverDocumentsView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الوثائق'),
        centerTitle: true,
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _DocumentCard(
            title: 'رخصة القيادة',
            icon: Icons.card_membership,
            status: 'معتمدة',
            statusColor: Colors.green,
            expiryDate: '2026/05/15',
            onTap: () {},
          ),
          const SizedBox(height: 16),
          _DocumentCard(
            title: 'تأمين المركبة',
            icon: Icons.shield,
            status: 'معتمدة',
            statusColor: Colors.green,
            expiryDate: '2025/12/31',
            onTap: () {},
          ),
          const SizedBox(height: 16),
          _DocumentCard(
            title: 'رخصة السيارة',
            icon: Icons.description,
            status: 'قيد المراجعة',
            statusColor: Colors.orange,
            expiryDate: '2026/03/20',
            onTap: () {},
          ),
          const SizedBox(height: 16),
          _DocumentCard(
            title: 'الهوية الشخصية',
            icon: Icons.person,
            status: 'معتمدة',
            statusColor: Colors.green,
            expiryDate: '2028/01/10',
            onTap: () {},
          ),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.blue[700]),
                      const SizedBox(width: 8),
                      const Text(
                        'ملاحظات مهمة',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '• تأكد من تحديث وثائقك قبل انتهاء صلاحيتها\n'
                    '• الوثائق منتهية الصلاحية ستؤدي لإيقاف حسابك\n'
                    '• يجب أن تكون الوثائق واضحة وقابلة للقراءة\n'
                    '• مدة مراجعة الوثائق 24-48 ساعة',
                    style: TextStyle(height: 1.5),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DocumentCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final String status;
  final Color statusColor;
  final String expiryDate;
  final VoidCallback onTap;

  const _DocumentCard({
    required this.title,
    required this.icon,
    required this.status,
    required this.statusColor,
    required this.expiryDate,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.orange, size: 32),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            status,
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'ينتهي: $expiryDate',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}
