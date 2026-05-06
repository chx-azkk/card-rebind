import 'package:shared_preferences/shared_preferences.dart';

class UserPreferencesService {
  static const _defaultPhoneKey = 'default_phone_number';

  static Future<String?> getDefaultPhoneNumber() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_defaultPhoneKey)?.trim();
    if (value == null || value.isEmpty) return null;
    return value;
  }

  static Future<void> setDefaultPhoneNumber(String phoneNumber) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_defaultPhoneKey, phoneNumber.trim());
  }

  static Future<void> clearDefaultPhoneNumber() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_defaultPhoneKey);
  }
}
