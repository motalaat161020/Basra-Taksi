import 'dart:async';

/// 🔥 مدير موحد للـ Timers - يقلل التكرار
class TimerManager {
  final Map<String, Timer> _timers = {};
  final Map<String, void Function()> _callbacks = {};

  /// ✅ بدء timer دوري موحد
  void startPeriodic(
    String key,
    Duration duration,
    void Function(Timer) callback, {
    bool immediate = false,
  }) {
    cancel(key);
    if (immediate) callback(Timer(Duration.zero, () {}));
    _timers[key] = Timer.periodic(duration, callback);
  }

  /// ✅ بدء timer مرة واحدة
  void startOnce(
    String key,
    Duration duration,
    void Function() callback,
  ) {
    cancel(key);
    _callbacks[key] = callback;
    _timers[key] = Timer(duration, () {
      callback();
      _timers.remove(key);
      _callbacks.remove(key);
    });
  }

  /// ✅ إلغاء timer محدد
  void cancel(String key) {
    _timers[key]?.cancel();
    _timers.remove(key);
    _callbacks.remove(key);
  }

  /// ✅ إلغاء جميع الـ timers
  void cancelAll() {
    for (var timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    _callbacks.clear();
  }

  /// ✅ فحص إذا في timer نشط
  bool isActive(String key) => _timers.containsKey(key);

  /// ✅ الحصول على الوقت المتبقي (للـ countdown)
  int? getRemainingSeconds(String key) {
    // يحتاج implementation إضافي للـ countdown logic
    return null;
  }

  void dispose() {
    cancelAll();
  }
}
