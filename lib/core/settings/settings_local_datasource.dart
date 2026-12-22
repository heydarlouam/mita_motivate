

import 'package:mita_motivate/core/storage/app_storage.dart';

class SettingsLocalDataSource {
  final AppStorage storage;
  SettingsLocalDataSource(this.storage);

  // ThemeMode as string: system/light/dark
  String loadThemeMode() {
    return storage.getString(StorageKeys.themeMode) ?? "system";
  }

  Future<void> saveThemeMode(String value) {
    return storage.setString(StorageKeys.themeMode, value);
  }
  double loadTextScale() {
    final s = storage.getString(StorageKeys.textScale);
    final v = double.tryParse(s ?? "");
    return (v == null) ? 1.0 : v; // ✅ دیفالت 1.00
  }

  String loadFontFamily() {
    return storage.getString(StorageKeys.fontFamily) ?? "vazir"; // دیفالت وزیر
  }

  double loadMotionSlowdown() {
    final value = storage.getString(StorageKeys.motionSlowdown);
    final parsed = double.tryParse(value ?? "");
    return (parsed ?? 1.0).clamp(0.7, 2.0).toDouble();
  }

  Future<void> saveMotionSlowdown(double value) {
    return storage.setString(
      StorageKeys.motionSlowdown,
      value.toStringAsFixed(1),
    );
  }


  Future<void> saveTextScale(double value) {
    return storage.setString(StorageKeys.textScale, value.toStringAsFixed(2));
  }


  Future<void> saveFontFamily(String value) {
    return storage.setString(StorageKeys.fontFamily, value);
  }
}