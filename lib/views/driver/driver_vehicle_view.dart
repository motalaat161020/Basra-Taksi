import 'package:flutter/material.dart';

class DriverVehicleView extends StatelessWidget {
  const DriverVehicleView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('معلومات المركبة'),
        centerTitle: true,
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () {
              // Navigate to edit vehicle
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Icon(
                      Icons.directions_car,
                      size: 80,
                      color: Colors.orange[700],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildInfoRow('نوع المركبة', 'سيدان'),
                  const Divider(),
                  _buildInfoRow('الموديل', 'تويوتا كورولا 2020'),
                  const Divider(),
                  _buildInfoRow('اللون', 'أبيض'),
                  const Divider(),
                  _buildInfoRow('رقم اللوحة', 'ب ص ر 1234'),
                  const Divider(),
                  _buildInfoRow('عدد المقاعد', '4 ركاب'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'صور المركبة',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 120,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _buildVehicleImage(),
                _buildVehicleImage(),
                _buildVehicleImage(),
                _buildAddImageButton(),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            color: Colors.blue[50],
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.verified, color: Colors.blue[700]),
                      const SizedBox(width: 8),
                      const Text(
                        'حالة المركبة',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'مركبتك معتمدة ومؤهلة لتقديم الخدمة في تاكسي البصرة',
                    style: TextStyle(height: 1.5),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () {
              // Change vehicle
            },
            icon: const Icon(Icons.swap_horiz),
            label: const Text('تغيير المركبة'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 14,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleImage() {
    return Container(
      width: 160,
      margin: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(Icons.image, size: 50, color: Colors.grey[400]),
    );
  }

  Widget _buildAddImageButton() {
    return Container(
      width: 160,
      margin: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        color: Colors.orange.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: Colors.orange, width: 2, style: BorderStyle.solid),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add_photo_alternate, size: 40, color: Colors.orange[700]),
          const SizedBox(height: 4),
          const Text('إضافة صورة'),
        ],
      ),
    );
  }
}
