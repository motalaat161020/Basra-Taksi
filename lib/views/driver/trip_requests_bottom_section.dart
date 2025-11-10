// import 'package:flutter/material.dart';
// import 'package:get/get.dart';
// import 'package:basra_taksi/controllers/driver_controller.dart';
// import 'package:basra_taksi/models/trip_model.dart';
// import 'package:basra_taksi/models/user_model.dart';
// import 'package:basra_taksi/views/driver/driver_card_request_widgets.dart';

// class TripRequestsBottomSection extends StatelessWidget {
//   final ValueNotifier<bool> isExpansionTileOpen;
//   final PageController tripRequestsController;
//   final int currentTripIndex;
//   final Future<UserModel?> Function(String) getRiderInfo;
//   final VoidCallback onNextTrip;
//   final VoidCallback onPreviousTrip;
//   final Function(int) onPageChanged;

//   const TripRequestsBottomSection({
//     super.key,
//     required this.isExpansionTileOpen,
//     required this.tripRequestsController,
//     required this.currentTripIndex,
//     required this.getRiderInfo,
//     required this.onNextTrip,
//     required this.onPreviousTrip,
//     required this.onPageChanged,
//   });

//   @override
//   Widget build(BuildContext context) {
//     final driverController = Get.find<DriverController>();

//     return ValueListenableBuilder<bool>(
//       valueListenable: isExpansionTileOpen,
//       builder: (context, isExpanded, _) {
//         final hasMultipleTrips = driverController.tripRequests.length > 1;

//         return Stack(
//           clipBehavior: Clip.none,
//           children: [
//             // 📌 الأسهم العائمة فوق الكارد
//               if (hasMultipleTrips) ...[
//               Positioned(
//                 top: -22,
//                 right: 20,
//                 child: _buildFloatingArrow(
//                   icon: Icons.arrow_forward_ios_rounded,
//                   onTap: onPreviousTrip,
//                 ),
//               ),
//               Positioned(
//                 top: -22,
//                 left: 20,
//                 child: _buildFloatingArrow(
//                   icon: Icons.arrow_back_ios_rounded,
//                   onTap: onNextTrip,
//                 ),
//               ),
//               ],

//             // 🎴 الكارد الأساسي - يتمدد من تحت لفوق
//      Align(
//   alignment: Alignment.bottomCenter,
//   child: AnimatedSize(
//     duration: const Duration(milliseconds: 300),
//     curve: Curves.easeInOut,
//     alignment: Alignment.bottomCenter,
//     child: ConstrainedBox(
//       constraints: BoxConstraints(
//         maxHeight: MediaQuery.of(context).size.height * 0.7,
//       ),
//       child: Container(
//         width: double.infinity,
//         decoration: BoxDecoration(
//           color: Colors.white,
//           borderRadius: const BorderRadius.only(
//             topLeft: Radius.circular(30),
//             topRight: Radius.circular(30),
//           ),
//           boxShadow: [
//             BoxShadow(
//               color: Colors.black.withOpacity(0.2),
//               blurRadius: 25,
//               offset: const Offset(0, -8),
//             ),
//           ],
//         ),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             _buildEnhancedHeader(driverController),
//             Flexible(
//               child: PageView.builder(
//                 controller: tripRequestsController,
//                 itemCount: driverController.tripRequests.length,
//                 physics: const ClampingScrollPhysics(),
//                 onPageChanged: onPageChanged,
//                 itemBuilder: (context, index) {
//                   final trip = driverController.tripRequests[index];
//                   return SingleChildScrollView(
//                     physics: const BouncingScrollPhysics(),
//                     child: TripRequestWidgets.buildTripRequestCard(
//                       trip: trip,
//                       index: index,
//                       getRiderInfo: getRiderInfo,
//                       tripRequestsController: tripRequestsController,
//                       isExpansionTileOpen: isExpansionTileOpen,
//                     ),
//                   );
//                 },
//               ),
//             ),
//           ],
//         ),
//       ),
//     ),
//   ),
// )
//   ],
//         );
//       },
//     );
//   }

