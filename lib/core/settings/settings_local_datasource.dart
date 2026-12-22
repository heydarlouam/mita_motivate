

import 'dart:convert';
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

  String loadPaletteId() => storage.getString(StorageKeys.colorPalette) ?? "classic";
  int loadCustomPaletteColor() => int.tryParse(
      storage.getString(StorageKeys.customPaletteColor) ?? "") ?? 0xFF3F51B5;
  String loadCustomPaletteTarget() =>
      storage.getString(StorageKeys.customPaletteTarget) ?? "accent";

  Future<void> savePaletteId(String value) =>
      storage.setString(StorageKeys.colorPalette, value);
  Future<void> saveCustomPaletteColor(int value) =>
      storage.setString(StorageKeys.customPaletteColor, value.toString());
  Future<void> saveCustomPaletteTarget(String value) =>
      storage.setString(StorageKeys.customPaletteTarget, value);

  Map<String, int> loadSectionColors() {
    try {
      final raw = storage.getString(StorageKeys.sectionColors);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((key, value) => MapEntry(key, (value as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveSectionColors(Map<String, int> colors) =>
      storage.setString(StorageKeys.sectionColors, jsonEncode(colors));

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