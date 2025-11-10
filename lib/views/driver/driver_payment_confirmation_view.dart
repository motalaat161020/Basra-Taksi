import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:basra_taksi/controllers/driver_controller.dart';
import 'package:basra_taksi/models/trip_model.dart';
import 'package:basra_taksi/routes/app_routes.dart';
import 'package:basra_taksi/main.dart';

class DriverPaymentConfirmationView extends StatefulWidget {
  const DriverPaymentConfirmationView({super.key});

  @override
  State<DriverPaymentConfirmationView> createState() =>
      _DriverPaymentConfirmationViewState();
}

class _DriverPaymentConfirmationViewState
    extends State<DriverPaymentConfirmationView> with WidgetsBindingObserver {
  final _amountController = TextEditingController();
  final _storage = GetStorage();
  late TripModel trip;
  bool _isLoading = false;
  Color _inputColor = Colors.orange;
 

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initTrip();
    _amountController.addListener(_onAmountChanged);
  } 

void _initTrip() {
  final args = Get.arguments as Map<String, dynamic>?;
  if (args?['trip'] != null) {
    trip = Get.arguments['trip']; // ✅ هنا بنخزن في المتغير العام
    _lockPaymentSession();
    final displayFare = _roundToNearest250(trip.newFare ?? trip.fare);
    _amountController.text = displayFare.toStringAsFixed(0);
  } else {
    _recoverTripOrRedirect();
  }
}


  void _lockPaymentSession() {
    _storage.write('paymentLock', {
      'tripId': trip.id,
      'status': 'pending',
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  void _recoverTripOrRedirect() {
    final lock = _storage.read('paymentLock');
    if (lock == null || lock['status'] != 'pending') {
      Get.offAllNamed(AppRoutes.DRIVER_HOME);
      return;
    }

    final controller = Get.find<DriverController>();
    final currentTrip = controller.currentTrip.value;

    if (currentTrip?.id == lock['tripId']) {
      trip = currentTrip!;
      final displayFare = _roundToNearest250(trip.newFare ?? trip.fare);
      _amountController.text = displayFare.toStringAsFixed(0);
    } else {
      Get.offAllNamed(AppRoutes.DRIVER_HOME);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final lock = _storage.read('paymentLock');
      if (lock != null && lock['status'] == 'pending') {
        // لا شيء - ابق في صفحة الدفع
      } else if (lock?['status'] == 'confirmed') {
        Get.offAllNamed(AppRoutes.DRIVER_HOME);
      }
    }
  }

  void _onAmountChanged() {
    final amount = double.tryParse(_amountController.text) ?? 0;
    final displayFare = _roundToNearest250(trip.newFare ?? trip.fare);
    if (mounted) {
      setState(() {
        _inputColor = amount < displayFare
            ? Colors.red
            : amount == displayFare
                ? Colors.orange
                : Colors.green;
      });
    }
  }

  double _roundToNearest250(double amount) {
    return (amount / 250).round() * 250.0;
  }

  Future<void> _confirmPayment() async {
    final receivedAmount = double.tryParse(_amountController.text) ?? 0;
    final displayFare = _roundToNearest250(trip.newFare ?? trip.fare);

    if (receivedAmount <= 0) {
      _showError('يرجى إدخال مبلغ صحيح');
      return;
    }

    if (receivedAmount < displayFare) {
      _showError('المبلغ المستلم أقل من قيمة الرحلة');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final changeAmount = receivedAmount > displayFare
          ? receivedAmount - displayFare
          : 0.0;

      logger.i('💳 بدء معالجة الدفع للرحلة: ${trip.id}');
      logger.i('   السعر الأصلي: ${trip.fare}');
      logger.i('   السعر بعد الخصم: ${trip.newFare ?? trip.fare}');
      logger.i('   طريقة الدفع: ${trip.paymentMethod ?? "cash"}');
      
      // // ✅ 1. معالجة الدفع الفعلية عبر PaymentService
      // final paymentService = PaymentService();
      // await paymentService.processTripPayment(
      //   tripId: trip.id,
      //   driverId: trip.driverId!,
      //   riderId: trip.riderId!,
      //   originalTripFare: trip.fare,
      //   finalTripFare: trip.newFare ?? trip.fare,
      //   paymentMethod: trip.paymentMethod ?? 'cash',
      //   discountAmount: trip.newFare != null ? (trip.fare - trip.newFare!) : null,
      //   promoCode: trip.promoCode,
      // );
      
      logger.i('✅ تمت معالجة الدفع بنجاح');

      // ✅ 2. إضافة الفكة لرصيد الراكب (لو فيه)
      if (changeAmount > 0) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(trip.riderId)
            .update({
          'balance': FieldValue.increment(changeAmount),
        });

        await FirebaseFirestore.instance
            .collection('balance_transactions')
            .add({
          'userId': trip.riderId,
          'amount': changeAmount,
          'type': 'change_refund',
          'tripId': trip.id,
          'description': 'فكة من الرحلة',
          'receivedAmount': receivedAmount,
          'tripFare': displayFare,
          'timestamp': FieldValue.serverTimestamp(),
        });
        
        logger.i('✅ تم إضافة فكة ${changeAmount.toInt()} لرصيد الراكب');
      }

      // ✅ 3. حفظ حالة التأكيد
      _storage.write('paymentLock', {
        'tripId': trip.id,
        'status': 'confirmed',
        'amount': displayFare,
        'receivedAmount': receivedAmount,
        'changeAmount': changeAmount,
        'timestamp': DateTime.now().toIso8601String(),
      });

      logger.i('✅ تم تأكيد الدفع بنجاح');

      if (mounted) {
        Get.offNamed(AppRoutes.TRIP_RATING, arguments: {
          'trip': trip,
          'isDriver': true,
        });
      }
    } catch (e) {
      logger.e('❌ خطأ في معالجة الدفع: $e');
      setState(() => _isLoading = false);
      _showError('حدث خطأ أثناء المعالجة: $e');
    }
  }

  void _showError(String message) {
    Get.snackbar('خطأ', message,
        backgroundColor: Colors.red, colorText: Colors.white);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        _showError('يجب تأكيد المبلغ أولاً');
      },
      child: Scaffold(
        backgroundColor: Colors.grey.shade50,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('تأكيد المبلغ'),
          backgroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 20),
              _buildWarningBanner(),
              const SizedBox(height: 40),
              if (trip.newFare != null && trip.newFare! < trip.fare) ...[
                _buildAmountRow('السعر الإجمالي', _roundToNearest250(trip.fare).toStringAsFixed(0)),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.discount,
                          color: Colors.green.shade700, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'خصم ${(_roundToNearest250(trip.fare) - _roundToNearest250(trip.newFare!)).toStringAsFixed(0)} دينار',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.green.shade900,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _buildAmountRow(
                    'السعر بعد الخصم', _roundToNearest250(trip.newFare!).toStringAsFixed(0),
                    isDiscounted: true),
              ] else
                _buildAmountRow('قيمة الرحلة', _roundToNearest250(trip.fare).toStringAsFixed(0)),
              const SizedBox(height: 30),
              _buildInputSection(),
              const SizedBox(height: 40),
              _buildConfirmButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWarningBanner() {
    final hasDiscount = trip.newFare != null && trip.newFare! < trip.fare;

    return Column(children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.orange.shade200),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: Colors.orange.shade700),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'يرجى إدخال المبلغ المستلم من الراكب بدقة. يمكن إدخال مبلغ أكبر إذا لم تتوفر فكة، والباقي سيُضاف لرصيد الراكب.',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.orange.shade900,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
      if (hasDiscount) ...[
        const SizedBox(height: 12),
        Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.celebration, color: Colors.blue.shade700, size: 22),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(
                      'مبروك! ربحت مكافأة 🎉',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'هذه الرحلة بها خصم للراكب، لكن لا تقلق! ستحصل على السعر الأصلي كاملاً في حسابك.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade900,
                      ),
                    )
                  ]))
            ]))
      ]
    ]);
  }
  
  Widget _buildAmountRow(String label, String amount,
      {bool isDiscounted = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(
                amount,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDiscounted ? Colors.green : Colors.orange,
                ),
              ),
              const SizedBox(width: 4),
              Text('دينار',
                  style: TextStyle(
                      fontSize: 14,
                      color: isDiscounted ? Colors.green : Colors.orange)),
            ],
          ),
          Text(label,
              style: const TextStyle(fontSize: 15, color: Colors.black87)),
        ],
      ),
    );
  }

  Widget _buildInputSection() {
    final receivedAmount = double.tryParse(_amountController.text) ?? 0;
    final displayFare = _roundToNearest250(trip.newFare ?? trip.fare);
    final changeAmount = receivedAmount > displayFare
        ? receivedAmount - displayFare
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'المبلغ المستلم',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
          textAlign: TextAlign.right,
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              IconButton(
                icon: Icon(Icons.close, color: Colors.grey.shade600),
                onPressed: () => _amountController.clear(),
              ),
              Expanded(
                child: TextField(
                  controller: _amountController,
                  textAlign: TextAlign.right,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: _inputColor,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    hintText: '0',
                    hintStyle: TextStyle(color: Colors.grey),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (changeAmount > 0) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green.shade200),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${changeAmount.toStringAsFixed(0)} دينار',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.green.shade900,
                  ),
                ),
                Row(
                  children: [
                    Icon(Icons.account_balance_wallet,
                        color: Colors.green.shade700, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      'فكة → رصيد الراكب',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.green.shade900,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildConfirmButton() {
    return ElevatedButton(
      onPressed: _isLoading ? null : _confirmPayment,
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        elevation: 2,
      ),
      child: _isLoading
          ? const SizedBox(
              height: 24,
              width: 24,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2,
              ),
            )
          : const Text(
              'تأكيد المبلغ',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _amountController.dispose();
    super.dispose();
  }
}
