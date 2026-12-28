import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mita_motivate/core/monitoring/mita_error_reporter.dart';
import 'package:mita_motivate/core/orders/orders_cache_service.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef SyncTask = Future<void> Function();

/// One orchestration point for all cross-device synchronization.
///
/// Screens read from local stores. Cloud synchronization starts only from the Sync Now action in Personalization settings.
class CentralSyncService extends ChangeNotifier {
  CentralSyncService({
    required AppStorage storage,
    required OrdersCacheService ordersCacheService,
  })  : _storage = storage,
        _ordersCacheService = ordersCacheService {
    final raw = _storage.getString(_lastSuccessKey);
    lastSuccessfulSync = DateTime.tryParse(raw ?? '')?.toLocal();
    unawaited(_refreshPendingCount());
  }

  static const String _lastSuccessKey = 'central_sync_last_success_v1';

  final AppStorage _storage;
  final OrdersCacheService _ordersCacheService;

  SyncTask? _notificationsSync;
  SyncTask? _favoritesSync;
  SyncTask? _catalogRefresh;
  Future<void>? _postLoginRestoreInFlight;

  Future<bool>? _inFlight;
  Future<bool>? _pendingDomainsInFlight;
  Future<void>? _notificationsInFlight;
  Future<void>? _favoritesInFlight;
  bool isSyncing = false;
  DateTime? lastSuccessfulSync;
  String? lastError;
  int pendingChangesCount = 0;
  int pendingFavoritesCount = 0;
  bool notificationsSyncPending = false;
  bool _backendSyncAllowed = false;

  /// Updated only after the installation RPC confirms an active session.
  void setBackendSyncAllowed(bool allowed) {
    _backendSyncAllowed = allowed;
    debugPrint('[MITA_SYNC][CENTRAL] backendSyncAllowed=$allowed');
  }

  bool get hasUnbackedUpData =>
      pendingFavoritesCount > 0 ||
      notificationsSyncPending;

  void registerNotificationsSync(SyncTask task) {
    _notificationsSync = task;
  }

  void registerFavoritesSync(SyncTask task) {
    _favoritesSync = task;
  }

  void registerCatalogRefresh(SyncTask task) {
    _catalogRefresh = task;
  }

  /// Restores the signed-in account snapshot without delaying navigation.
  /// This deliberately excludes reminder item rules and installation RPCs.
  Future<void> restoreAfterLogin(String userId) {
    final running = _postLoginRestoreInFlight;
    if (running != null) return running;
    if (Supabase.instance.client.auth.currentUser?.id != userId ||
        !_backendSyncAllowed) {
      debugPrint('[MITA_SYNC][LOGIN_RESTORE] skipped; account/backend not ready');
      return Future<void>.value();
    }

    late final Future<void> tracked;
    tracked = _performPostLoginRestore(userId).whenComplete(() {
      if (identical(_postLoginRestoreInFlight, tracked)) {
        _postLoginRestoreInFlight = null;
      }
    });
    _postLoginRestoreInFlight = tracked;
    return tracked;
  }

