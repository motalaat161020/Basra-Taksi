// === بداية الكود الجديد لـ fare_display_section.dart ===

import 'package:basra_taksi/utils/iraqi_currency_helper.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:basra_taksi/controllers/my_map_controller.dart';
import 'package:basra_taksi/services/app_settings_service.dart';

class FareDisplaySection extends StatelessWidget {
  // ✅ نستقبل totalFare مباشرةً من rider_home_view - لا حاجة لإعادة الحساب
  final RxDouble baseFare; // للعرض في breakdown
  final RxDouble totalFare; // ✅ السعر النهائي الصحيح
  final MyMapController mapController;
  final RxInt waitingTime;
  final RxBool isRoundTrip;
  final RxBool isPlusTrip;
  final Animation<double> priceAnimation;

  const FareDisplaySection({
    super.key,
    required this.baseFare,
    required this.totalFare, // ✅ أضفنا totalFare
    required this.mapController,
    required this.waitingTime,
    required this.isRoundTrip,
    required this.isPlusTrip,
    required this.priceAnimation,
  });

  @override
  Widget build(BuildContext context) {
    // ✅ عرض totalFare مباشرةً بدون إعادة حساب
    return Obx(() {
      final settings = Get.find<AppSettingsService>().currentSettings.value;
      if (settings == null) {
        return const SizedBox.shrink();
      }

      // ✅ استخدام totalFare مباشرةً - محسوب بشكل صحيح في rider_home_view
      final double finalDisplayFare = totalFare.value;

      // جلب الأسعار للعرض في breakdown
      final double plusTripFee = settings.plusTripSurcharge;
      final double additionalStopFee = settings.additionalStopCost;
      final double waitingMinuteFee = settings.waitingMinuteCost;
      final double roundTripMult = settings.roundTripMultiplier;

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(
          // ... (الديكور كما هو)
          gradient: LinearGradient(
            colors: [Colors.green.shade500, Colors.green.shade700],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            // ✅ عرض السعر النهائي مباشرةً
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('التكلفة الإجمالية',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
                AnimatedBuilder(
                  animation: priceAnimation,
                  builder: (context, child) {
                    return Transform.scale(
                      scale: priceAnimation.value,
                      child: Text(
                        '${finalDisplayFare.toStringAsFixed(0)} د.ع',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold),
                      ),
                    );
                  },
                ),
              ],
            ),

            // ✅ عرض breakdown للتوضيح فقط
            _buildFareBreakdown(
              baseFare: baseFare.value,
              plusTripFee: plusTripFee,
              additionalStopFee: additionalStopFee,
              waitingMinuteFee: waitingMinuteFee,
              roundTripMult: roundTripMult,
            ),
          ],
        ),
      );
    });
  }

  // ✅ عرض breakdown للتوضيح فقط
  Widget _buildFareBreakdown({
    required double baseFare,
    required double plusTripFee,
    required double additionalStopFee,
    required double waitingMinuteFee,
    required double roundTripMult,
  }) {
    final hasExtras = mapController.additionalStops.isNotEmpty ||
        waitingTime.value > 0 ||
        isRoundTrip.value ||
        isPlusTrip.value;

    if (!hasExtras) return const SizedBox.shrink();

    return Column(
      children: [
        Container(
            height: 1,
            color: Colors.white24,
            margin: const EdgeInsets.only(top: 4)),
        _buildBreakdownRow('التكلفة الأساسية:',
            '${IraqiCurrencyHelper.roundToNearest250(baseFare)} د.ع'),
        if (isPlusTrip.value)
          _buildBreakdownRow('بلس:', '+${plusTripFee.toStringAsFixed(0)} د.ع'),
        if (mapController.additionalStops.isNotEmpty)
          _buildBreakdownRow(
            'وجهات إضافية (${mapController.additionalStops.length}):',
            '+${(mapController.additionalStops.length * additionalStopFee).toStringAsFixed(0)} د.ع',
          ),
        if (waitingTime.value > 0)
          _buildBreakdownRow(
            'وقت انتظار (${waitingTime.value} دقيقة):',
            '+${(waitingTime.value * waitingMinuteFee).toStringAsFixed(0)} د.ع',
          ),
        if (isRoundTrip.value)
          _buildBreakdownRow(
              'ذهاب وعودة:', '×${roundTripMult.toStringAsFixed(1)}'),
      ],
    );
  }

  Widget _buildBreakdownRow(String label, String value) {
    // ... (هذه الدالة تبقى كما هي)
    return Padding(
      padding: const EdgeInsets.only(top: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white70, fontSize: 12)),
          Text(value,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
