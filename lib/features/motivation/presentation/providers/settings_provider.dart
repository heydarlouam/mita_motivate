


import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/material.dart";

import "../../data/datasources/settings_local_datasource.dart";

import "dart:async";
import "package:flutter/foundation.dart";
import "package:flutter/material.dart";

enum AppThemeMode { system, light, dark, smart }

class SettingsProvider extends ChangeNotifier {
  final SettingsLocalDataSource local;

  SettingsProvider({required this.local});

  bool isReady = false;
  AppThemeMode appThemeMode = AppThemeMode.system;
  double textScale = 1.0;
  String fontFamily = "vazir";

  Timer? _smartTimer;

  Future<void> init() async {
    final modeStr = local.loadThemeMode();
    appThemeMode = switch (modeStr) {
      "light" => AppThemeMode.light,
      "dark" => AppThemeMode.dark,
      "smart" => AppThemeMode.smart,
      _ => AppThemeMode.system,
    };

    textScale = local.loadTextScale().clamp(0.85, 1.30);
    fontFamily = local.loadFontFamily();

    isReady = true;

    _syncSmartTimer();
    notifyListeners();
  }

  Future<void> setAppThemeMode(AppThemeMode mode) async {
    appThemeMode = mode;
    await local.saveThemeMode(_modeToString(mode));
    _syncSmartTimer();
    notifyListeners();
  }

  Future<void> setTextScale(double scale) async {
    textScale = scale.clamp(0.85, 1.30);
    await local.saveTextScale(textScale);
    notifyListeners();
  }

  Future<void> setFontFamily(String family) async {
    fontFamily = family;
    await local.saveFontFamily(family);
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

  /// اگر "Default" بود null برگردون تا ThemeData فونت پیش‌فرض سیستم رو استفاده کنه
  String? get resolvedFontFamily => (fontFamily == "Default") ? null : fontFamily;

  /// لیست فونت‌هایی که می‌خوای تو UI نشون بدی
  List<String> get availableFonts => const [
    "dm",
    "vazir",
    "mh",
  ];

  /// نگاشت ساده‌ی نام‌های نمایشی به fontFamily واقعی ThemeData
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
      // فقط برای رفرش UI و اعمال themeMode جدید
      notifyListeners();
      // تایمر بعدی
      _syncSmartTimer();
    });
  }

  DateTime _nextSmartBoundary(DateTime now) {
    final today9 = DateTime(now.year, now.month, now.day, 9);
    final today19 = DateTime(now.year, now.month, now.day, 19);

    if (now.isBefore(today9)) return today9;
    if (now.isBefore(today19)) return today19;

    // بعد از 19 → فردا 9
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
    // روز: 09:00 تا 18:59
    return h >= 9 && h < 19;
  }

  @override
  void dispose() {
    _smartTimer?.cancel();
    super.dispose();
  }
}
// enum AppThemeMode { system, light, dark, smart }
// class SettingsProvider extends ChangeNotifier {
//   final SettingsLocalDataSource local;
//   SettingsProvider({required this.local});
//
//   bool isReady = false;
//
//
//
//
//   Future<void> init() async {
//     final modeStr = local.loadThemeMode();
//     appThemeMode = switch (modeStr) {
//       "light" => AppThemeMode.light,
//       "dark" => AppThemeMode.dark,
//       "smart" => AppThemeMode.smart,
//       _ => AppThemeMode.system,
//     };
//
//     textScale = local.loadTextScale().clamp(0.85, 1.30);
//     fontFamily = local.loadFontFamily();
//
//     isReady = true;
//
//     _syncSmartTimer();
//     notifyListeners();
//   }
//
//   Future<void> setAppThemeMode(AppThemeMode mode) async {
//     appThemeMode = mode;
//     await local.saveThemeMode(_modeToString(mode));
//     _syncSmartTimer();
//     notifyListeners();
//   }
//   void _syncSmartTimer() {
//     _smartTimer?.cancel();
//     _smartTimer = null;
//
//     if (appThemeMode != AppThemeMode.smart) return;
//
//     final now = DateTime.now();
//     final next = _nextSmartBoundary(now);
//     final diff = next.difference(now);
//
//     _smartTimer = Timer(diff, () {
//       // فقط برای رفرش UI و اعمال themeMode جدید
//       notifyListeners();
//       // تایمر بعدی
//       _syncSmartTimer();
//     });
//   }
//
//   DateTime _nextSmartBoundary(DateTime now) {
//     final today9 = DateTime(now.year, now.month, now.day, 9);
//     final today19 = DateTime(now.year, now.month, now.day, 19);
//
//     if (now.isBefore(today9)) return today9;
//     if (now.isBefore(today19)) return today19;
//
//     // بعد از 19 → فردا 9
//     return DateTime(now.year, now.month, now.day + 1, 9);
//   }
//   String _modeToString(AppThemeMode m) => switch (m) {
//     AppThemeMode.light => "light",
//     AppThemeMode.dark => "dark",
//     AppThemeMode.smart => "smart",
//     _ => "system",
//   };
//   AppThemeMode appThemeMode = AppThemeMode.system;
//   double textScale = 1.0;
//   String fontFamily = "vazir"; // ✅ دیفالت وزیر
//
//   Timer? _smartTimer;
//
//   ThemeMode get effectiveThemeMode {
//     return switch (appThemeMode) {
//       AppThemeMode.light => ThemeMode.light,
//       AppThemeMode.dark => ThemeMode.dark,
//       AppThemeMode.system => ThemeMode.system,
//       AppThemeMode.smart => _isDayNow() ? ThemeMode.light : ThemeMode.dark,
//     };
//   }
//
//   bool _isDayNow() {
//     final now = DateTime.now();
//     final h = now.hour;
//     // روز: 09:00 تا 18:59
//     return h >= 9 && h < 19;
//   }
//   Future<void> setTextScale(double scale) async {
//     textScale = scale.clamp(0.85, 1.30);
//     await local.saveTextScale(textScale);
//     notifyListeners();
//   }
//
//   Future<void> setFontFamily(String family) async {
//     fontFamily = family;
//     await local.saveFontFamily(family);
//     notifyListeners();
//   }
//
//
//   /// اگر "Default" بود null برگردون تا ThemeData فونت پیش‌فرض سیستم رو استفاده کنه
//   String? get resolvedFontFamily => (fontFamily == "Default") ? null : fontFamily;
//
//   /// لیست فونت‌هایی که می‌خوای تو UI نشون بدی (فعلاً بدون اضافه کردن فایل فونت)
//   List<String> get availableFonts => const [
//     "dm",
//     "vazir",
//     "mh",
//   ];
//
//   /// نگاشت ساده‌ی نام‌های نمایشی به fontFamily واقعی ThemeData
//   String? mapToThemeFontFamily(String family) {
//     // همون family هایی که تو pubspec تعریف کردی
//     // (dm / vazir / mh)
//     return switch (family) {
//       "dm" => "dm",
//       "vazir" => "vazir",
//       "mh" => "mh",
//       _ => null,
//     };
//   }
//   @override
//   void dispose() {
//     _smartTimer?.cancel();
//     super.dispose();
//   }
// }