  Future<void> _performPostLoginRestore(String userId) async {
    isSyncing = true;
    lastError = null;
    notifyListeners();
    final failures = <String>[];

    Future<void> runDomain(String name, Future<void> Function() task) async {
      if (Supabase.instance.client.auth.currentUser?.id != userId) return;
      final watch = Stopwatch()..start();
      debugPrint('[MITA_SYNC][LOGIN_RESTORE][$name] START');
      try {
        await task();
        if (Supabase.instance.client.auth.currentUser?.id != userId) return;
        debugPrint('[MITA_SYNC][LOGIN_RESTORE][$name] SUCCESS durationMs=${watch.elapsedMilliseconds}');
      } catch (error, stackTrace) {
        failures.add(name);
        debugPrint('[MITA_SYNC][LOGIN_RESTORE][$name] FAILED: $error');
        MitaErrorReporter.report('login_restore_${name.toLowerCase()}', stackTrace);
      }
    }

    try {
      await Future.wait<void>([
        runDomain('ORDERS', () async {
          final orders = await _ordersCacheService.refreshAndMerge();
          debugPrint('[MITA_SYNC][LOGIN_RESTORE][ORDERS] cached=${orders.length}');
        }),
        runDomain('CATEGORIES', () async {
          final task = _catalogRefresh;
          if (task == null) throw StateError('Catalog refresh handler is not registered');
          await task();
        }),
        runDomain('NOTIFICATIONS', _syncNotificationsOnly),
        runDomain('FAVORITES', () => _syncFavoritesOnly(rethrowOnFailure: true)),
      ]);
      if (Supabase.instance.client.auth.currentUser?.id == userId &&
          failures.isNotEmpty) {
        lastError = 'بازیابی برخی اطلاعات پس از ورود ناموفق بود: ${failures.join(', ')}';
      }
      debugPrint('[MITA_SYNC][LOGIN_RESTORE] finished; failures=${failures.join(', ')}');
    } finally {
      await _refreshPendingCount();
      isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> refreshStatus() async {
    await _refreshPendingCount();
    notifyListeners();
  }

  /// Explicit user action from Settings & Personalization. Runs every sync domain.
  Future<bool> syncNow() {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    debugPrint('[MITA_SYNC][CENTRAL] user requested sync; authenticated=${userId != null}');
    if (userId == null) {
      lastError = 'برای همگام‌سازی ابتدا وارد حساب کاربری شوید.';
      notifyListeners();
      return Future<bool>.value(false);
    }
    return _run();
  }

  /// Sync only pending reminder configuration and favorites. Purchases and
  /// installation-transfer RPCs are intentionally excluded.
  Future<bool> syncPendingDomains() {
    final running = _pendingDomainsInFlight;
    if (running != null) return running;
    late final Future<bool> tracked;
    tracked = _performPendingDomainsSync().whenComplete(() {
      if (identical(_pendingDomainsInFlight, tracked)) {
        _pendingDomainsInFlight = null;
      }
    });
    _pendingDomainsInFlight = tracked;
    return tracked;
  }

  Future<bool> _performPendingDomainsSync() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return false;
    await _refreshPendingCount();
    if (!hasUnbackedUpData) return true;
    if (!_backendSyncAllowed) {
      debugPrint('[MITA_SYNC][CENTRAL] pending sync deferred: backend is not confirmed reachable');
      return false;
    }

    isSyncing = true;
    lastError = null;
    notifyListeners();
    try {
      // Supabase domain requests are the reachability check. A network
      // interface status alone cannot guarantee that the backend is reachable.
      if (notificationsSyncPending) await _syncNotificationsOnly();
      await _refreshPendingCount();
      if (pendingFavoritesCount > 0) {
        await _syncFavoritesOnly(rethrowOnFailure: true);
      }
      await _refreshPendingCount();
      if (hasUnbackedUpData) {
        throw StateError('تغییرات جدیدی هنوز در صف همگام‌سازی هستند.');
      }
      return true;
    } catch (error, stackTrace) {
      lastError = 'همگام‌سازی تغییرات معوق انجام نشد: $error';
      MitaErrorReporter.report('pending_domains_sync', stackTrace);
      await _refreshPendingCount();
      return false;
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  /// Invoked only as part of the explicit profile synchronization.
  Future<void> _syncNotificationsOnly() async {
    final running = _notificationsInFlight;
    if (running != null) {
      await running;
      return _syncNotificationsOnly();
    }
    final task = _notificationsSync;
    if (task == null) throw StateError('Notification sync handler is not registered');
    final future = _performNotificationsSync(task);
    _notificationsInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_notificationsInFlight, future)) _notificationsInFlight = null;
    }
  }

  Future<void> _performNotificationsSync(SyncTask task) async {
    debugPrint('[MITA_SYNC][NOTIFICATIONS] started');
    try {
      await task();
      debugPrint('[MITA_SYNC][NOTIFICATIONS] completed');
      lastError = null;
    } catch (error, stackTrace) {
      debugPrint('[MITA_SYNC][NOTIFICATIONS] FAILED: $error');
      debugPrintStack(stackTrace: stackTrace);
      lastError = 'همگام‌سازی اعلان‌ها انجام نشد: $error';
      await _refreshPendingCount();
      notifyListeners();
      rethrow;
    }
    await _refreshPendingCount();
    notifyListeners();
  }

  Future<void> _syncFavoritesOnly({bool rethrowOnFailure = false}) async {
    final running = _favoritesInFlight;
    if (running != null) {
      await running;
      return _syncFavoritesOnly(rethrowOnFailure: rethrowOnFailure);
    }
    final task = _favoritesSync;
    if (task == null) throw StateError('Favorites sync handler is not registered');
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
    debugPrint('[MITA_SYNC][FAVORITES] started');
    try {
      await task();
      debugPrint('[MITA_SYNC][FAVORITES] completed');
      lastError = null;
    } catch (error, stackTrace) {
      debugPrint('[MITA_SYNC][FAVORITES] FAILED: $error');
      debugPrintStack(stackTrace: stackTrace);
      lastError = 'همگام‌سازی علاقه‌مندی‌ها انجام نشد: $error';
      if (rethrowOnFailure) {
        await _refreshPendingCount();
        notifyListeners();
        rethrow;
      }
    }
    await _refreshPendingCount();
    notifyListeners();
  }

  Future<bool> _run() async {
    final running = _inFlight;
    if (running != null) return running;

    late final Future<bool> tracked;
    tracked = _execute().whenComplete(() {
      if (identical(_inFlight, tracked)) _inFlight = null;
    });
    _inFlight = tracked;
    return tracked;
  }

