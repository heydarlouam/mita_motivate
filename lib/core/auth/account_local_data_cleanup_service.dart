import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/core/storage/mita_database.dart';
import 'package:mita_motivate/core/sync/central_sync_service.dart';

/// Removes only the signed-in account's device-local data after a full sync.
/// Guest data, global catalog caches, and other account namespaces are retained.
class AccountLocalDataCleanupService {
  AccountLocalDataCleanupService({
    required AppStorage storage,
    required MitaDatabase database,
    required CentralSyncService centralSync,
  })  : _storage = storage,
        _database = database,
        _centralSync = centralSync;

  final AppStorage _storage;
  final MitaDatabase _database;
  final CentralSyncService _centralSync;

  Future<void> clearUserData(String userId) async {
    if (_centralSync.isSyncing) {
      throw StateError('همگام‌سازی هنوز در حال اجراست.');
    }

    await _centralSync.refreshStatus();
    if (_centralSync.pendingChangesCount > 0) {
      throw StateError(
        'هنوز تغییرات همگام‌نشده‌ای وجود دارد. ابتدا دوباره همگام‌سازی کن.',
      );
    }

    // Drift deletion is transactional. Do it before removing preference
    // snapshots so a database failure does not leave a half-cleared account.
    await _database.clearAccountData(userId);

    final accountScope = 'user_$userId';
    final keys = <String>[
      // Favorites snapshot and queued operations.
      '${StorageKeys.favoritesItemIds}::$accountScope',
      'favorites_item_snapshots_v1::$userId',
      'favorites_pending_ops_v1::$accountScope',

      // Account-local personalization settings.
      '$accountScope::${StorageKeys.themeMode}',
      '$accountScope::${StorageKeys.textScale}',
      '$accountScope::${StorageKeys.fontFamily}',
      '$accountScope::${StorageKeys.motionSlowdown}',
      '$accountScope::${StorageKeys.colorPalette}',
      '$accountScope::${StorageKeys.customPaletteColor}',
      '$accountScope::${StorageKeys.customPaletteTarget}',
      '$accountScope::${StorageKeys.sectionColors}',

      // Notification schedule definitions, local selections, and sync marker.
      '$accountScope::notif_configs_v1',
      '$accountScope::notif_rules_v1',
      '$accountScope::notif_item_texts_v1',
      '$accountScope::notif_onboarding_seen_v1',
      '${StorageKeys.notificationsSyncPending}::$accountScope',

      // Account-local Growth goal and device-only playback progress.
      '${StorageKeys.dailyGoal}::$accountScope',
      '${StorageKeys.dailyGoalSyncPending}::$accountScope',
      '${StorageKeys.playbackCache}::$accountScope',
      'activity_playback_sync_pending_v1::$accountScope',
      'activity_playback_pending_items_v1::$accountScope',
    ];

    for (final key in keys) {
      await _storage.remove(key);
    }
  }
}
