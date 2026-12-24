import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef SyncTask = Future<void> Function();
typedef GrowthSyncTask = Future<void> Function({required bool force});

/// One orchestration point for all cross-device synchronization.
///
/// Screens read from local stores. They call [syncForRefresh] only from an
/// explicit pull-to-refresh gesture; account settings can call [syncNow].
class CentralSyncService extends ChangeNotifier {
  CentralSyncService({
    required AppStorage storage,
    required EngagementRepository engagementRepository,
  })  : _storage = storage,
        _engagementRepository = engagementRepository {
    final raw = _storage.getString(_lastSuccessKey);
    lastSuccessfulSync = DateTime.tryParse(raw ?? '')?.toLocal();
    unawaited(_refreshPendingCount());
  }

  static const String _lastSuccessKey = 'central_sync_last_success_v1';

  final AppStorage _storage;
  final EngagementRepository _engagementRepository;

  SyncTask? _notificationsSync;
  SyncTask? _favoritesSync;
  GrowthSyncTask? _growthSync;

  Future<void>? _inFlight;
  bool _inFlightForce = false;
  Future<void>? _restoreInFlight;
  Future<void>? _notificationsInFlight;
  Future<void>? _favoritesInFlight;
  bool isSyncing = false;
  DateTime? lastSuccessfulSync;
  String? lastError;
  int pendingChangesCount = 0;

  void registerNotificationsSync(SyncTask task) {
    _notificationsSync = task;
  }

  void registerFavoritesSync(SyncTask task) {
    _favoritesSync = task;
  }

  void registerGrowthSync(GrowthSyncTask task) {
    _growthSync = task;
  }

  /// Smart sync for page refresh: notification/favorite changes are checked
  /// every time; Growth and footprint backup remain seven-day gated.
  Future<void> syncForRefresh() => _run(force: false);

  /// Explicit user action from the Account screen. Runs every sync domain.
  Future<void> syncNow() => _run(force: true);

  /// First sign-in on a device restores the account snapshot once. Subsequent
  /// app starts stay local-only unless the user refreshes or requests Sync Now.
  Future<void> restoreIfNeeded() async {
    final running = _restoreInFlight;
    if (running != null) {
      await running;
      return;
    }
    final future = _restoreCurrentAccountIfNeeded();
    _restoreInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_restoreInFlight, future)) _restoreInFlight = null;
    }
  }

  Future<void> _restoreCurrentAccountIfNeeded() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    final key = 'central_sync_initial_restore_v1::$userId';
    if (_storage.getBool(key) ?? false) return;
    await syncNow();
    if (lastError == null) await _storage.setBool(key, true);
  }

  /// Notification changes are synchronized immediately without forcing the
  /// unrelated Growth/footprint backup ahead of its seven-day window.
  Future<void> syncNotificationsOnly() async {
    final running = _notificationsInFlight;
    if (running != null) {
      await running;
      return syncNotificationsOnly();
    }
    final task = _notificationsSync;
    if (task == null) return;
    final future = _performNotificationsSync(task);
    _notificationsInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_notificationsInFlight, future)) _notificationsInFlight = null;
    }
  }

  Future<void> _performNotificationsSync(SyncTask task) async {
    try {
      await task();
      lastError = null;
    } catch (_) {
      lastError = 'همگام‌سازی اعلان‌ها انجام نشد.';
      await _refreshPendingCount();
      notifyListeners();
      rethrow;
    }
    await _refreshPendingCount();
    notifyListeners();
  }

  Future<void> syncFavoritesOnly({bool rethrowOnFailure = false}) async {
    final running = _favoritesInFlight;
    if (running != null) {
      await running;
      return syncFavoritesOnly(rethrowOnFailure: rethrowOnFailure);
    }
    final task = _favoritesSync;
    if (task == null) return;
    final future = _performFavoritesSync(task, rethrowOnFailure: rethrowOnFailure);
    _favoritesInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_favoritesInFlight, future)) _favoritesInFlight = null;
    }
  }

  Future<void> _performFavoritesSync(
    SyncTask task, {
    required bool rethrowOnFailure,
  }) async {
    try {
      await task();
      lastError = null;
    } catch (_) {
      lastError = 'همگام‌سازی علاقه‌مندی‌ها انجام نشد.';
      if (rethrowOnFailure) {
        await _refreshPendingCount();
        notifyListeners();
        rethrow;
      }
    }
    await _refreshPendingCount();
    notifyListeners();
  }

  Future<void> _run({required bool force}) async {
    final running = _inFlight;
    if (running != null) {
      final shouldUpgradeToForcedSync = force && !_inFlightForce;
      await running;
      if (shouldUpgradeToForcedSync) await _run(force: true);
      return;
    }

    late final Future<void> tracked;
    tracked = _execute(force: force).whenComplete(() {
      if (identical(_inFlight, tracked)) {
        _inFlight = null;
        _inFlightForce = false;
      }
    });
    _inFlight = tracked;
    _inFlightForce = force;
    await tracked;
  }

  Future<void> _execute({required bool force}) async {
    isSyncing = true;
    lastError = null;
    notifyListeners();

    var failed = false;
    Future<void> runTask(Future<void> Function()? task) async {
      if (task == null) return;
      try {
        await task();
      } catch (_) {
        failed = true;
      }
    }

    try {
      await runTask(syncNotificationsOnly);
      await runTask(() => syncFavoritesOnly(rethrowOnFailure: true));
      if (_growthSync != null) {
        await runTask(() => _growthSync!(force: force));
      } else {
        await runTask(() => _engagementRepository.syncPendingForCurrentUser(force: force));
      }

      if (failed) {
        lastError = 'بخشی از اطلاعات همگام نشد؛ تغییرات محلی حفظ شده‌اند و در تلاش بعدی دوباره ارسال می‌شوند.';
      } else {
        final now = DateTime.now();
        lastSuccessfulSync = now;
        await _storage.setString(_lastSuccessKey, now.toUtc().toIso8601String());
      }
    } finally {
      await _refreshPendingCount();
      isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> _refreshPendingCount() async {
    try {
      var count = 0;
      final userId = Supabase.instance.client.auth.currentUser?.id;
      final ownerScope = await _engagementRepository.currentOwnerScope();
      final events = await _engagementRepository.loadLocalEvents(ownerScope: ownerScope);
      count += events.where((event) => !event.synced).length;

      if (userId != null) {
        if (_storage.getBool('${StorageKeys.notificationsSyncPending}::user_$userId') ?? false) {
          count++;
        }
        if (_storage.getBool('${StorageKeys.dailyGoalSyncPending}::user_$userId') ?? false) {
          count++;
        }
        final favoriteRaw = _storage.getString('favorites_pending_ops_v1::user_$userId');
        if (favoriteRaw != null && favoriteRaw.isNotEmpty) {
          try {
            final decoded = jsonDecode(favoriteRaw);
            if (decoded is List) count += decoded.length;
          } catch (_) {}
        }
      }
      pendingChangesCount = count;
    } catch (_) {
      // Status counters must never block synchronization or local UI.
    }
  }
}
