import 'dart:convert';
import 'package:mita_motivate/core/storage/app_storage.dart';

class SettingsLocalDataSource {
  final AppStorage storage;
  SettingsLocalDataSource(this.storage);

  String _scope = "guest";
  String _key(String key) => "${_scope}::${key}";

  /// Separates guest preferences from every signed-in account.
  /// Existing unscoped preferences are migrated to the first account only.
  Future<void> setScope(String? userId) async {
    final nextScope = userId == null ? "guest" : "user_${userId}";
    if (nextScope == _scope) return;
    _scope = nextScope;
    if (userId == null) return;

    const legacyKeys = [
      StorageKeys.themeMode,
      StorageKeys.textScale,
      StorageKeys.fontFamily,
      StorageKeys.motionSlowdown,
      StorageKeys.colorPalette,
      StorageKeys.customPaletteColor,
      StorageKeys.customPaletteTarget,
      StorageKeys.sectionColors,
    ];
    for (final key in legacyKeys) {
      final scopedKey = _key(key);
      if (storage.getString(scopedKey) != null) continue;

      // Preserve the active guest's personalization when they create their
      // first account on this device. A pre-existing cloud profile still wins.
      final guestValue = storage.getString('guest::$key');
      if (guestValue != null) {
        await storage.setString(scopedKey, guestValue);
        continue;
      }

      final legacyValue = storage.getString(key);
      if (legacyValue == null) continue;
      await storage.setString(scopedKey, legacyValue);
      await storage.remove(key);
    }
  }

  Future<void> clearGuestScope() async {
    const keys = [
      StorageKeys.themeMode,
      StorageKeys.textScale,
      StorageKeys.fontFamily,
      StorageKeys.motionSlowdown,
      StorageKeys.colorPalette,
      StorageKeys.customPaletteColor,
      StorageKeys.customPaletteTarget,
      StorageKeys.sectionColors,
    ];
    for (final key in keys) {
      await storage.remove('guest::$key');
    }
  }

  String loadThemeMode() =>
      storage.getString(_key(StorageKeys.themeMode)) ?? "system";

  Future<void> saveThemeMode(String value) =>
      storage.setString(_key(StorageKeys.themeMode), value);

  double loadTextScale() {
    final value = double.tryParse(
      storage.getString(_key(StorageKeys.textScale)) ?? "",
    );
    return (value ?? 1.0).clamp(0.85, 1.30).toDouble();
  }

  String loadFontFamily() =>
      storage.getString(_key(StorageKeys.fontFamily)) ?? "vazir";

  String loadPaletteId() =>
      storage.getString(_key(StorageKeys.colorPalette)) ?? "classic";

  int loadCustomPaletteColor() => int.tryParse(
        storage.getString(_key(StorageKeys.customPaletteColor)) ?? "",
      ) ?? 0xFF3F51B5;

  String loadCustomPaletteTarget() =>
      storage.getString(_key(StorageKeys.customPaletteTarget)) ?? "accent";

  Future<void> savePaletteId(String value) =>
      storage.setString(_key(StorageKeys.colorPalette), value);

  Future<void> saveCustomPaletteColor(int value) =>
      storage.setString(_key(StorageKeys.customPaletteColor), value.toString());

  Future<void> saveCustomPaletteTarget(String value) =>
      storage.setString(_key(StorageKeys.customPaletteTarget), value);

  Map<String, int> loadSectionColors() {
    try {
      final raw = storage.getString(_key(StorageKeys.sectionColors));
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((key, value) =>
          MapEntry(key, (value as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveSectionColors(Map<String, int> colors) =>
      storage.setString(_key(StorageKeys.sectionColors), jsonEncode(colors));

  double loadMotionSlowdown() {
    final value = double.tryParse(
      storage.getString(_key(StorageKeys.motionSlowdown)) ?? "",
    );
    return (value ?? 1.0).clamp(0.7, 2.0).toDouble();
  }

  Future<void> saveMotionSlowdown(double value) =>
      storage.setString(
        _key(StorageKeys.motionSlowdown),
        value.toStringAsFixed(1),
      );

  Future<void> saveTextScale(double value) =>
      storage.setString(
        _key(StorageKeys.textScale),
        value.toStringAsFixed(2),
      );

  Future<void> saveFontFamily(String value) =>
      storage.setString(_key(StorageKeys.fontFamily), value);

  /// Serializable snapshot used by the cross-device preferences sync.
  Map<String, dynamic> exportSnapshot() => {
    StorageKeys.themeMode: loadThemeMode(),
    StorageKeys.textScale: loadTextScale(),
    StorageKeys.fontFamily: loadFontFamily(),
    StorageKeys.motionSlowdown: loadMotionSlowdown(),
    StorageKeys.colorPalette: loadPaletteId(),
    StorageKeys.customPaletteColor: loadCustomPaletteColor(),
    StorageKeys.customPaletteTarget: loadCustomPaletteTarget(),
    StorageKeys.sectionColors: loadSectionColors(),
  };

  Future<void> importSnapshot(Map<String, dynamic> values) async {
    final mode = values[StorageKeys.themeMode]?.toString();
    if (mode != null) await saveThemeMode(mode);
    final scale = values[StorageKeys.textScale];
    if (scale is num) await saveTextScale(scale.toDouble());
    final font = values[StorageKeys.fontFamily]?.toString();
    if (font != null) await saveFontFamily(font);
    final motion = values[StorageKeys.motionSlowdown];
    if (motion is num) await saveMotionSlowdown(motion.toDouble());
    final palette = values[StorageKeys.colorPalette]?.toString();
    if (palette != null) await savePaletteId(palette);
    final customColor = values[StorageKeys.customPaletteColor];
    if (customColor is num) await saveCustomPaletteColor(customColor.toInt());
    final target = values[StorageKeys.customPaletteTarget]?.toString();
    if (target != null) await saveCustomPaletteTarget(target);
    final rawColors = values[StorageKeys.sectionColors];
    if (rawColors is Map) {
      await saveSectionColors(rawColors.map(
        (key, value) => MapEntry(key.toString(), (value as num).toInt()),
      ));
    }
  }
}
