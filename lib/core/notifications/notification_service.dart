
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mita_motivate/core/monitoring/mita_error_reporter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mita_motivate/core/notifications/notification_models.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

@pragma('vm:entry-point')
void notificationBackgroundActionHandler(NotificationResponse response) async {
  debugPrint(
    '[MITA_REMINDER][BACKGROUND] callback received; '
    'actionId=${response.actionId}, notificationId=${response.id}, '
    'payload=${response.payload}',
  );

  // Only record background-only actions here. The "open_item" action
  // launches the app (showsUserInterface=true); its single event is recorded
  // by the foreground/launch-details handler. Recording it in both callbacks
  // caused one button press to be counted twice.
  final eventType = switch (response.actionId) {
    'dismiss_notification' => 'notification_dismissed',
    'mark_as_read' => 'notification_marked_read',
    _ => null,
  };

  // Await the local write before this background callback completes.
  // Do not fire-and-forget: Android may stop the background isolate.
  if (eventType != null) {
    try {
      await EngagementRepository.recordBackgroundNotificationAction(
        payload: response.payload,
        eventType: eventType,
        notificationId: response.id,
      );
    } catch (error, stackTrace) {
      MitaErrorReporter.report('notification_background_action_record', stackTrace);
      debugPrint('[MITA_REMINDER][BACKGROUND] action record failed');
    }
    debugPrint(
      '[MITA_REMINDER][BACKGROUND] event handler completed; '
      'actionId=${response.actionId}, eventType=$eventType',
    );
  } else {
    debugPrint(
      '[MITA_REMINDER][BACKGROUND] no event mapped for '
      'actionId=${response.actionId}',
    );
  }

  if (response.actionId == 'dismiss_notification' ||
      response.actionId == 'mark_as_read') {
    final id = response.id;
    if (id == null) {
      debugPrint(
        '[MITA_REMINDER][BACKGROUND] cancel skipped: notificationId is null',
      );
      return;
    }

    try {
      await FlutterLocalNotificationsPlugin().cancel(id: id);
      debugPrint(
        '[MITA_REMINDER][BACKGROUND] cancel completed; '
        'actionId=${response.actionId}, notificationId=$id',
      );
    } catch (error, stackTrace) {
      debugPrint(
        '[MITA_REMINDER][BACKGROUND] cancel FAILED; '
        'actionId=${response.actionId}, notificationId=$id, '
        'error=$error, stackTrace=$stackTrace',
      );
    }
  }
}

