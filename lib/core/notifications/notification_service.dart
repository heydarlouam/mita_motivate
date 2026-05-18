// import "package:flutter_local_notifications/flutter_local_notifications.dart";
// import "dart:convert";
// import "package:flutter/material.dart";
// import "package:flutter_timezone/flutter_timezone.dart";
// import "package:timezone/data/latest_all.dart" as tz;
// import "package:timezone/timezone.dart" as tz;
// import "../../features/motivation/presentation/screens/item_detail_sheet.dart";
// import "../notifications/notification_models.dart";
// import "package:flutter/services.dart";
//
//
// class NotificationService {
//   final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
//   final GlobalKey<NavigatorState> navigatorKey;
//
//   NotificationService({required this.navigatorKey});
//
//   static const String channelId = "mita_reminders_v2";
//   static const String channelName = "یادآوری‌ها";
//   static const String channelDesc = "یادآوری‌های برنامه‌ریزی‌شده توسط کاربر";
//
//   bool _initialized = false;
//
//   Future<void> init() async {
//     if (_initialized) return;
//
//     tz.initializeTimeZones();
//     final tzName = await FlutterTimezone.getLocalTimezone();
//     tz.setLocalLocation(tz.getLocation(tzName));
//
//     const androidInit = AndroidInitializationSettings("@mipmap/ic_launcher");
//     const initSettings = InitializationSettings(android: androidInit);
//
//     await _plugin.initialize(
//       initSettings,
//       onDidReceiveNotificationResponse: (resp) async {
//         await _handleTap(resp.payload);
//       },
//     );
//
//     final android = _plugin.resolvePlatformSpecificImplementation<
//         AndroidFlutterLocalNotificationsPlugin>();
//
//     await android?.createNotificationChannel(
//       const AndroidNotificationChannel(
//         NotificationService.channelId,
//         NotificationService.channelName,
//         description: NotificationService.channelDesc,
//         importance: Importance.high,
//       ),
//     );
//
//     _initialized = true;
//   }
//
//   Future<bool> isPermissionGranted() async {
//     final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
//     if (android == null) return true;
//     final enabled = await android.areNotificationsEnabled();
//     return enabled ?? true;
//   }
//
//   Future<bool> requestPermission() async {
//     final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
//     if (android == null) return true;
//
//     final ok = await android.requestNotificationsPermission();
//     return ok ?? false;
//   }
//
//   Future<void> rescheduleAll({
//     required List<NotificationConfig> configs,
//     required List<ScheduledItemRule> rules,
//     required Future<({String title, String body})?> Function(String itemId) resolveItemText,
//   }) async {
//     await init();
//
//     final granted = await isPermissionGranted();
//     if (!granted) return;
//
//     await _plugin.cancelAll();
//
//     for (final rule in rules) {
//       if (!rule.enabled) continue;
//
//       final config = configs.where((c) => c.id == rule.configId).cast<NotificationConfig?>().firstOrNull;
//       if (config == null || !config.enabled) continue;
//
//       final txt = await resolveItemText(rule.itemId);
//       if (txt == null) continue;
//
//       await _scheduleItem(
//         rule.itemId,
//         config,
//         title: txt.title,
//         body: txt.body,
//       );
//     }
//   }
//
//   Future<void> _scheduleItem(
//       String itemId,
//       NotificationConfig c, {
//         required String title,
//         required String body,
//       }) async {
//     final safeTitle = title.trim().isEmpty ? "یادآوری" : title.trim();
//     final t = safeTitle.length > 48 ? "${safeTitle.substring(0, 48)}…" : safeTitle;
//
//     final safeBody0 = body.trim().isEmpty ? "برای دیدن آیتم، باز کن 👀" : body.trim();
//     final b = safeBody0.length > 140 ? "${safeBody0.substring(0, 140)}…" : safeBody0;
//
//     final id = _notifId(itemId, c.id);
//     final payload = jsonEncode({"itemId": itemId, "configId": c.id});
//
//     final details = NotificationDetails(
//       android: AndroidNotificationDetails(
//         NotificationService.channelId,
//         NotificationService.channelName,
//         channelDescription: NotificationService.channelDesc,
//         importance: Importance.high,
//         priority: Priority.high,
//       ),
//     );
//
//     // ✅ DAILY
//     if (c.repeat == NotifyRepeat.daily) {
//       final next = _nextDaily(c.hour, c.minute);
//       try {
//         await _plugin.zonedSchedule(
//           id,
//           t,
//           b,
//           next,
//           details,
//           androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
//           uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
//           matchDateTimeComponents: DateTimeComponents.time,
//           payload: payload,
//         );
//       } on PlatformException catch (e) {
//         debugPrint("zonedSchedule(daily) failed: ${e.code} ${e.message}");
//       }
//       return;
//     }
//
//     // ✅ WEEKLY
//     for (final wd in c.weekdays) {
//       final next = _nextWeekly(wd, c.hour, c.minute);
//       final wId = _notifId("$itemId@$wd", c.id);
//
//       try {
//         await _plugin.zonedSchedule(
//           wId,
//           t,
//           b,
//           next,
//           details,
//           androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
//           uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
//           matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
//           payload: payload,
//         );
//       } on PlatformException catch (e) {
//         debugPrint("zonedSchedule(weekly) failed: ${e.code} ${e.message}");
//       }
//     }
//   }
//
//   tz.TZDateTime _nextDaily(int hour, int minute) {
//     final now = tz.TZDateTime.now(tz.local);
//     var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
//     if (!scheduled.isAfter(now)) scheduled = scheduled.add(const Duration(days: 1));
//     return scheduled;
//   }
//
//   tz.TZDateTime _nextWeekly(int weekday1to7, int hour, int minute) {
//     final now = tz.TZDateTime.now(tz.local);
//     var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
//
//     while (scheduled.weekday != weekday1to7 || !scheduled.isAfter(now)) {
//       scheduled = scheduled.add(const Duration(days: 1));
//       scheduled = tz.TZDateTime(tz.local, scheduled.year, scheduled.month, scheduled.day, hour, minute);
//     }
//     return scheduled;
//   }
//
//   Future<void> _handleTap(String? payload) async {
//     if (payload == null || payload.isEmpty) return;
//
//     final nav = navigatorKey.currentState;
//     if (nav == null) return;
//
//     final map = jsonDecode(payload);
//     if (map is! Map) return;
//
//     final itemId = (map["itemId"] ?? "") as String;
//     if (itemId.isEmpty) return;
//
//     nav.popUntil((r) => r.isFirst);
//
//     WidgetsBinding.instance.addPostFrameCallback((_) {
//       final c = navigatorKey.currentContext;
//       if (c == null) return;
//       ItemDetailSheet.show(c, itemId: itemId);
//     });
//   }
//
//   int _notifId(String a, String b) => _fnv1a32("$a|$b") & 0x7fffffff;
//
//   int _fnv1a32(String input) {
//     const int fnvPrime = 16777619;
//     int hash = 2166136261;
//     for (final codeUnit in input.codeUnits) {
//       hash ^= codeUnit;
//       hash = (hash * fnvPrime) & 0xffffffff;
//     }
//     return hash;
//   }
// }
//
// extension _FirstOrNullExt<E> on Iterable<E> {
//   E? get firstOrNull => isEmpty ? null : first;
// }

