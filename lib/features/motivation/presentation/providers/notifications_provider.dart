import "dart:async";
import "package:flutter/widgets.dart";
import "package:mita_motivate/core/services/service_locator.dart";
import "package:mita_motivate/core/monitoring/mita_error_reporter.dart";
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
  Future<void> _rescheduleQueue = Future<void>.value();
  // Serialize item-rule changes so rapid selections cannot overwrite each
  // other's snapshots while local persistence and alarm rescheduling await.
  Future<void> _itemScheduleQueue = Future<void>.value();
  Future<void> _cloudSyncQueue = Future<void>.value();
  String? _activeUserScope;
  bool _scopeInitialized = false;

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
    debugPrint('✅ attachMotivation called');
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
      final isNewScope = !_scopeInitialized || _activeUserScope != userId;
      if (isNewScope) {
        _activeUserScope = userId;
        _scopeInitialized = true;
      }
      final hadAccountData =
          userId != null && _local.hasStoredDataForUser(userId);
      final guestHasPendingConfigChanges = userId != null &&
          (_storage.getBool(
                'guest::${StorageKeys.notificationsSyncPending}',
              ) ??
              false);
      final shouldMigrateGuestData = userId != null &&
          !hadAccountData &&
          _local.hasGuestData() &&
          guestHasPendingConfigChanges;
      if (shouldMigrateGuestData) {
        // Only user-edited guest schedules may become account data.
        await _storage.setBool(
          '${StorageKeys.notificationsSyncPending}::user_$userId',
          true,
        );
      }
      await _local.setScope(
        userId,
        migrateGuestData: shouldMigrateGuestData,
      );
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

  /// Serialize reminder snapshot uploads so an older request cannot finish
  /// after a newer edit and overwrite the latest cloud state.
  Future<void> syncWithCloud() {
    final operation = _cloudSyncQueue.then((_) => _syncWithCloudOnce());
    _cloudSyncQueue = operation.catchError((Object error, StackTrace stackTrace) {
      debugPrint('[MITA_SYNC][NOTIFICATIONS] queued sync failed: $error');
    });
    return operation;
  }

  Future<void> _syncWithCloudOnce() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      debugPrint('[MITA_SYNC][NOTIFICATIONS] skipped: no authenticated user');
      return;
    }

    try {
      // The provider is created before AuthProvider finishes its asynchronous
      // account-scope switch. Never sync the initial guest/empty in-memory
      // snapshot: wait for initialization and force the authenticated scope.
      await _initFuture;
      await setUserScope(userId);
      if (_client.auth.currentUser?.id != userId) {
        debugPrint('[MITA_SYNC][NOTIFICATIONS] aborted: account changed during local scope preparation');
        return;
      }

      // Read the persisted account namespace, not a possibly stale provider list.
      configs = _local.loadConfigs();
      rules = _local.loadRules();
      final pendingKey = '${StorageKeys.notificationsSyncPending}::user_$userId';
      final revisionKey = '$pendingKey::revision';
      final sentRevision = _storage.getInt(revisionKey) ?? 0;
      final pending = _storage.getBool(pendingKey) ?? false;
      debugPrint(
        '[MITA_SYNC][NOTIFICATIONS] local snapshot ready; '
        'pending=$pending, configs=${configs.length}, rules=${rules.length}',
      );

      debugPrint('[MITA_SYNC][NOTIFICATIONS] loading cloud snapshot...');
      final remote = await _sync.load(userId);
      if (_client.auth.currentUser?.id != userId) {
        debugPrint('[MITA_SYNC][NOTIFICATIONS] aborted: account changed during load');
        return;
      }

      final remoteConfigs = remote?['notification_configs'];
      debugPrint(
        '[MITA_SYNC][NOTIFICATIONS] cloud snapshot loaded; '
        'rowExists=${remote != null}, '
        'configs=${remoteConfigs is List ? remoteConfigs.length : 'invalid'}',
      );

      final remoteSnapshotValid =
          remote != null && remoteConfigs is List;
      if (remote != null && !remoteSnapshotValid) {
        // Never overwrite an existing but malformed cloud snapshot with a
        // possibly incomplete local cache. Surface the problem for diagnosis.
        throw StateError('Cloud notification snapshot is incomplete or invalid');
      }

      final hasLocalAccountSnapshot = _local.hasStoredDataForUser(userId);
      final shouldUploadLocal = remote == null ||
          (pending && hasLocalAccountSnapshot);

      debugPrint(
        '[MITA_SYNC][NOTIFICATIONS] sync decision; '
        'remoteExists=${remote != null}, remoteValid=$remoteSnapshotValid, '
        'pending=$pending, hasLocalAccountSnapshot=$hasLocalAccountSnapshot, '
        'action=${shouldUploadLocal ? 'upload_local' : 'restore_cloud'}',
      );

      if (shouldUploadLocal) {
        final localConfigs = _local.exportConfigs();
        debugPrint(
          '[MITA_SYNC][NOTIFICATIONS] uploading local schedule snapshot; '
          'configs=${localConfigs.length}',
        );
        await _sync.saveNotifications(
          userId,
          configs: localConfigs,
        );
        debugPrint('[MITA_SYNC][NOTIFICATIONS] upload completed');
        await _reschedule(allowCloudFallback: true);
      } else {
        debugPrint('[MITA_SYNC][NOTIFICATIONS] restoring cloud snapshot to local storage');
        await _local.importConfigs(
          configs: remoteConfigs as List<dynamic>,
        );
        configs = _local.loadConfigs();
        // Item selections are device-local and must never be restored from cloud.
        rules = _local.loadRules();
        await _reschedule(allowCloudFallback: true);
        notifyListeners();
        debugPrint(
          '[MITA_SYNC][NOTIFICATIONS] restore completed; '
          'configs=${configs.length}, rules=${rules.length}',
        );
      }

      if (_client.auth.currentUser?.id == userId &&
          (_storage.getInt(revisionKey) ?? 0) == sentRevision) {
        await _storage.remove(pendingKey);
        await _local.clearGuestScope();
        debugPrint('[MITA_SYNC][NOTIFICATIONS] pending marker cleared');
      }
    } catch (error, stackTrace) {
      MitaErrorReporter.report('notification_preferences_sync', stackTrace);
      debugPrint('[MITA_SYNC][NOTIFICATIONS] ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<void> _markNotificationsPending() async {
    final userId = _client.auth.currentUser?.id;
    final pendingKey = userId == null
        ? 'guest::${StorageKeys.notificationsSyncPending}'
        : '${StorageKeys.notificationsSyncPending}::user_$userId';
    final revisionKey = '$pendingKey::revision';
    await _storage.setInt(revisionKey, (_storage.getInt(revisionKey) ?? 0) + 1);
    await _storage.setBool(pendingKey, true);
  }

  Future<void> _persistConfigChanges() async {
    // Persist the full latest snapshot before setting the dirty marker.
    await _local.saveConfigs(configs);
    await _markNotificationsPending();
    if (_client.auth.currentUser != null) {
      try {
        await syncWithCloud();
      } catch (error) {
        // Keep the pending marker and local snapshot for Splash retry.
        debugPrint('[MITA_SYNC][NOTIFICATIONS] immediate sync deferred: $error');
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(() async {
      // Refresh special access after the user returns from Android Settings.
      // This remains entirely local; no cloud synchronization is triggered.
      bool exactAllowed = false;
      try {
        exactAllowed = await _notif.canScheduleExactAlarms();
      } catch (error, stackTrace) {
        MitaErrorReporter.report('notification_lifecycle_permission_check', stackTrace);
      }
      debugPrint(
        '[MITA_REMINDER][LIFECYCLE] app resumed; '
        'exactAlarmAllowed=$exactAllowed',
      );
      await _reschedule();
      notifyListeners();
    }());
  }

  /// Opens Android's exact-alarm special-access screen when needed.
  /// The app lifecycle handler re-checks access and rebuilds local alarms
  /// after the user returns from Settings.
  Future<bool> requestExactAlarmPermission() {
    return _notif.requestExactAlarmPermission();
  }

  // متد جدید برای reschedule از بیرون
  Future<void> reschedule() async {
    debugPrint('🔔 NotificationsProvider.reschedule() called');
    await _reschedule();
  }

  Future<void> _reschedule({bool allowCloudFallback = false}) {
    // Multiple lifecycle/settings changes can arrive close together. Serialize
    // them so an older snapshot cannot cancel alarms created by a newer one.
    final operation = _rescheduleQueue.then(
      (_) => _performReschedule(allowCloudFallback: allowCloudFallback),
    );
    _rescheduleQueue = operation.catchError((Object error, StackTrace stackTrace) {
      MitaErrorReporter.report('notification_reschedule_queue', stackTrace);
      debugPrint('[MITA_REMINDER][PROVIDER] queued reschedule failed');
      debugPrintStack(stackTrace: stackTrace);
    });
    return operation;
  }

  Future<void> _performReschedule({required bool allowCloudFallback}) async {
    debugPrint('[MITA_REMINDER][PROVIDER] reschedule started; '
        'allowCloudFallback=$allowCloudFallback, '
        'configs=${configs.length}, rules=${rules.length}, '
        'motivationCache=${_mp?.getCacheSize() ?? 0}');

    // Missing local text is handled per reminder by NotificationService.
    // The corresponding OS IDs remain protected while unrelated reminders
    // continue to be rebuilt; no catalog/network access is added here.
    final resolved = <String, Future<({String title, String body})?>>{};
    await _notif.rescheduleAll(
      configs: configs,
      rules: rules,
      resolveItemText: (itemId) => resolved.putIfAbsent(itemId, () async {
        var cachedItem = _mp?.getItemById(itemId);
        if (cachedItem == null && _mp != null) {
          cachedItem = await _mp!.getCachedItemById(itemId);
          if (cachedItem != null) {
            debugPrint(
              '[MITA_REMINDER][PROVIDER] item resolved from Drift catalog; itemId=$itemId',
            );
          }
        }
        if (cachedItem != null) {
          await _local.saveItemText(
            itemId,
            title: cachedItem.title,
            body: cachedItem.content,
          );
          return (title: cachedItem.title, body: cachedItem.content);
        }

        final localText = _local.loadItemText(itemId);
        if (localText != null) {
          return (
            title: localText['title'] ?? '',
            body: localText['body'] ?? '',
          );
        }

        if (!allowCloudFallback) return null;

        // This is the only permitted legacy-content fallback: it runs while
        // the user explicitly executes Central Sync, never on page entry.
        final itemText = await resolveNotificationItemText(
          cachedItem: null,
          loadQuote: () => _quoteRepo.getQuoteById(itemId),
          loadMusic: () => _musicRepo.getMusicByIdForNotification(itemId),
          loadMantra: () => _mantraRepo.getMantraById(itemId),
        );
        if (itemText != null) {
          await _local.saveItemText(
            itemId,
            title: itemText.title,
            body: itemText.body,
          );
        }
        debugPrint(
          '[MITA_REMINDER][PROVIDER] item resolution; '
          'itemId=$itemId, found=${itemText != null}, '
          'source=central_sync_fallback',
        );
        return itemText;
      }),
    );
  }
  // ---------- Config CRUD ----------
  Future<void> addConfig(NotificationConfig c) async {
    configs = [...configs, c];
    await _persistConfigChanges();
    await _reschedule();
    notifyListeners();
  }

  Future<void> updateConfig(NotificationConfig c) async {
    configs = configs.map((x) => x.id == c.id ? c : x).toList(growable: false);
    await _persistConfigChanges();
    await _reschedule();
    notifyListeners();
  }

  Future<void> deleteConfig(String configId) async {
    configs = configs.where((c) => c.id != configId).toList(growable: false);
    rules = rules.where((r) => r.configId != configId).toList(growable: false);

    await _persistConfigChanges();
    await _local.saveRules(rules);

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
  }) {
    return _queueItemSchedule(() => _setItemSchedule(
          itemId: itemId,
          configId: configId,
          enabled: enabled,
        ));
  }

  Future<void> _setItemSchedule({
    required String itemId,
    required String configId,
    required bool enabled,
  }) async {
    // Revoking/disabling a reminder must remain possible even when the OS
    // notification permission has since been removed.
    if (enabled && !await _notif.isPermissionGranted()) return;

    final cachedItem = _mp?.getItemById(itemId);
    if (cachedItem != null) {
      await _local.saveItemText(
        itemId,
        title: cachedItem.title,
        body: cachedItem.content,
      );
    }

    final nextRule = ScheduledItemRule(
      itemId: itemId,
      configId: configId,
      enabled: enabled,
    );

    // Replace only this item/config pair. All other selected items remain
    // intact, including when several switches are changed in quick succession.
    rules = [
      ...rules.where(
        (rule) => rule.itemId != itemId || rule.configId != configId,
      ),
      nextRule,
    ];
    await _local.saveRules(rules);

    await _reschedule();
    notifyListeners();
  }

  Future<void> _queueItemSchedule(Future<void> Function() action) {
    final operation = _itemScheduleQueue.then((_) => action());
    _itemScheduleQueue = operation.catchError(
      (Object error, StackTrace stackTrace) {
        MitaErrorReporter.report('notification_item_schedule_update', stackTrace);
        debugPrint('[MITA_REMINDER][PROVIDER] item schedule update failed');
        debugPrintStack(stackTrace: stackTrace);
      },
    );
    return operation;
  }

  List<ScheduledItemRule> rulesForItem(String itemId) =>
      rules.where((r) => r.itemId == itemId).toList(growable: false);

  Future<void> toggleScheduleItem({
    required String itemId,
    required String configId,
  }) {
    return _queueItemSchedule(() async {
      final idx = rules.indexWhere(
        (rule) => rule.itemId == itemId && rule.configId == configId,
      );
      final wasEnabled = idx >= 0 && rules[idx].enabled;
      final nextEnabled = !wasEnabled;
      if (nextEnabled && !await _notif.isPermissionGranted()) return;

      final cachedItem = _mp?.getItemById(itemId);
      if (cachedItem != null) {
        await _local.saveItemText(
          itemId,
          title: cachedItem.title,
          body: cachedItem.content,
        );
      }

      rules = [
        ...rules.where(
          (rule) => rule.itemId != itemId || rule.configId != configId,
        ),
        ScheduledItemRule(
          itemId: itemId,
          configId: configId,
          enabled: nextEnabled,
        ),
      ];
      await _local.saveRules(rules);

      await _reschedule();
      notifyListeners();
    });
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