class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final GlobalKey<NavigatorState> navigatorKey;
  final EngagementRepository engagementRepository;

  NotificationService({
    required this.navigatorKey,
    required this.engagementRepository,
  });

  static const String channelId = "mita_reminders_v2";
  static const String channelName = "یادآوری‌ها";
  static const String channelDesc = "یادآوری‌های برنامه‌ریزی‌شده توسط کاربر";

  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  bool _initialized = false;
  Future<void>? _initialization;
  String? _pendingItemId;
  String _pendingItemSource = 'notification';
  String? _lastOpenResponseKey;
  DateTime? _lastOpenResponseAt;
  Future<void> Function()? _nowPlayingActionHandler;
  bool _pendingNowPlayingAction = false;

  void setNowPlayingActionHandler(Future<void> Function()? handler) {
    _nowPlayingActionHandler = handler;
    if (handler != null && _pendingNowPlayingAction) {
      _pendingNowPlayingAction = false;
      unawaited(handler());
    }
  }

  Future<void> _handleNotificationResponseSafely(
    NotificationResponse response,
  ) async {
    try {
      await _handleNotificationResponse(response);
    } catch (error, stackTrace) {
      MitaErrorReporter.report('notification_response_handler', stackTrace);
      debugPrint('[MITA_REMINDER][RESPONSE] notification action handler failed');
    }
  }

  Future<void> _handleNotificationResponse(NotificationResponse response) async {
    debugPrint(
      '[MITA_REMINDER][FOREGROUND] callback received; '
      'actionId=${response.actionId}, notificationId=${response.id}, '
      'payload=${response.payload}',
    );

    // State 1: "بستن" — dismiss only, never open the item.
    if (response.actionId == 'dismiss_notification') {
      await _recordNotificationEvent(response, 'notification_dismissed');
      final id = response.id;
      debugPrint(
        '[MITA_REMINDER][DISMISS] pressed; notificationId=$id',
      );
      if (id != null) {
        try {
          await _plugin.cancel(id: id);
          debugPrint(
            '[MITA_REMINDER][DISMISS] plugin.cancel completed; notificationId=$id',
          );
        } catch (error, stackTrace) {
          debugPrint(
            '[MITA_REMINDER][DISMISS] plugin.cancel FAILED; '
            'notificationId=$id, error=$error, stackTrace=$stackTrace',
          );
        }
      } else {
        debugPrint('[MITA_REMINDER][DISMISS] cancel skipped: id is null');
      }
      return;
    }

    // State 2: "خواندم" — dismiss only, never open the item.
    if (response.actionId == 'mark_as_read') {
      await _recordNotificationEvent(response, 'notification_marked_read');
      final id = response.id;
      debugPrint(
        '[MITA_REMINDER][READ] pressed; notificationId=$id',
      );
      if (id != null) {
        try {
          await _plugin.cancel(id: id);
          debugPrint(
            '[MITA_REMINDER][READ] plugin.cancel completed; notificationId=$id',
          );
        } catch (error, stackTrace) {
          debugPrint(
            '[MITA_REMINDER][READ] plugin.cancel FAILED; '
            'notificationId=$id, error=$error, stackTrace=$stackTrace',
          );
        }
      } else {
        debugPrint('[MITA_REMINDER][READ] cancel skipped: id is null');
      }
      return;
    }

    // State 3: "باز کردن آیتم" — open the linked item.
    if (response.actionId == 'open_item') {
      if (!await _claimNotificationOpenResponse(response)) return;
      // ItemDetailSheet records exactly one open event after the item loads.
      // The notification source is forwarded into that event so the footprint
      // can distinguish notification opens from in-app opens without double counting.
      debugPrint(
        '[MITA_REMINDER][OPEN] pressed; payload=${response.payload}',
      );
      await _handleTap(response.payload);
      debugPrint('[MITA_REMINDER][OPEN] item navigation handler completed');
      return;
    }

    if (response.actionId == 'toggle_playback') {
      final handler = _nowPlayingActionHandler;
      if (handler == null) {
        _pendingNowPlayingAction = true;
      } else {
        await handler();
      }
      return;
    }
    // A tap on the notification body is also an explicit open action.
    // Android auto-cancels the displayed notification (autoCancel=true),
    // while the repeating scheduled reminder remains registered for its next
    // occurrence. ItemDetailSheet records the single notification-open event.
    if (response.actionId == null) {
      if (!await _claimNotificationOpenResponse(response)) return;
      debugPrint(
        '[MITA_REMINDER][OPEN] notification body tapped; '
        'notificationId=${response.id}, payload=${response.payload}',
      );
      await _handleTap(response.payload);
      return;
    }

    debugPrint(
      '[MITA_REMINDER][FOREGROUND] ignored unsupported action; '
      'actionId=${response.actionId}',
    );
    return;
  }

  /// Claims a notification-open response across both the notification callback
  /// and cold-start launch-details path. The short persisted window survives a
  /// process death, while allowing the same repeating reminder to be opened
  /// again on a later occurrence.
  Future<bool> _claimNotificationOpenResponse(
    NotificationResponse response,
  ) async {
    final responseKey =
        '${response.id ?? 'no-id'}|${response.payload ?? ''}';
    final now = DateTime.now();
    final previousAt = _lastOpenResponseAt;
    if (_lastOpenResponseKey == responseKey &&
        previousAt != null &&
        now.difference(previousAt) < const Duration(minutes: 2)) {
      debugPrint(
        '[MITA_REMINDER][OPEN] duplicate response ignored in memory; '
        'notificationId=${response.id}',
      );
      return false;
    }

    try {
      final preferences = await SharedPreferences.getInstance();
      const keyPreference = 'notification_open_response_key';
      const timePreference = 'notification_open_response_time_ms';
      final savedKey = preferences.getString(keyPreference);
      final savedTime = preferences.getInt(timePreference);
      final nowMs = now.millisecondsSinceEpoch;
      if (savedKey == responseKey &&
          savedTime != null &&
          nowMs >= savedTime &&
          nowMs - savedTime < const Duration(minutes: 2).inMilliseconds) {
        debugPrint(
          '[MITA_REMINDER][OPEN] duplicate response ignored after restart; '
          'notificationId=${response.id}',
        );
        _lastOpenResponseKey = responseKey;
        _lastOpenResponseAt = now;
        return false;
      }

      // Persist before navigation so a process restart cannot replay this
      // launch response and reopen the same item.
      await preferences.setString(keyPreference, responseKey);
      await preferences.setInt(timePreference, nowMs);
    } catch (error) {
      debugPrint(
        '[MITA_REMINDER][OPEN] persistent deduplication unavailable: $error',
      );
    }

    _lastOpenResponseKey = responseKey;
    _lastOpenResponseAt = now;
    return true;
  }

  Future<void> _recordNotificationEvent(
    NotificationResponse response,
    String eventType,
  ) async {
    try {
      final payload = response.payload;
      if (payload == null || payload.isEmpty) return;
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return;
      final itemId = decoded['itemId']?.toString() ?? '';
      if (itemId.isEmpty) return;
      final ownerScope = decoded['ownerScope']?.toString();
      await engagementRepository.recordForScope(
        ownerScope: ownerScope == null || ownerScope.isEmpty
            ? await engagementRepository.currentOwnerScope()
            : ownerScope,
        itemId: itemId,
        eventType: eventType,
        source: 'notification',
        notificationId: response.id?.toString(),
        metadata: {
          if (decoded['itemTitle'] != null) 'item_title': decoded['itemTitle'].toString(),
          if (eventType == 'notification_dismissed') 'action': 'dismiss_button',
        },
      );
    } catch (error, stackTrace) {
      MitaErrorReporter.report('notification_engagement_event_record', stackTrace);
      debugPrint('[MITA_ENGAGEMENT][NOTIFICATION] event record failed');
    }
  }

  static const MethodChannel _mediaChannel = MethodChannel('mita_motivate/media_session');
  Future<void> Function(Duration)? _nowPlayingSeekHandler;
  Duration? _pendingSeekPosition;

  void setNowPlayingSeekHandler(Future<void> Function(Duration)? handler) {
    _nowPlayingSeekHandler = handler;
    final pending = _pendingSeekPosition;
    if (handler != null && pending != null) {
      _pendingSeekPosition = null;
      unawaited(handler(pending));
    }
  }


  Future<void> showNowPlaying({
    required String itemId,
    required String title,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
  }) async {
    await ensureInitialized();
    try {
      await _mediaChannel.invokeMethod<void>('update', {
        'itemId': itemId,
        'title': title,
        'isPlaying': isPlaying,
        'positionMs': position.inMilliseconds,
        'durationMs': duration.inMilliseconds,
      });
    } on PlatformException catch (error) {
      debugPrint('Native media session update failed: ${error.code}');
    } on MissingPluginException {
      debugPrint('Native media session channel is unavailable on this platform.');
    }
  }

  Future<void> hideNowPlaying() async {
    try {
      await _mediaChannel.invokeMethod<void>('release');
    } on PlatformException catch (error) {
      debugPrint('Native media session release failed: ${error.code}');
    } on MissingPluginException {
      // The native Android channel is unavailable on non-Android platforms.
    }
  }

  Future<void> openPendingNotification() async {
    final itemId = _pendingItemId;
    if (itemId == null || itemId.isEmpty) return;
    _pendingItemId = null;
    await _openItem(itemId, source: _pendingItemSource);
  }

  Future<void> _init() async {
    if (_initialized) return;

    _mediaChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'togglePlayback':
          final handler = _nowPlayingActionHandler;
          if (handler == null) {
            _pendingNowPlayingAction = true;
          } else {
            await handler();
          }
          return;
        case 'seekTo':
          final milliseconds = (call.arguments as num?)?.toInt() ?? 0;
          final handler = _nowPlayingSeekHandler;
          final position = Duration(milliseconds: milliseconds);
          if (handler == null) {
            _pendingSeekPosition = position;
          } else {
            await handler(position);
          }
          return;
        case 'openItem':
          final itemId = call.arguments as String?;
          if (itemId != null && itemId.isNotEmpty) {
            await _openItem(itemId);
          }
          return;
      }
    });

    tz.initializeTimeZones();
    await _refreshLocalTimezone();

    const androidInit = AndroidInitializationSettings('ic_notification');
    final iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      notificationCategories: <DarwinNotificationCategory>[
        DarwinNotificationCategory(
          'mita_reminders',
          actions: <DarwinNotificationAction>[
            DarwinNotificationAction.plain(
              'dismiss_notification',
              'بستن',
              options: <DarwinNotificationActionOption>{
                DarwinNotificationActionOption.destructive,
              },
            ),
            DarwinNotificationAction.plain(
              'open_item',
              'باز کردن آیتم',
              options: <DarwinNotificationActionOption>{
                DarwinNotificationActionOption.foreground,
              },
            ),
            DarwinNotificationAction.plain(
              'mark_as_read',
              'خواندم',
            ),
          ],
        ),
      ],
    );
    final initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    // await _plugin.initialize(
    //   settings: initSettings,
    //   onDidReceiveNotificationResponse: (resp) async {
    //     await _handleTap(resp.payload);
    //   },
    // );
    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: _handleNotificationResponseSafely,
      onDidReceiveBackgroundNotificationResponse:
          notificationBackgroundActionHandler,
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
    try {
      await _mediaChannel.invokeMethod<void>('markHandlerReady');
      final pendingItemId = await _mediaChannel.invokeMethod<String>('getPendingItem');
      if (pendingItemId != null && pendingItemId.isNotEmpty) {
        await _openItem(pendingItemId);
      }
    } on PlatformException {
      // Native media channel may not be available on non-Android platforms.
    } on MissingPluginException {
      // Native media channel may not be available on non-Android platforms.
    }
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    final launchResponse = launchDetails?.notificationResponse;
    // Only the explicit open action may navigate into an item. A body tap
    // (actionId == null) must never open the content.
    if (launchDetails?.didNotificationLaunchApp == true &&
        launchResponse?.actionId == 'open_item') {
      await _handleNotificationResponseSafely(launchResponse!);
    }
  }

  Future<void> ensureInitialized() {
    // Share one initialization future so concurrent permission/status calls
    // cannot initialize the plugin and method channels more than once.
    //
    // Notifications are an optional app capability: a platform/plugin setup
    // problem must never prevent Flutter from rendering the main application.
    // Keep the failure visible in release logs and allow a later call to retry.
    return _initialization ??= _init().catchError(
      (Object error, StackTrace stackTrace) {
        MitaErrorReporter.report('notification_service_initialize', stackTrace);
        _initialization = null;
        debugPrint(
          '[MITA_REMINDER][INIT] initialization failed; '
          'application startup will continue and a later call may retry. '
          'error=$error',
        );
        debugPrintStack(
          label: '[MITA_REMINDER][INIT] stack trace',
          stackTrace: stackTrace,
        );
      },
    );
  }

  Future<bool> isPermissionGranted() async {
    await ensureInitialized();
    if (_isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final enabled = await android?.areNotificationsEnabled();
      if (enabled != true) return false;

      // App-level permission can be enabled while the dedicated reminder
      // channel is individually blocked by the user on Android 8+.
      try {
        final channels = await android?.getNotificationChannels();
        final reminderChannel = channels
            ?.where((channel) => channel.id == channelId)
            .firstOrNull;
        if (reminderChannel?.importance == Importance.none) return false;
      } on PlatformException {
        // Fall back to the app-level status if channel inspection is unavailable.
      } on MissingPluginException {
        // Older plugin/platform implementations may not expose channel data.
      }
      return true;
    }
    if (_isIOS) {
      final status = await ph.Permission.notification.status;
      return status.isGranted || status.isProvisional;
    }
    return true;
  }

  /// Exact alarms are supported from Android 12 (API 31).
  /// On older Android versions exact scheduling does not require special access.
  Future<bool> canScheduleExactAlarms() async {
    if (!_isAndroid) return true;
    try {
      return await _batteryChannel.invokeMethod<bool>('canScheduleExactAlarms') ?? false;
    } on PlatformException catch (error, stackTrace) {
      MitaErrorReporter.report('exact_alarm_permission_status', stackTrace);
      debugPrint('[MITA_REMINDER][EXACT_PERMISSION] status check failed: ${error.code}');
      return false;
    } on MissingPluginException {
      debugPrint('[MITA_REMINDER][EXACT_PERMISSION] native status channel unavailable');
      return false;
    }
  }

  /// Opens Android's special-access screen. Re-check the permission on resume.
  Future<bool> requestExactAlarmPermission() async {
    if (!_isAndroid) return true;
    if (await canScheduleExactAlarms()) return true;
    try {
      return await _batteryChannel.invokeMethod<bool>('requestExactAlarmPermission') ?? false;
    } on PlatformException catch (error, stackTrace) {
      MitaErrorReporter.report('exact_alarm_permission_request', stackTrace);
      debugPrint('[MITA_REMINDER][EXACT_PERMISSION] request failed: ${error.code}');
      return false;
    } on MissingPluginException {
      debugPrint('[MITA_REMINDER][EXACT_PERMISSION] native request channel unavailable');
      return false;
    }
  }

  Future<bool> requestPermission() async {
    await ensureInitialized();
    if (_isAndroid) {
      // Request POST_NOTIFICATIONS directly from MainActivity. This avoids
      // permission_handler treating a previous denial as permanently denied
      // and skipping a new Android runtime permission request.
      try {
        return await _batteryChannel.invokeMethod<bool>(
              'requestNotificationPermission',
            ) ??
            false;
      } on PlatformException catch (error, stackTrace) {
        MitaErrorReporter.report('notification_permission_request', stackTrace);
        debugPrint('Notification permission request failed: ${error.code}');
        return false;
      } on MissingPluginException {
        // Keep a plugin fallback for test hosts or older native builds.
        final status = await ph.Permission.notification.request();
        return status.isGranted || status.isProvisional;
      }
    }
    if (_isIOS) {
      final status = await ph.Permission.notification.request();
      return status.isGranted || status.isProvisional;
    }
    return true;
  }

  /// True only when another runtime permission prompt cannot solve the issue.
  /// A normal denial stays retryable; permanently denied permissions and a
  /// blocked reminder channel must be changed from Android/iOS Settings.
  Future<bool> shouldOpenNotificationSettings() async {
    if (_isAndroid) {
      try {
        final nativeDecision = await _batteryChannel.invokeMethod<bool>(
          'shouldOpenNotificationSettings',
        );
        if (nativeDecision == true) return true;
      } on PlatformException catch (error, stackTrace) {
        MitaErrorReporter.report('notification_settings_status', stackTrace);
        // Continue with plugin-based checks if native status is unavailable.
      } on MissingPluginException {
        // Older native builds may not expose this method yet.
      }

      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final enabled = await android?.areNotificationsEnabled();
      if (enabled == true) {
        try {
          final channels = await android?.getNotificationChannels();
          final channel = channels
              ?.where((entry) => entry.id == channelId)
              .firstOrNull;
          return channel?.importance == Importance.none;
        } on PlatformException {
          return false;
        } on MissingPluginException {
          return false;
        }
      }
      return false;
    }
    if (_isIOS) {
      final status = await ph.Permission.notification.status;
      return status.isPermanentlyDenied;
    }
    return false;
  }

  /// Android-only special access. This is optional: users can keep reminders
  /// enabled without granting battery-optimization exemption.
  static const MethodChannel _batteryChannel = MethodChannel('mita_motivate/battery_optimization');

  Future<bool> isBatteryOptimizationExempt() async {
    if (!_isAndroid) return true;
    try {
      return await _batteryChannel.invokeMethod<bool>('isIgnoringBatteryOptimizations') ?? false;
    } on PlatformException catch (error, stackTrace) {
      MitaErrorReporter.report('battery_optimization_status', stackTrace);
      return false;
    } on MissingPluginException catch (error, stackTrace) {
      MitaErrorReporter.report('battery_optimization_status_channel', stackTrace);
      return false;
    }
  }

  Future<bool> requestBatteryOptimizationExemption() async {
    if (!_isAndroid) return true;
    try {
      return await _batteryChannel.invokeMethod<bool>('requestIgnoreBatteryOptimizations') ?? false;
    } on PlatformException catch (error, stackTrace) {
      MitaErrorReporter.report('battery_optimization_request', stackTrace);
      return false;
    } on MissingPluginException catch (error, stackTrace) {
      MitaErrorReporter.report('battery_optimization_request_channel', stackTrace);
      return false;
    }
  }

  Future<bool> openApplicationSettings() async {
    try {
      return await ph.openAppSettings();
    } catch (error, stackTrace) {
      MitaErrorReporter.report('open_application_settings', stackTrace);
      rethrow;
    }
  }

  /// Opens the notification channel settings for Mita reminders, falling back
  /// to the app's notification settings on Android versions/OEMs that do not
  /// expose channel-specific settings.
  Future<void> openNotificationSettings() async {
    if (!_isAndroid) {
      await openApplicationSettings();
      return;
    }
    try {
      await _batteryChannel.invokeMethod<void>('openNotificationSettings', {
        'channelId': channelId,
      });
    } on PlatformException catch (error, stackTrace) {
      MitaErrorReporter.report('open_notification_settings', stackTrace);
      await openApplicationSettings();
    } on MissingPluginException catch (error, stackTrace) {
      MitaErrorReporter.report('open_notification_settings_channel', stackTrace);
      await openApplicationSettings();
    }
  }

  Future<void> openAppBatterySettings() async {
    if (!_isAndroid) {
      await openApplicationSettings();
      return;
    }
    try {
      await _batteryChannel.invokeMethod<void>('openAppBatterySettings');
    } on PlatformException catch (error, stackTrace) {
      MitaErrorReporter.report('open_battery_settings', stackTrace);
      await openApplicationSettings();
    } on MissingPluginException catch (error, stackTrace) {
      MitaErrorReporter.report('open_battery_settings_channel', stackTrace);
      await openApplicationSettings();
    }
  }

  /// Refreshes the IANA timezone from the device before rebuilding alarms.
  /// This is also called after returning from Settings or a timezone change.
  Future<void> _refreshLocalTimezone() async {
    try {
      final tzInfo = await FlutterTimezone.getLocalTimezone();
      final location = tz.getLocation(tzInfo.identifier);
      if (tz.local.name != location.name) {
        tz.setLocalLocation(location);
        debugPrint('[MITA_REMINDER][TIMEZONE] updated local timezone=${location.name}');
      }
    } catch (error, stackTrace) {
      // Keep the last known valid timezone; a timezone lookup failure must
      // never prevent the rest of the app from starting.
      MitaErrorReporter.report('notification_timezone_refresh', stackTrace);
      debugPrint('[MITA_REMINDER][TIMEZONE] refresh failed; keeping ${tz.local.name}');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> rescheduleAll({
    required List<NotificationConfig> configs,
    required List<ScheduledItemRule> rules,
    required Future<({String title, String body})?> Function(String itemId) resolveItemText,
  }) async {
    await ensureInitialized();
    await _refreshLocalTimezone();

    final granted = await isPermissionGranted();
    debugPrint(
      '[MITA_REMINDER][SCHEDULER] start; permission=$granted, '
      'configs=${configs.length}, rules=${rules.length}, '
      'enabledRules=${rules.where((rule) => rule.enabled).length}',
    );
    if (!granted) {
      debugPrint('[MITA_REMINDER][SCHEDULER] stopped: notification permission/channel disabled.');
      return;
    }

    // Build the desired ID set from the persisted rules, not only from
    // successfully resolved content. This protects an existing OS reminder
    // when its item text is temporarily unavailable on this device.
    final configById = <String, NotificationConfig>{
      for (final config in configs) config.id: config,
    };
    final desiredIds = <int>{};
    for (final rule in rules) {
      if (!rule.enabled || rule.itemId.trim().isEmpty) continue;
      final config = configById[rule.configId];
      if (config == null || !config.enabled || config.id.trim().isEmpty) continue;
      if (config.repeat == NotifyRepeat.daily) {
        desiredIds.add(_notifId(rule.itemId, config.id));
      } else {
        for (final weekday in config.weekdays.toSet()) {
          if (weekday >= DateTime.monday && weekday <= DateTime.sunday) {
            desiredIds.add(_notifId('${rule.itemId}@$weekday', config.id));
          }
        }
      }
    }

    // Resolve and schedule each valid reminder independently. A missing item
    // or one failing repository read must not block unrelated reminders.
    final resolvedSchedules = <
        ({NotificationConfig config, String itemId, String title, String body})>[];
    for (final rule in rules) {
      if (!rule.enabled || rule.itemId.trim().isEmpty) continue;
      final config = configById[rule.configId];
      if (config == null || !config.enabled) {
        debugPrint(
          '[MITA_REMINDER][SCHEDULER] skipped rule: missing/disabled config; '
          'itemId=${rule.itemId}, configId=${rule.configId}',
        );
        continue;
      }

      final validationError = notificationConfigValidationError(config);
      if (validationError != null) {
        debugPrint(
          '[MITA_REMINDER][SCHEDULER] invalid config preserved existing alarms; '
          'configId=${config.id}, reason=$validationError',
        );
        continue;
      }

      try {
        final txt = await resolveItemText(rule.itemId);
        if (txt == null) {
          debugPrint(
            '[MITA_REMINDER][SCHEDULER] unresolved item; existing alarm preserved; '
            'itemId=${rule.itemId}',
          );
          continue;
        }
        resolvedSchedules.add((
          config: config,
          itemId: rule.itemId,
          title: txt.title,
          body: txt.body,
        ));
      } catch (error, stackTrace) {
        MitaErrorReporter.report('notification_item_text_resolution', stackTrace);
        debugPrint(
          '[MITA_REMINDER][SCHEDULER] resolution failed; '
          'this reminder is preserved and other reminders continue. '
          'itemId=${rule.itemId}, error=$error',
        );
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    // Prefer exact alarms when Android special access is granted. Otherwise
    // retain functional reminders with the best available inexact mode.
    final exactAllowed = _isAndroid && await canScheduleExactAlarms();
    final scheduleMode = exactAllowed
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    debugPrint(
      '[MITA_REMINDER][SCHEDULER] alarm mode selected; '
      'platform=${defaultTargetPlatform.name}, exactAllowed=$exactAllowed, '
      'mode=$scheduleMode',
    );

    // Try every resolved reminder. If any OS registration fails, do not
    // run stale cleanup: old alarms remain a recovery path for failed IDs.
    var schedulingFailed = false;
    for (final schedule in resolvedSchedules) {
      try {
        await _scheduleItem(
          schedule.itemId,
          schedule.config,
          title: schedule.title,
          body: schedule.body,
          androidScheduleMode: scheduleMode,
        );
      } catch (error, stackTrace) {
        schedulingFailed = true;
        MitaErrorReporter.report('notification_os_schedule_registration', stackTrace);
        debugPrint(
          '[MITA_REMINDER][SCHEDULER] registration failed; '
          'continuing with other reminders and preserving old alarms. '
          'itemId=${schedule.itemId}, configId=${schedule.config.id}, error=$error',
        );
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    if (schedulingFailed) {
      final pending = await _plugin.pendingNotificationRequests();
      debugPrint(
        '[MITA_REMINDER][SCHEDULER] cleanup skipped after partial failure; '
        'resolvedSchedules=${resolvedSchedules.length}, pendingOSNotifications=${pending.length}',
      );
      return;
    }

    final pendingBeforeCleanup = await _plugin.pendingNotificationRequests();
    var removedStale = 0;
    for (final request in pendingBeforeCleanup) {
      if (!_isMitaReminderPayload(request.payload)) continue;
      if (desiredIds.contains(request.id)) continue;
      await _plugin.cancel(id: request.id);
      removedStale++;
    }

    // Also remove stale reminders that are currently visible. Pending
    // requests alone do not include notifications already posted to the tray.
    if (_isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final active = await android?.getActiveNotifications();
      for (final notification in active ?? const <ActiveNotification>[]) {
        final id = notification.id;
        if (id == null || desiredIds.contains(id)) continue;
        if (!_isMitaReminderPayload(notification.payload)) continue;
        await _plugin.cancel(id: id);
        removedStale++;
      }
    }

    debugPrint('[MITA_REMINDER][SCHEDULER] stale Mita notifications removed=$removedStale');
    final pending = await _plugin.pendingNotificationRequests();
    debugPrint(
      '[MITA_REMINDER][SCHEDULER] finished; '
      'resolvedSchedules=${resolvedSchedules.length}, '
      'pendingOSNotifications=${pending.length}, '
      'ids=${pending.map((entry) => entry.id).join(',')}',
    );
  }

  Future<void> _zonedScheduleWithExactFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    required DateTimeComponents matchDateTimeComponents,
    required String payload,
  }) async {
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: androidScheduleMode,
        matchDateTimeComponents: matchDateTimeComponents,
        payload: payload,
      );
    } on PlatformException catch (error, stackTrace) {
      final message = (error.message ?? '').toLowerCase();
      final exactPermissionFailure = error.code.toLowerCase().contains('exact') ||
          message.contains('exact alarm') ||
          message.contains('schedule exact alarms');
      final permissionWasRevoked = _isAndroid &&
          androidScheduleMode == AndroidScheduleMode.exactAllowWhileIdle &&
          !await canScheduleExactAlarms();

      if (!_isAndroid ||
          androidScheduleMode != AndroidScheduleMode.exactAllowWhileIdle ||
          (!exactPermissionFailure && !permissionWasRevoked)) {
        Error.throwWithStackTrace(error, stackTrace);
      }

      debugPrint(
        '[MITA_REMINDER][EXACT_PERMISSION] exact scheduling rejected; '
        'retrying inexact; id=$id, code=${error.code}',
      );
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: matchDateTimeComponents,
        payload: payload,
      );
    }
  }

  Future<void> _scheduleItem(
      String itemId,
      NotificationConfig c, {
        required String title,
        required String body,
        required AndroidScheduleMode androidScheduleMode,
      }) async {
    // Keep the complete reminder text. Android's BigTextStyle below
    // allows the user to read longer bodies after expanding the notification.
    final t = title.trim().isEmpty ? "یادآوری" : title.trim();
    final b = body.trim().isEmpty ? "برای دیدن آیتم، باز کن 👀" : body.trim();

    // Force RTL paragraph direction even when a title/body starts with a
    // number, emoji, or Latin character.
    final rtlTitle = '\u200F$t\u200F';
    final rtlBody = '\u200F$b\u200F';

    final id = _notifId(itemId, c.id);
    final ownerScope = await engagementRepository.currentOwnerScope();
    final payload = jsonEncode({
      "itemId": itemId,
      "configId": c.id,
      "ownerScope": ownerScope,
      "itemTitle": t,
    });

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        NotificationService.channelId,
        NotificationService.channelName,
        channelDescription: NotificationService.channelDesc,
        icon: 'ic_notification',
        importance: Importance.high,
        priority: Priority.max,
        // BigTextStyle displays the full reminder body in Android's expanded view.
        styleInformation: BigTextStyleInformation(rtlBody),
        // Opening the notification body or using an action dismisses only
        // the currently displayed notification. The repeating alarm remains
        // scheduled for its next occurrence.
        autoCancel: true,
        ongoing: false,
        // Android lays out notification actions in declaration order.
        // Required visual order: dismiss (left), open (center), read (right).
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            'dismiss_notification',
            'بستن',
            titleColor: Color(0xFFE5484D),
            showsUserInterface: false,
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            'open_item',
            'باز کردن آیتم',
            titleColor: Color(0xFF3978F6),
            showsUserInterface: true,
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            'mark_as_read',
            'خواندم',
            titleColor: Color(0xFF20A464),
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      ),
      iOS: const DarwinNotificationDetails(
        categoryIdentifier: 'mita_reminders',
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    if (c.repeat == NotifyRepeat.daily) {
      final next = _nextDaily(c.hour, c.minute);
      try {
        debugPrint(
          '[MITA_REMINDER][SCHEDULE] daily; id=$id, itemId=$itemId, '
          'configId=${c.id}, at=${next.toIso8601String()}, tz=${tz.local.name}',
        );
        await _zonedScheduleWithExactFallback(
          id: id,
          title: rtlTitle,
          body: rtlBody,
          scheduledDate: next,
          notificationDetails: details,
          androidScheduleMode: androidScheduleMode,
          matchDateTimeComponents: DateTimeComponents.time,
          payload: payload,
        );
      } on PlatformException catch (e) {
        debugPrint("[MITA_REMINDER][SCHEDULE] daily PlatformException: ${e.code} ${e.message}");
        rethrow;
      } catch (error, stackTrace) {
        debugPrint('[MITA_REMINDER][SCHEDULE] daily FAILED: $error');
        debugPrintStack(stackTrace: stackTrace);
        rethrow;
      }
      return;
    }

    for (final wd in c.weekdays) {
      final next = _nextWeekly(wd, c.hour, c.minute);
      final wId = _notifId("$itemId@$wd", c.id);

      try {
        debugPrint(
          '[MITA_REMINDER][SCHEDULE] weekly; id=$wId, itemId=$itemId, '
          'configId=${c.id}, weekday=$wd, at=${next.toIso8601String()}, tz=${tz.local.name}',
        );
        await _zonedScheduleWithExactFallback(
          id: wId,
          title: rtlTitle,
          body: rtlBody,
          scheduledDate: next,
          notificationDetails: details,
          androidScheduleMode: androidScheduleMode,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          payload: payload,
        );
      } on PlatformException catch (e) {
        debugPrint("[MITA_REMINDER][SCHEDULE] weekly PlatformException: ${e.code} ${e.message}");
        rethrow;
      } catch (error, stackTrace) {
        debugPrint('[MITA_REMINDER][SCHEDULE] weekly FAILED: $error');
        debugPrintStack(stackTrace: stackTrace);
        rethrow;
      }
    }
  }

  tz.TZDateTime _nextDaily(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!scheduled.isAfter(now)) {
      // Construct the next calendar date rather than adding 24 elapsed hours;
      // this preserves the selected wall-clock time across DST boundaries.
      scheduled = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + 1,
        hour,
        minute,
      );
    }
    return scheduled;
  }

  tz.TZDateTime _nextWeekly(int weekday1to7, int hour, int minute) {
    if (weekday1to7 < DateTime.monday || weekday1to7 > DateTime.sunday) {
      throw ArgumentError.value(weekday1to7, 'weekday1to7', 'Must be between 1 and 7');
    }
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      throw ArgumentError('Reminder time must be a valid 24-hour time.');
    }
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);

    while (scheduled.weekday != weekday1to7 || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
      scheduled = tz.TZDateTime(tz.local, scheduled.year, scheduled.month, scheduled.day, hour, minute);
    }
    return scheduled;
  }
  Future<void> _handleTap(String? payload) async {
    debugPrint('🔨 _handleTap called with payload: $payload'); // ✅ این خط رو اضافه کن

    if (payload == null || payload.isEmpty) {
      debugPrint('❌ Payload is null or empty');
      return;
    }

    final map = jsonDecode(payload);
    if (map is! Map) return;
    final itemId = (map["itemId"] ?? "") as String;
    if (itemId.isEmpty) return;
    if (navigatorKey.currentState == null || navigatorKey.currentContext == null) {
      _pendingItemId = itemId;
      _pendingItemSource = 'notification';
      return;
    }
    await _openItem(itemId, source: 'notification');
  }


  Future<void> _openItem(String itemId, {String source = 'app'}) async {
    final nav = navigatorKey.currentState;
    if (nav == null) {
      _pendingItemId = itemId;
      _pendingItemSource = source;
      return;
    }
    nav.popUntil((route) => route.isFirst);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = navigatorKey.currentContext;
      if (context != null) {
        ItemDetailSheet.show(context, itemId: itemId, openSource: source);
      } else {
        _pendingItemId = itemId;
        _pendingItemSource = source;
      }
    });
  }

  bool _isMitaReminderPayload(String? payload) {
    if (payload == null || payload.isEmpty) return false;
    try {
      final decoded = jsonDecode(payload);
      return decoded is Map &&
          decoded['itemId'] is String &&
          decoded['configId'] is String;
    } catch (_) {
      return false;
    }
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

