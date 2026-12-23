


import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:mita_motivate/core/services/service_locator.dart";
import "package:mita_motivate/core/settings/settings_local_datasource.dart";
import "package:mita_motivate/core/navigation/motion_timing.dart";
import "package:mita_motivate/core/sync/user_preferences_sync_service.dart";
import "package:mita_motivate/core/storage/app_storage.dart";
import "package:supabase_flutter/supabase_flutter.dart";


enum AppThemeMode { system, light, dark, smart, neumorphicLight, neumorphicDark }

class SettingsProvider extends ChangeNotifier with WidgetsBindingObserver {
  // با GetIt مقداردهی می‌شه
  late final SettingsLocalDataSource _local;
  late final AppStorage _storage;
  final UserPreferencesSyncService _sync = UserPreferencesSyncService();
  final SupabaseClient _client = Supabase.instance.client;

  bool isReady = false;
  AppThemeMode appThemeMode = AppThemeMode.system;
  double textScale = 1.0;
  String fontFamily = "vazir";
  double motionSlowdown = 1.0;
  String paletteId = "classic";
  int customPaletteColor = 0xFF3F51B5;
  String customPaletteTarget = "accent";
  Map<String, int> sectionColors = {};

  Timer? _smartTimer;

  SettingsProvider() {
    _local = locator.get<SettingsLocalDataSource>();
    _storage = locator<AppStorage>();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  Future<void> _scopeQueue = Future<void>.value();

  Future<void> _init() async {
    _readCurrentScope();
    isReady = true;
    _syncSmartTimer();
    notifyListeners();
  }

  void _readCurrentScope() {
    final modeStr = _local.loadThemeMode();
    appThemeMode = switch (modeStr) {
      "light" => AppThemeMode.light,
      "dark" => AppThemeMode.dark,
      "smart" => AppThemeMode.smart,
      "neumorphic_light" => AppThemeMode.neumorphicLight,
      "neumorphic_dark" => AppThemeMode.neumorphicDark,
      _ => AppThemeMode.system,
    };
    textScale = _local.loadTextScale().clamp(0.85, 1.30);
    fontFamily = _local.loadFontFamily();
    motionSlowdown = _local.loadMotionSlowdown();
    MotionTiming.scale = motionSlowdown;
    paletteId = _local.loadPaletteId();
    customPaletteColor = _local.loadCustomPaletteColor();
    customPaletteTarget = _local.loadCustomPaletteTarget();
    sectionColors = _local.loadSectionColors();
  }

  /// Called whenever authentication changes; each account has its own theme
  /// and personalization profile, while signed-out visitors use guest defaults.
  Future<void> setUserScope(String? userId) {
    _scopeQueue = _scopeQueue.then((_) async {
      await _local.setScope(userId);
      if (userId != null) {
        await _syncSettingsForUser(userId);
      }
      _readCurrentScope();
      isReady = true;
      _syncSmartTimer();
      notifyListeners();
    });
    return _scopeQueue;
  }

  Future<void> _syncSettingsForUser(String userId) async {
    try {
      final pending = _storage.getBool(
        '${StorageKeys.settingsSyncPending}::user_$userId',
      ) ?? false;
      final remote = await _sync.load(userId);
      final remoteSettings = remote?['settings'];
      if (pending || remoteSettings is! Map || remoteSettings.isEmpty) {
        await _sync.saveSettings(userId, _local.exportSnapshot());
        await _storage.remove(
          '${StorageKeys.settingsSyncPending}::user_$userId',
        );
      } else {
        await _local.importSnapshot(Map<String, dynamic>.from(remoteSettings));
      }
      await _local.clearGuestScope();
    } catch (_) {
      // Keep local preferences and the pending marker; retry on next login
      // or preference change instead of blocking the app.
    }
  }

  Future<void> _syncCurrentSettings() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    final pendingKey = '${StorageKeys.settingsSyncPending}::user_$userId';
    await _storage.setBool(pendingKey, true);
    try {
      await _sync.saveSettings(userId, _local.exportSnapshot());
      await _storage.remove(pendingKey);
    } catch (_) {
      // The local value remains available and marked for the next retry.
    }
  }

  Future<void> _saveAndSyncSettings(Future<void> Function() saveLocal) async {
    await saveLocal();
    await _syncCurrentSettings();
  }

  Future<void> setAppThemeMode(AppThemeMode mode) async {
    appThemeMode = mode;
    _syncSmartTimer();
    notifyListeners();
    await _saveAndSyncSettings(() => _local.saveThemeMode(_modeToString(mode)));
  }

