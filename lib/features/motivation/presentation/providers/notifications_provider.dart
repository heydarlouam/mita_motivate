import "dart:async";
import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:mita_motivate/core/services/service_locator.dart";
import "package:mita_motivate/core/engagement/engagement_repository.dart";
import "package:mita_motivate/features/motivation/presentation/providers/motivation_provider.dart";
import "package:mita_motivate/features/motivation/data/models/item_entity.dart";
import "package:mita_motivate/features/motivation/data/repositories/quote/quote_repository.dart";
import "package:mita_motivate/features/motivation/data/repositories/music/music_repository.dart";
import "package:mita_motivate/features/motivation/data/repositories/mantra/mantra_repository.dart";
import "package:uuid/uuid.dart";
import "../../../../core/notifications/notification_models.dart";
import "../../../../core/notifications/notification_service.dart";
import "../../../../core/notifications/notification_item_resolver.dart";
import "../../../../core/settings/notifications_local_datasource.dart";
import "../../../../core/sync/notification_preferences_sync_service.dart";
import "../../../../core/sync/central_sync_service.dart";
import "../../../../core/storage/app_storage.dart";
import "package:supabase_flutter/supabase_flutter.dart";





class NotificationsProvider extends ChangeNotifier with WidgetsBindingObserver {
  late final NotificationsLocalDataSource _local;
  late final AppStorage _storage;
  final NotificationPreferencesSyncService _sync = NotificationPreferencesSyncService();
  final SupabaseClient _client = Supabase.instance.client;
  late final NotificationService _notif;
  late final QuoteRepository _quoteRepo;
  late final MusicRepository _musicRepo;
  late final MantraRepository _mantraRepo;

  MotivationProvider? _mp;

  bool isReady = false;
  List<NotificationConfig> configs = [];
  List<ScheduledItemRule> rules = [];
  bool _didInit = false;
  late final Future<void> _initFuture;
  Future<void> _scopeQueue = Future<void>.value();

  NotificationsProvider() {
    _local = locator.get<NotificationsLocalDataSource>();
    _storage = locator<AppStorage>();
    WidgetsBinding.instance.addObserver(this);
    _notif = locator.get<NotificationService>();
    _quoteRepo = locator.get<QuoteRepository>();
    _musicRepo = locator.get<MusicRepository>();
    _mantraRepo = locator.get<MantraRepository>();
    _initFuture = _init();
    locator<CentralSyncService>().registerNotificationsSync(syncWithCloud);
  }

  void attachMotivation(MotivationProvider mp) {
    print('✅ attachMotivation called');
    _mp = mp;
  }

  Future<void> _init() async {
    if (_didInit) return;
    _didInit = true;
    await _loadScopedSchedules();
    // SplashGate reschedules after the content catalog has loaded.
    isReady = true;
    notifyListeners();
  }

  Future<void> _loadScopedSchedules() async {
    configs = _local.loadConfigs();
    rules = _local.loadRules();
    if (configs.isEmpty) {
      configs = [
        NotificationConfig(
          id: const Uuid().v4(),
          name: "روزانه - صبح",
          hour: 9,
          minute: 0,
          repeat: NotifyRepeat.daily,
          weekdays: const [],
          enabled: true,
        ),
      ];
      await _local.saveConfigs(configs);
    }
  }

  /// Keeps scheduled reminders private to the active guest/account profile.
  Future<void> setUserScope(String? userId) {
    _scopeQueue = _scopeQueue.then((_) async {
      await _initFuture;
      final hadAccountData = userId != null && _local.hasStoredDataForUser(userId);
      final hadGuestData = userId != null && _local.hasGuestData();
      await _local.setScope(userId);
      if (userId != null && !hadAccountData && hadGuestData) {
        await _storage.setBool(
          '${StorageKeys.notificationsSyncPending}::user_$userId',
          true,
        );
      }
      await _loadScopedSchedules();
      // On cold start the catalog is loaded by SplashGate afterwards.
      if (_mp != null && !_mp!.isCacheEmpty()) {
        await _reschedule();
      }
      isReady = true;
      notifyListeners();
    });
    return _scopeQueue;
  }

