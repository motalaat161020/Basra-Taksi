import 'package:basra_taksi/models/trip_model.dart';

/// 🔥 خدمة موحدة لإحصائيات الرحلات
class TripStatsService {
  /// ✅ حساب إحصائيات الراكب
  Map<String, dynamic> calculateRiderStats(List<TripModel> trips) {
    final completed = trips.where((t) => t.status == TripStatus.completed);
    final cancelled = trips.where((t) => t.status == TripStatus.cancelled);

    return {
      'totalTrips': trips.length,
      'completedTrips': completed.length,
      'cancelledTrips': cancelled.length,
      'totalSpent': completed.fold<double>(0.0, (sum, t) => sum + t.fare),
      'totalDistance': completed.fold<double>(0.0, (sum, t) => sum + t.distance),
      'averageFare': completed.isEmpty
          ? 0.0
          : completed.fold<double>(0.0, (sum, t) => sum + t.fare) /
              completed.length,
      'cancellationRate': trips.isEmpty
          ? 0.0
          : (cancelled.length / trips.length * 100),
    };
  }

  /// ✅ حساب إحصائيات السائق
  Map<String, dynamic> calculateDriverStats(
    List<TripModel> trips, {
    double commissionRate = 0.8,
  }) {
    final completed = trips.where((t) => t.status == TripStatus.completed);
    final cancelled = trips.where((t) => t.status == TripStatus.cancelled);

    final totalEarnings = completed.fold<double>(
      0.0,
      (sum, t) => sum + (t.fare * commissionRate),
    );

    return {
      'totalTrips': trips.length,
      'completedTrips': completed.length,
      'cancelledTrips': cancelled.length,
      'totalEarnings': totalEarnings,
      'totalDistance': completed.fold<double>(0.0, (sum, t) => sum + t.distance),
      'averageEarnings': completed.isEmpty
          ? 0.0
          : totalEarnings / completed.length,
      'completionRate': trips.isEmpty
          ? 0.0
          : (completed.length / trips.length * 100),
      'rating': 4.5, // TODO: حساب من التقييمات الفعلية
    };
  }

  /// ✅ تصفية الرحلات حسب الفترة
  List<TripModel> filterByPeriod(
    List<TripModel> trips,
    DateTime startDate,
    DateTime endDate,
  ) {
    return trips
        .where((trip) =>
            trip.createdAt.isAfter(startDate) &&
            trip.createdAt.isBefore(endDate))
        .toList();
  }

  /// ✅ الرحلات اليوم
  List<TripModel> getTodayTrips(List<TripModel> trips) {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));
    return filterByPeriod(trips, startOfDay, endOfDay);
  }

  /// ✅ الرحلات هذا الأسبوع
  List<TripModel> getWeekTrips(List<TripModel> trips) {
    final now = DateTime.now();
    final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
    final startDate = DateTime(startOfWeek.year, startOfWeek.month, startOfWeek.day);
    return filterByPeriod(trips, startDate, now);
  }

  /// ✅ الرحلات هذا الشهر
  List<TripModel> getMonthTrips(List<TripModel> trips) {
    final now = DateTime.now();
    final startOfMonth = DateTime(now.year, now.month, 1);
    return filterByPeriod(trips, startOfMonth, now);
  }
}
