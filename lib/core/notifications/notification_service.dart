
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:mita_motivate/core/notifications/notification_models.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final GlobalKey<NavigatorState> navigatorKey;

  NotificationService({required this.navigatorKey}) {
    _init();
  }

  static const String channelId = "mita_reminders_v2";
  static const String channelName = "یادآوری‌ها";
  static const String channelDesc = "یادآوری‌های برنامه‌ریزی‌شده توسط کاربر";

  bool _initialized = false;
  String? _pendingItemId;
  Future<void> Function()? _nowPlayingActionHandler;
  bool _pendingNowPlayingAction = false;

  void setNowPlayingActionHandler(Future<void> Function()? handler) {
    _nowPlayingActionHandler = handler;
    if (handler != null && _pendingNowPlayingAction) {
      _pendingNowPlayingAction = false;
      unawaited(handler());
    }
  }

  Future<void> _handleNotificationResponse(NotificationResponse response) async {
    if (response.actionId == 'toggle_playback') {
      final handler = _nowPlayingActionHandler;
      if (handler == null) {
        _pendingNowPlayingAction = true;
      } else {
        await handler();
      }
      return;
    }
    await _handleTap(response.payload);
  }

  static const int _nowPlayingNotificationId = 0x4D495441;
  static const String _nowPlayingChannelId = 'mita_now_playing';


  Future<void> showNowPlaying({
    required String itemId,
    required String title,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
  }) async {
    await ensureInitialized();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(const AndroidNotificationChannel(
      _nowPlayingChannelId, 'پخش صوتی',
      description: 'نمایش محتوای صوتی در حال پخش',
      importance: Importance.low,
    ));
    await _plugin.show(
      id: _nowPlayingNotificationId,
      title: title,
      body: '${_formatDuration(position)} / ${_formatDuration(duration)}',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _nowPlayingChannelId, 'پخش صوتی',
          channelDescription: 'نمایش محتوای صوتی در حال پخش',
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          autoCancel: false,
          onlyAlertOnce: true,
          category: AndroidNotificationCategory.transport,
          visibility: NotificationVisibility.public,
          showProgress: duration > Duration.zero,
          maxProgress: duration.inSeconds > 0 ? duration.inSeconds : 1,
          progress: position.inSeconds.clamp(0, duration.inSeconds > 0 ? duration.inSeconds : 1),
          actions: <AndroidNotificationAction>[
            AndroidNotificationAction(
              'toggle_playback',
              isPlaying ? 'Pause' : 'Play',
              showsUserInterface: true,
              cancelNotification: false,
            ),
          ],
        ),
      ),
      payload: jsonEncode({'itemId': itemId, 'type': 'now_playing'}),
    );
  }

  String _formatDuration(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return value.inHours > 0
        ? '${value.inHours}:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  Future<void> hideNowPlaying() async {
    await _plugin.cancel(id: _nowPlayingNotificationId);
  }

  Future<void> openPendingNotification() async {
    final itemId = _pendingItemId;
    if (itemId == null || itemId.isEmpty) return;
    _pendingItemId = null;
    await _openItem(itemId);
  }

  Future<void> _init() async {
    if (_initialized) return;

    tz.initializeTimeZones();

    final tzInfo = await FlutterTimezone.getLocalTimezone();
    final tzName = tzInfo.identifier;
    tz.setLocalLocation(tz.getLocation(tzName));

    const androidInit = AndroidInitializationSettings("@mipmap/ic_launcher");
    const initSettings = InitializationSettings(android: androidInit);

    // await _plugin.initialize(
    //   settings: initSettings,
    //   onDidReceiveNotificationResponse: (resp) async {
    //     await _handleTap(resp.payload);
    //   },
    // );
    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: _handleNotificationResponse,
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
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    final launchPayload = launchDetails?.notificationResponse?.payload;
    if (launchDetails?.didNotificationLaunchApp == true && launchPayload != null && launchPayload.isNotEmpty) {
      await _handleNotificationResponse(launchDetails!.notificationResponse!);
    }
  }

  Future<void> ensureInitialized() async {
    if (!_initialized) {
      await _init();
    }
  }

  Future<bool> isPermissionGranted() async {
    await ensureInitialized();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return true;
    final enabled = await android.areNotificationsEnabled();
    return enabled ?? true;
  }

  Future<bool> requestPermission() async {
    await ensureInitialized();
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
    await ensureInitialized();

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

    if (c.repeat == NotifyRepeat.daily) {
      final next = _nextDaily(c.hour, c.minute);
      try {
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

    for (final wd in c.weekdays) {
      final next = _nextWeekly(wd, c.hour, c.minute);
      final wId = _notifId("$itemId@$wd", c.id);

      try {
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
    print('🔨 _handleTap called with payload: $payload'); // ✅ این خط رو اضافه کن

    if (payload == null || payload.isEmpty) {
      print('❌ Payload is null or empty');
      return;
    }

    final map = jsonDecode(payload);
    if (map is! Map) return;
    final itemId = (map["itemId"] ?? "") as String;
    if (itemId.isEmpty) return;
    if (navigatorKey.currentState == null || navigatorKey.currentContext == null) {
      _pendingItemId = itemId;
      return;
    }
    await _openItem(itemId);
  }


  Future<void> _openItem(String itemId) async {
    final nav = navigatorKey.currentState;
    if (nav == null) {
      _pendingItemId = itemId;
      return;
    }
    nav.popUntil((route) => route.isFirst);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = navigatorKey.currentContext;
      if (context != null) {
        ItemDetailSheet.show(context, itemId: itemId);
      } else {
        _pendingItemId = itemId;
      }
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

