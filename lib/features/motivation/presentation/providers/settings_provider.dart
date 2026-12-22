


import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:mita_motivate/core/services/service_locator.dart";
import "package:mita_motivate/core/settings/settings_local_datasource.dart";
import "package:mita_motivate/core/navigation/motion_timing.dart";


enum AppThemeMode { system, light, dark, smart }

class SettingsProvider extends ChangeNotifier {
  // با GetIt مقداردهی می‌شه
  late final SettingsLocalDataSource _local;

  bool isReady = false;
  AppThemeMode appThemeMode = AppThemeMode.system;
  double textScale = 1.0;
  String fontFamily = "vazir";
  double motionSlowdown = 1.0;
  String paletteId = "classic";
  int customPaletteColor = 0xFF3F51B5;
  String customPaletteTarget = "accent";

  Timer? _smartTimer;

  SettingsProvider() {
    _local = locator.get<SettingsLocalDataSource>();
    _init();
  }

  Future<void> _init() async {
    final modeStr = _local.loadThemeMode();
    appThemeMode = switch (modeStr) {
      "light" => AppThemeMode.light,
      "dark" => AppThemeMode.dark,
      "smart" => AppThemeMode.smart,
      _ => AppThemeMode.system,
    };

    textScale = _local.loadTextScale().clamp(0.85, 1.30);
    fontFamily = _local.loadFontFamily();
    motionSlowdown = _local.loadMotionSlowdown();
    MotionTiming.scale = motionSlowdown;
    paletteId = _local.loadPaletteId();
    customPaletteColor = _local.loadCustomPaletteColor();
    customPaletteTarget = _local.loadCustomPaletteTarget();

    isReady = true;

    _syncSmartTimer();
    notifyListeners();
  }

  Future<void> setAppThemeMode(AppThemeMode mode) async {
    appThemeMode = mode;
    await _local.saveThemeMode(_modeToString(mode));
    _syncSmartTimer();
    notifyListeners();
  }

  Future<void> setTextScale(double scale) async {
    textScale = scale.clamp(0.85, 1.30);
    await _local.saveTextScale(textScale);
    notifyListeners();
  }

  Future<void> setFontFamily(String family) async {
    fontFamily = family;
    await _local.saveFontFamily(family);
    notifyListeners();
  }

  /// Updates the global animation speed immediately while the slider moves.
  void previewMotionSlowdown(double value) {
    motionSlowdown = value.clamp(0.7, 2.0).toDouble();
    MotionTiming.scale = motionSlowdown;
    notifyListeners();
  }

  /// Persists the selected global animation speed on the device.
  Future<void> setMotionSlowdown(double value) async {
    previewMotionSlowdown(value);
    await _local.saveMotionSlowdown(motionSlowdown);
  }

  Color get paletteSeedColor => switch (paletteId) {
    "ocean" => const Color(0xFF008C95),
    "forest" => const Color(0xFF477A55),
    "sunset" => const Color(0xFFCE6B55),
    "custom" => Color(customPaletteColor),
    _ => const Color(0xFF3F51B5),
  };

  Future<void> selectPalette(String id) async {
    paletteId = id;
    await _local.savePaletteId(id);
    notifyListeners();
  }

  Future<void> setCustomPaletteColor(Color color) async {
    customPaletteColor = color.value;
    paletteId = "custom";
    await _local.saveCustomPaletteColor(customPaletteColor);
    await _local.savePaletteId(paletteId);
    notifyListeners();
  }

  Future<void> setCustomPaletteTarget(String target) async {
    customPaletteTarget = target;
    await _local.saveCustomPaletteTarget(target);
    notifyListeners();
  }

  ThemeMode get effectiveThemeMode {
    return switch (appThemeMode) {
      AppThemeMode.light => ThemeMode.light,
      AppThemeMode.dark => ThemeMode.dark,
      AppThemeMode.system => ThemeMode.system,
      AppThemeMode.smart => _isDayNow() ? ThemeMode.light : ThemeMode.dark,
    };
  }

  String? get resolvedFontFamily => (fontFamily == "Default") ? null : fontFamily;

  List<String> get availableFonts => const [
    "dm",
    "vazir",
    "mh",
  ];

  String? mapToThemeFontFamily(String family) {
    return switch (family) {
      "dm" => "dm",
      "vazir" => "vazir",
      "mh" => "mh",
      _ => null,
    };
  }

  void _syncSmartTimer() {
    _smartTimer?.cancel();
    _smartTimer = null;

    if (appThemeMode != AppThemeMode.smart) return;

    final now = DateTime.now();
    final next = _nextSmartBoundary(now);
    final diff = next.difference(now);

    _smartTimer = Timer(diff, () {
      notifyListeners();
      _syncSmartTimer();
    });
  }

  DateTime _nextSmartBoundary(DateTime now) {
    final today9 = DateTime(now.year, now.month, now.day, 9);
    final today19 = DateTime(now.year, now.month, now.day, 19);

    if (now.isBefore(today9)) return today9;
    if (now.isBefore(today19)) return today19;

    return DateTime(now.year, now.month, now.day + 1, 9);
  }

  String _modeToString(AppThemeMode m) => switch (m) {
    AppThemeMode.light => "light",
    AppThemeMode.dark => "dark",
    AppThemeMode.smart => "smart",
    _ => "system",
  };

  bool _isDayNow() {
    final now = DateTime.now();
    final h = now.hour;
    return h >= 9 && h < 19;
  }

  @override
  void dispose() {
    _smartTimer?.cancel();
    super.dispose();
  }
}