  /// Cloud sync is invoked only by CentralSyncService from Personalization settings.
  Future<void> syncWithCloud() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      debugPrint('[MITA_SYNC][NOTIFICATIONS] skipped: no authenticated user');
      return;
    }
    final pendingKey = '${StorageKeys.notificationsSyncPending}::user_$userId';
    final pending = _storage.getBool(pendingKey) ?? false;
    debugPrint(
      '[MITA_SYNC][NOTIFICATIONS] local snapshot; pending=$pending, '
      'configs=${configs.length}, rules=${rules.length}',
    );

    try {
      debugPrint('[MITA_SYNC][NOTIFICATIONS] loading cloud snapshot...');
      final remote = await _sync.load(userId);
      if (_client.auth.currentUser?.id != userId) {
        debugPrint('[MITA_SYNC][NOTIFICATIONS] aborted: account changed during load');
        return;
      }

      final remoteConfigs = remote?['notification_configs'];
      final remoteRules = remote?['notification_rules'];
      debugPrint(
        '[MITA_SYNC][NOTIFICATIONS] cloud snapshot loaded; '
        'rowExists=${remote != null}, '
        'configs=${remoteConfigs is List ? remoteConfigs.length : 'invalid'}, '
        'rules=${remoteRules is List ? remoteRules.length : 'invalid'}',
      );

      if (pending || remoteConfigs is! List || remoteConfigs.isEmpty) {
        final localConfigs = _local.exportConfigs();
        final localRules = _local.exportRules();
        debugPrint(
          '[MITA_SYNC][NOTIFICATIONS] uploading local snapshot; '
          'configs=${localConfigs.length}, rules=${localRules.length}',
        );
        await _sync.saveNotifications(
          userId,
          configs: localConfigs,
          rules: localRules,
        );
        debugPrint('[MITA_SYNC][NOTIFICATIONS] upload completed');
      } else {
        debugPrint('[MITA_SYNC][NOTIFICATIONS] restoring cloud snapshot to local storage');
        await _local.importSnapshot(
          configs: remoteConfigs,
          rules: remoteRules is List ? remoteRules : const [],
        );
        configs = _local.loadConfigs();
        rules = _local.loadRules();
        await _reschedule();
        notifyListeners();
        debugPrint(
          '[MITA_SYNC][NOTIFICATIONS] restore completed; '
          'configs=${configs.length}, rules=${rules.length}',
        );
      }

      if (_client.auth.currentUser?.id == userId) {
        await _storage.remove(pendingKey);
        await _local.clearGuestScope();
        debugPrint('[MITA_SYNC][NOTIFICATIONS] pending marker cleared');
      }
    } catch (error, stackTrace) {
      debugPrint('[MITA_SYNC][NOTIFICATIONS] ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<void> _saveAndSyncNotifications() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    final pendingKey = '${StorageKeys.notificationsSyncPending}::user_$userId';
    await _storage.setBool(pendingKey, true);
    // Cloud synchronization is deferred until the user presses Sync Now
    // on the Account screen. Keep this pending marker for that central run.
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(() async {
      // Returning from Android Settings only rebuilds local OS schedules.
      // Cloud synchronization is reserved for the Account screen's Sync Now action.
      // Also handle guest users: exact-alarm access may have just been granted
      // in Android Settings, so rebuild the schedules on returning to Mita.
      await _reschedule();
      notifyListeners();
    }());
  }

  // متد جدید برای reschedule از بیرون
  Future<void> reschedule() async {
    print('🔔 NotificationsProvider.reschedule() called');
    await _reschedule();
  }

  Future<void> _reschedule() async {
    print('🔄 Rescheduling all notifications...');
    print('📋 Rules count: ${rules.length}');

    final enabledRules = rules.where((rule) => rule.enabled).toList(growable: false);
    debugPrint(
      '[MITA_REMINDER][PROVIDER] reschedule requested; '
      'configs=${configs.length}, rules=${rules.length}, '
      'enabledRules=${enabledRules.length}, '
      'motivationCache=${_mp?.getCacheSize() ?? 0}',
    );

    // The screen catalog is lazy-loaded and may not contain every scheduled
    // item. Resolve missing items from their repositories instead of skipping
    // them after cancelAll() has removed the previous OS schedules.
    final resolved = <String, Future<({String title, String body})?>>{};

    await _notif.rescheduleAll(
      configs: configs,
      rules: rules,
      resolveItemText: (itemId) => resolved.putIfAbsent(itemId, () async {
        final itemText = await resolveNotificationItemText(
          cachedItem: _mp?.getItemById(itemId),
          loadQuote: () => _quoteRepo.getQuoteById(itemId),
          loadMusic: () => _musicRepo.getMusicByIdForNotification(itemId),
          loadMantra: () => _mantraRepo.getMantraById(itemId),
        );
        debugPrint(
          '[MITA_REMINDER][PROVIDER] item resolution; '
          'itemId=$itemId, found=${itemText != null}',
        );
        return itemText;
      }),
    );
  }
  // ---------- Config CRUD ----------
  Future<void> addConfig(NotificationConfig c) async {
    configs = [...configs, c];
    await _local.saveConfigs(configs);
    await _saveAndSyncNotifications();
    await _reschedule();
    notifyListeners();
  }

  Future<void> updateConfig(NotificationConfig c) async {
    configs = configs.map((x) => x.id == c.id ? c : x).toList(growable: false);
    await _local.saveConfigs(configs);
    await _saveAndSyncNotifications();
    await _reschedule();
    notifyListeners();
  }

  Future<void> deleteConfig(String configId) async {
    configs = configs.where((c) => c.id != configId).toList(growable: false);
    rules = rules.where((r) => r.configId != configId).toList(growable: false);

    await _local.saveConfigs(configs);
    await _local.saveRules(rules);
    await _saveAndSyncNotifications();

    await _reschedule();
    notifyListeners();
  }

  // ---------- Item scheduling ----------

  // Resolve all published catalog items so a notification can manage its
  // complete audience, including items not currently loaded in the UI cache.
  Future<List<ItemEntity>> getAllNotificationItems() async {
    // The reminder screen reads the already-loaded catalog snapshot only.
    // Opening notification settings must never trigger catalog network reads.
    final motivation = _mp;
    if (motivation == null) return const <ItemEntity>[];
    final byId = <String, ItemEntity>{
      for (final item in motivation.cachedItems) item.id: item,
      for (final item in motivation.recommendationItems) item.id: item,
    };
    return byId.values.toList(growable: false);
  }

  bool isItemScheduledWith(String itemId, String configId) {
    return rules.any((r) => r.itemId == itemId && r.configId == configId && r.enabled);
  }

  bool hasItemRule(String itemId, String configId) {
    return rules.any((r) => r.itemId == itemId && r.configId == configId);
  }

  Future<void> setItemSchedule({
    required String itemId,
    required String configId,
    required bool enabled,
  }) async {
    // Revoking/disabling a reminder must remain possible even when the OS
    // notification permission has since been removed.
    if (enabled && !await _notif.isPermissionGranted()) return;

    final idx = rules.indexWhere((r) => r.itemId == itemId && r.configId == configId);
    final wasEnabled = idx >= 0 && rules[idx].enabled;
    final nextRule = ScheduledItemRule(
      itemId: itemId,
      configId: configId,
      enabled: enabled,
    );
    rules = [
      if (idx >= 0) ...rules.take(idx),
      nextRule,
      if (idx >= 0) ...rules.skip(idx + 1),
    ];
    await _local.saveRules(rules);
    await _saveAndSyncNotifications();
    if (enabled && !wasEnabled) {
      await locator<EngagementRepository>().record(
        itemId: itemId,
        eventType: 'notification_scheduled',
        source: 'notification',
        metadata: {
          'config_id': configId,
          if (_mp?.getItemById(itemId)?.title != null)
            'item_title': _mp!.getItemById(itemId)!.title,
        },
      );
    }
    await _reschedule();
    notifyListeners();
  }

  List<ScheduledItemRule> rulesForItem(String itemId) =>
      rules.where((r) => r.itemId == itemId).toList(growable: false);

  Future<void> toggleScheduleItem({
    required String itemId,
    required String configId,
  }) async {
    final idx = rules.indexWhere((r) => r.itemId == itemId && r.configId == configId);
    final wasEnabled = idx >= 0 && rules[idx].enabled;
    final nextEnabled = !wasEnabled;
    if (nextEnabled && !await _notif.isPermissionGranted()) return;

    if (idx >= 0) {
      rules = [
        ...rules.sublist(0, idx),
        ScheduledItemRule(itemId: itemId, configId: configId, enabled: nextEnabled),
        ...rules.sublist(idx + 1),
      ];
    } else {
      rules = [...rules, ScheduledItemRule(itemId: itemId, configId: configId, enabled: true)];
    }

    await _local.saveRules(rules);
    await _saveAndSyncNotifications();
    if (nextEnabled) {
      await locator<EngagementRepository>().record(
        itemId: itemId,
        eventType: 'notification_scheduled',
        source: 'notification',
        metadata: {'config_id': configId},
      );
    }
    await _reschedule();
    notifyListeners();
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

