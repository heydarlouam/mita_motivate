import "dart:convert";
import "package:shared_preferences/shared_preferences.dart";

import "app_storage.dart";

class SharedPrefsStorage implements AppStorage {
  final SharedPreferences prefs;
  SharedPrefsStorage(this.prefs);

  @override
  Future<void> setString(String key, String value) => prefs.setString(key, value);

  @override
  String? getString(String key) => prefs.getString(key);

  @override
  Future<void> setInt(String key, int value) => prefs.setInt(key, value);

  @override
  int? getInt(String key) => prefs.getInt(key);

  @override
  Future<void> setBool(String key, bool value) => prefs.setBool(key, value);

  @override
  bool? getBool(String key) => prefs.getBool(key);

  @override
  Future<void> remove(String key) => prefs.remove(key);

  @override
  Future<void> reload() => prefs.reload();

  // ذخیره List<String> به صورت JSON (برای کنترل بهتر و versioning)
  @override
  Future<void> setStringList(String key, List<String> values) async {
    final unique = values.toSet().toList();
    await prefs.setString(key, jsonEncode(unique));
  }

  @override
  List<String> getStringList(String key) {
    final raw = prefs.getString(key);
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.whereType<String>().toList();
      return [];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> setDouble(String key, double value) => prefs.setDouble(key, value);

  @override
  double? getDouble(String key) => prefs.getDouble(key);

}