import 'package:get_storage/get_storage.dart';

class StorageService {
  final GetStorage _box = GetStorage();

  // Keys
  static const String _userIdKey = 'user_id';
  static const String _riderTypeKey = 'selected_rider_type';

  // Save user session
  Future<void> saveUserSession(String userId) async {
    await _box.write(_userIdKey, userId);
  }

  // Load user session
  String? getUserId() {
    return _box.read<String?>(_userIdKey);
  }

  // Clear all user data
  Future<void> clearUserSession() async {
    await _box.remove(_userIdKey);
    await _box.remove(_riderTypeKey);
    // ... add any other keys to remove on logout
  }
}