  Future<void> setTextScale(double scale) async {
    textScale = scale.clamp(0.85, 1.30);
    notifyListeners();
    await _saveAndSyncSettings(() => _local.saveTextScale(textScale));
  }

  Future<void> setFontFamily(String family) async {
    fontFamily = family;
    notifyListeners();
    await _saveAndSyncSettings(() => _local.saveFontFamily(family));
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
    await _saveAndSyncSettings(() => _local.saveMotionSlowdown(motionSlowdown));
  }

  bool get isNeumorphicTheme => appThemeMode == AppThemeMode.neumorphicLight || appThemeMode == AppThemeMode.neumorphicDark;
  bool get isNeumorphicDark => appThemeMode == AppThemeMode.neumorphicDark;

  Color get paletteSeedColor => switch (paletteId) {
    "ocean" => const Color(0xFF008C95),
    "forest" => const Color(0xFF477A55),
    "sunset" => const Color(0xFFCE6B55),
    "custom" => Color(customPaletteColor),
    _ => const Color(0xFF3F51B5),
  };

  Future<void> selectPalette(String id) async {
    paletteId = id;
    sectionColors = {};
    notifyListeners();
    await _local.savePaletteId(id);
    await _local.saveSectionColors(sectionColors);
    await _syncCurrentSettings();
  }

  Color sectionColor(String section) {
    final override = sectionColors[section];
    if (override != null) return Color(override);
    final palettes = {
      "classic": {"background": 0xFFF2F3FA, "appBar": 0xFF303F9F, "navigation": 0xFF303F9F, "cards": 0xFFFFFFFF, "buttons": 0xFF3F51B5, "icons": 0xFF3949AB, "text": 0xFF20243A},
      "ocean": {"background": 0xFFEAF5F5, "appBar": 0xFF006D75, "navigation": 0xFF006D75, "cards": 0xFFF7FFFF, "buttons": 0xFF008C95, "icons": 0xFF007780, "text": 0xFF183B3D},
      "forest": {"background": 0xFFEEF4EE, "appBar": 0xFF315B3D, "navigation": 0xFF315B3D, "cards": 0xFFF9FCF8, "buttons": 0xFF477A55, "icons": 0xFF3D704B, "text": 0xFF263B2B},
      "sunset": {"background": 0xFFFFF1EB, "appBar": 0xFF9D4939, "navigation": 0xFF9D4939, "cards": 0xFFFFFAF7, "buttons": 0xFFCE6B55, "icons": 0xFFB65A46, "text": 0xFF4A302B},
    };
    return Color(palettes[paletteId]?[section] ?? palettes["classic"]![section]!);
  }

  Future<void> setSectionColor(String section, Color color) async {
    sectionColors = {...sectionColors, section: color.toARGB32()};
    notifyListeners();
    await _saveAndSyncSettings(() => _local.saveSectionColors(sectionColors));
  }

  Future<void> resetSectionColor(String section) async {
    sectionColors = {...sectionColors}..remove(section);
    notifyListeners();
    await _saveAndSyncSettings(() => _local.saveSectionColors(sectionColors));
  }

  Future<void> setCustomPaletteColor(Color color) async {
    customPaletteColor = color.toARGB32();
    paletteId = "custom";
    notifyListeners();
    await _local.saveCustomPaletteColor(customPaletteColor);
    await _local.savePaletteId(paletteId);
    await _syncCurrentSettings();
  }

  Future<void> setCustomPaletteTarget(String target) async {
    customPaletteTarget = target;
    notifyListeners();
    await _saveAndSyncSettings(() => _local.saveCustomPaletteTarget(target));
  }

  ThemeMode get effectiveThemeMode {
    return switch (appThemeMode) {
      AppThemeMode.light => ThemeMode.light,
      AppThemeMode.dark => ThemeMode.dark,
      AppThemeMode.system => ThemeMode.system,
      AppThemeMode.smart => _isDayNow() ? ThemeMode.light : ThemeMode.dark,
      AppThemeMode.neumorphicLight => ThemeMode.light,
      AppThemeMode.neumorphicDark => ThemeMode.dark,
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
    AppThemeMode.neumorphicLight => "neumorphic_light",
    AppThemeMode.neumorphicDark => "neumorphic_dark",
    _ => "system",
  };

  bool _isDayNow() {
    final now = DateTime.now();
    final h = now.hour;
    return h >= 9 && h < 19;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    unawaited(() async {
      await _syncSettingsForUser(userId);
      if (_client.auth.currentUser?.id != userId) return;
      _readCurrentScope();
      _syncSmartTimer();
      notifyListeners();
    }());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _smartTimer?.cancel();
    super.dispose();
  }
}