//   Widget _buildEnhancedHeader(DriverController driverController) {
//     return Container(
//       padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
//       decoration: BoxDecoration(
//         gradient: LinearGradient(
//           colors: [
//             Colors.orange.shade50.withOpacity(0.5),
//             Colors.white,
//           ],
//           begin: Alignment.topCenter,
//           end: Alignment.bottomCenter,
//         ),
//         borderRadius: const BorderRadius.only(
//           topLeft: Radius.circular(30),
//           topRight: Radius.circular(30),
//         ),
//       ),
//       child: Row(
//         children: [
//           // 🚖 أيقونة
//           Container(
//             padding: const EdgeInsets.all(10),
//             decoration: BoxDecoration(
//               gradient: LinearGradient(
//                 colors: [
//                   Colors.orange.shade400,
//                   Colors.deepOrange.shade600,
//                 ],
//                 begin: Alignment.topLeft,
//                 end: Alignment.bottomRight,
//               ),
//               borderRadius: BorderRadius.circular(14),
//               boxShadow: [
//                 BoxShadow(
//                   color: Colors.orange.withOpacity(0.3),
//                   blurRadius: 8,
//                   offset: const Offset(0, 3),
//                 ),
//               ],
//             ),
//             child: const Icon(
//               Icons.local_taxi_rounded,
//               color: Colors.white,
//               size: 17,
//             ),
//           ),

//           const SizedBox(width: 12),

//           // 📝 النصوص
//           Expanded(
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 const Text(
//                   'طلبات الرحلات',
//                   style: TextStyle(
//                     fontSize: 17,
//                     fontWeight: FontWeight.bold,
//                     color: Color(0xFF1F2937),
//                     letterSpacing: -0.5,
//                   ),
//                 ),
//                 const SizedBox(height: 2),
//                 if (driverController.tripRequests.isNotEmpty)
//                   Container(
//                     padding:
//                         const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
//                     decoration: BoxDecoration(
//                       color: Colors.blue.shade100,
//                       borderRadius: BorderRadius.circular(6),
//                     ),
//                     child: Text(
// "                      tripRequestsController.riderType.toString()",
//                       style: TextStyle(
//                         color: Colors.blue.shade800,
//                         fontSize: 11,
//                         fontWeight: FontWeight.w700,
//                       ),
//                     ),
//                   ),
//               ],
//             ),
//           ),

//           // 🔢 عدد الطلبات
//           Container(
//             padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
//             decoration: BoxDecoration(
//               gradient: LinearGradient(
//                 colors: [
//                   Colors.orange.shade100,
//                   Colors.orange.shade200,
//                 ],
//                 begin: Alignment.topLeft,
//                 end: Alignment.bottomRight,
//               ),
//               borderRadius: BorderRadius.circular(18),
//               boxShadow: [
//                 BoxShadow(
//                   color: Colors.orange.withOpacity(0.25),
//                   blurRadius: 6,
//                   offset: const Offset(0, 2),
//                 ),
//               ],
//             ),
//             child: Row(
//               mainAxisSize: MainAxisSize.min,
//               children: [
//                 Icon(
//                   Icons.notifications_active_rounded,
//                   color: Colors.orange.shade800,
//                   size: 16,
//                 ),
//                 const SizedBox(width: 4),
//                 Text(
//                   '${driverController.tripRequests.length}',
//                   style: TextStyle(
//                     color: Colors.orange.shade900,
//                     fontSize: 16,
//                     fontWeight: FontWeight.bold,
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildFloatingArrow({
//     required IconData icon,
//     required VoidCallback onTap,
//   }) {
//     return Material(
//       color: Colors.transparent,
//       child: InkWell(
//         onTap: onTap,
//         borderRadius: BorderRadius.circular(30),
//         child: Container(
//           width: 52,
//           height: 52,
//           decoration: BoxDecoration(
//             gradient: LinearGradient(
//               colors: [
//                 Colors.orange.shade300,
//                 Colors.deepOrange.shade500,
//               ],
//               begin: Alignment.topLeft,
//               end: Alignment.bottomRight,
//             ),
//             shape: BoxShape.circle,
//             border: Border.all(
//               color: Colors.white,
//               width: 4,
//             ),
//             boxShadow: [
//               BoxShadow(
//                 color: Colors.orange.withOpacity(0.6),
//                 blurRadius: 15,
//                 spreadRadius: 3,
//                 offset: const Offset(0, 5),
//               ),
//               BoxShadow(
//                 color: Colors.black.withOpacity(0.15),
//                 blurRadius: 10,
//                 offset: const Offset(0, 3),
//               ),
//             ],
//           ),
//           child: Icon(
//             icon,
//             color: Colors.white,
//             size: 22,
//           ),
//         ),
//       ),
//     );
//   }
// }