import "package:flutter_local_notifications/flutter_local_notifications.dart";
import "dart:convert";
import "package:flutter/material.dart";
import "package:flutter_timezone/flutter_timezone.dart";
import "package:timezone/data/latest_all.dart" as tz;
import "package:timezone/timezone.dart" as tz;
import "../../features/motivation/presentation/screens/item_detail_sheet.dart";
import "../notifications/notification_models.dart";
import "package:flutter/services.dart";

class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final GlobalKey<NavigatorState> navigatorKey;

  NotificationService({required this.navigatorKey});

  static const String channelId = "mita_reminders_v2";
  static const String channelName = "یادآوری‌ها";
  static const String channelDesc = "یادآوری‌های برنامه‌ریزی‌شده توسط کاربر";

  bool _initialized = false;
  Future<void> init() async {
    if (_initialized) return;

    // ✅ First, initialize the timezone database (this must be done first!)
     tz.initializeTimeZones();

    // ✅ Then get the local timezone and set it
    final tzInfo = await FlutterTimezone.getLocalTimezone();
    final tzName = tzInfo.identifier;
    tz.setLocalLocation(tz.getLocation(tzName));

    const androidInit = AndroidInitializationSettings("@mipmap/ic_launcher");
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (resp) async {
        await _handleTap(resp.payload);
      },
    );

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        NotificationService.channelId,
        NotificationService.channelName,
        description: NotificationService.channelDesc,
        importance: Importance.high,
      ),
    );

    _initialized = true;
  }
  // Future<void> init() async {
  //   if (_initialized) return;
  //
  //   // ✅ نسخه جدید: initializeTimeZones حالا Future<void> برمی‌گرداند
  //  // await tz.initializeTimeZones();
  //   final tzName = await FlutterTimezone.getLocalTimezone();
  //   tz.setLocalLocation(tz.getLocation(tzName as String));
  //
  //   const androidInit = AndroidInitializationSettings("@mipmap/ic_launcher");
  //   const initSettings = InitializationSettings(android: androidInit);
  //
  //   // ✅ نسخه جدید: پارامترها Named شدند
  //   await _plugin.initialize(
  //     settings: initSettings,
  //     onDidReceiveNotificationResponse: (resp) async {
  //       await _handleTap(resp.payload);
  //     },
  //   );
  //
  //   final android = _plugin.resolvePlatformSpecificImplementation<
  //       AndroidFlutterLocalNotificationsPlugin>();
  //
  //   await android?.createNotificationChannel(
  //     const AndroidNotificationChannel(
  //       NotificationService.channelId,
  //       NotificationService.channelName,
  //       description: NotificationService.channelDesc,
  //       importance: Importance.high,
  //     ),
  //   );
  //
  //   _initialized = true;
  // }

  Future<bool> isPermissionGranted() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return true;
    final enabled = await android.areNotificationsEnabled();
    return enabled ?? true;
  }

  Future<bool> requestPermission() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return true;
    final ok = await android.requestNotificationsPermission();
    return ok ?? false;
  }

  Future<void> rescheduleAll({
    required List<NotificationConfig> configs,
    required List<ScheduledItemRule> rules,
    required Future<({String title, String body})?> Function(String itemId) resolveItemText,
  }) async {
    await init();

    final granted = await isPermissionGranted();
    if (!granted) return;

    await _plugin.cancelAll();

    for (final rule in rules) {
      if (!rule.enabled) continue;

      final config = configs.where((c) => c.id == rule.configId).cast<NotificationConfig?>().firstOrNull;
      if (config == null || !config.enabled) continue;

      final txt = await resolveItemText(rule.itemId);
      if (txt == null) continue;

      await _scheduleItem(
        rule.itemId,
        config,
        title: txt.title,
        body: txt.body,
      );
    }
  }

  Future<void> _scheduleItem(
      String itemId,
      NotificationConfig c, {
        required String title,
        required String body,
      }) async {
    final safeTitle = title.trim().isEmpty ? "یادآوری" : title.trim();
    final t = safeTitle.length > 48 ? "${safeTitle.substring(0, 48)}…" : safeTitle;

    final safeBody0 = body.trim().isEmpty ? "برای دیدن آیتم، باز کن 👀" : body.trim();
    final b = safeBody0.length > 140 ? "${safeBody0.substring(0, 140)}…" : safeBody0;

    final id = _notifId(itemId, c.id);
    final payload = jsonEncode({"itemId": itemId, "configId": c.id});

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        NotificationService.channelId,
        NotificationService.channelName,
        channelDescription: NotificationService.channelDesc,
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    // ✅ DAILY
    if (c.repeat == NotifyRepeat.daily) {
      final next = _nextDaily(c.hour, c.minute);
      try {
        // ✅ نسخه جدید: همه پارامترها Named شدند
        // ✅ UILocalNotificationDateInterpretation حذف شده
        await _plugin.zonedSchedule(
          id: id,
          title: t,
          body: b,
          scheduledDate: next,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
          payload: payload,
        );
      } on PlatformException catch (e) {
        debugPrint("zonedSchedule(daily) failed: ${e.code} ${e.message}");
      }
      return;
    }

    // ✅ WEEKLY
    for (final wd in c.weekdays) {
      final next = _nextWeekly(wd, c.hour, c.minute);
      final wId = _notifId("$itemId@$wd", c.id);

      try {
        // ✅ نسخه جدید: همه پارامترها Named شدند
        // ✅ UILocalNotificationDateInterpretation حذف شده
        await _plugin.zonedSchedule(
          id: wId,
          title: t,
          body: b,
          scheduledDate: next,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          payload: payload,
        );
      } on PlatformException catch (e) {
        debugPrint("zonedSchedule(weekly) failed: ${e.code} ${e.message}");
      }
    }
  }

  tz.TZDateTime _nextDaily(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!scheduled.isAfter(now)) scheduled = scheduled.add(const Duration(days: 1));
    return scheduled;
  }

  tz.TZDateTime _nextWeekly(int weekday1to7, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);

    while (scheduled.weekday != weekday1to7 || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
      scheduled = tz.TZDateTime(tz.local, scheduled.year, scheduled.month, scheduled.day, hour, minute);
    }
    return scheduled;
  }

  Future<void> _handleTap(String? payload) async {
    if (payload == null || payload.isEmpty) return;

    final nav = navigatorKey.currentState;
    if (nav == null) return;

    final map = jsonDecode(payload);
    if (map is! Map) return;

    final itemId = (map["itemId"] ?? "") as String;
    if (itemId.isEmpty) return;

    nav.popUntil((r) => r.isFirst);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = navigatorKey.currentContext;
      if (c == null) return;
      ItemDetailSheet.show(c, itemId: itemId);
    });
  }

  int _notifId(String a, String b) => _fnv1a32("$a|$b") & 0x7fffffff;

  int _fnv1a32(String input) {
    const int fnvPrime = 16777619;
    int hash = 2166136261;
    for (final codeUnit in input.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * fnvPrime) & 0xffffffff;
    }
    return hash;
  }
}

extension _FirstOrNullExt<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}