  Future<bool> _execute() async {
    isSyncing = true;
    lastError = null;
    notifyListeners();

    var failed = false;
    final failedDomains = <String>[];
    final failureDetails = <String>[];
    var succeeded = false;
    Future<void> runTask(String domain, Future<void> Function()? task) async {
      if (task == null) {
        failed = true;
        failedDomains.add(domain);
        failureDetails.add('$domain: sync handler is not registered');
        debugPrint('[MITA_SYNC][$domain] FAILED: no sync handler registered');
        return;
      }
      final stopwatch = Stopwatch()..start();
      debugPrint('[MITA_SYNC][$domain] START');
      try {
        await task();
        debugPrint('[MITA_SYNC][$domain] SUCCESS durationMs=${stopwatch.elapsedMilliseconds}');
      } catch (error, stackTrace) {
        failed = true;
        failedDomains.add(domain);
        failureDetails.add('$domain: $error');
        debugPrint('[MITA_SYNC][$domain] FAILED durationMs=${stopwatch.elapsedMilliseconds}');
        MitaErrorReporter.report('central_sync_${domain.toLowerCase()}', stackTrace);
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser?.id;
      if (userId == null) throw StateError('authentication_required');
      final claim = await client.rpc(
        'claim_account_installation',
        params: {'p_transfer': false},
      );
      final claimPayload = claim is Map ? Map<String, dynamic>.from(claim) : <String, dynamic>{};
      if (claimPayload['status'] != 'active') {
        lastError = 'این حساب روی دستگاه دیگری فعال است؛ ابتدا انتقال حساب را انجام دهید.';
        notifyListeners();
        return false;
      }
      debugPrint('[MITA_SYNC][CENTRAL] START; authenticated=true; domains=purchases,notifications,favorites');
      await runTask('PURCHASES', () async {
        final orders = await _ordersCacheService.refreshAndMerge();
        debugPrint('[MITA_SYNC][PURCHASES] local cache updated; orders=${orders.length}');
      });
      await runTask('NOTIFICATIONS', _syncNotificationsOnly);
      await runTask('FAVORITES', () => _syncFavoritesOnly(rethrowOnFailure: true));

      if (failed) {
        lastError = 'همگام‌سازی ناموفق بود: ${failureDetails.join(' | ')}';
        debugPrint('[MITA_SYNC][CENTRAL] finished with failures: ${failedDomains.join(', ')}');
      } else {
        await _refreshPendingCount();
        if (pendingChangesCount > 0) {
          failed = true;
          lastError =
              'همگام‌سازی کامل نشد؛ $pendingChangesCount تغییر در انتظار ارسال باقی مانده است.';
          debugPrint('[MITA_SYNC][CENTRAL] incomplete; pending=$pendingChangesCount');
        } else {
          await client.rpc('mark_account_installation_synced');
          final now = DateTime.now();
          lastSuccessfulSync = now;
          await _storage.setString(_lastSuccessKey, now.toUtc().toIso8601String());
          succeeded = true;
          debugPrint('[MITA_SYNC][CENTRAL] all domains completed successfully at ${now.toIso8601String()}');
        }
      }
    } finally {
      await _refreshPendingCount();
      if (succeeded && pendingChangesCount > 0) {
        succeeded = false;
        lastError =
            'پس از همگام‌سازی تغییر جدیدی ثبت شد؛ $pendingChangesCount مورد هنوز در انتظار ارسال است.';
      }
      debugPrint('[MITA_SYNC][CENTRAL] final state; pending=$pendingChangesCount, lastError=${lastError ?? 'none'}');
      isSyncing = false;
      notifyListeners();
    }
    return succeeded;
  }

  Future<void> resetAfterLogout() async {
    lastSuccessfulSync = null;
    lastError = null;
    await _storage.remove(_lastSuccessKey);
    await _refreshPendingCount();
    notifyListeners();
  }

  Future<void> _refreshPendingCount() async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      var favoriteCount = 0;
      var notificationPending = false;

      if (userId != null) {
        notificationPending = _storage.getBool(
              '${StorageKeys.notificationsSyncPending}::user_$userId',
            ) ??
            false;

        final favoriteRaw =
            _storage.getString('favorites_pending_ops_v1::user_$userId');
        if (favoriteRaw != null && favoriteRaw.isNotEmpty) {
          try {
            final decoded = jsonDecode(favoriteRaw);
            if (decoded is List) favoriteCount = decoded.length;
          } catch (_) {
            // Keep malformed queues visible as pending instead of hiding them.
            favoriteCount = 1;
          }
        }
      }

      pendingFavoritesCount = favoriteCount;
      notificationsSyncPending = notificationPending;
      pendingChangesCount = favoriteCount + (notificationPending ? 1 : 0);
    } catch (_) {
      // Status counters must never block synchronization or local UI.
    }
  }
}
