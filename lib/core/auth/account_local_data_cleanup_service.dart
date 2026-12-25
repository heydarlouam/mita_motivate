import 'dart:convert';

import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mita_motivate/core/storage/mita_database.dart';
import 'package:mita_motivate/core/sync/central_sync_service.dart';

/// Removes only the signed-in account's device-local data after a full sync.
/// Guest data, global catalog caches, and other account namespaces are retained.
class AccountLocalDataCleanupService {
  AccountLocalDataCleanupService({
    required AppStorage storage,
    required MitaDatabase database,
    required CentralSyncService centralSync,
    required EngagementRepository engagementRepository,
  })  : _storage = storage,
        _database = database,
        _centralSync = centralSync,
        _engagementRepository = engagementRepository;

  final AppStorage _storage;
  final MitaDatabase _database;
  final CentralSyncService _centralSync;
  final EngagementRepository _engagementRepository;

  Future<void> clearUserData(String userId) async {
    if (Supabase.instance.client.auth.currentUser?.id != userId) {
      throw StateError('حساب کاربری تغییر کرده است. دوباره وارد شو.');
    }
    if (_centralSync.isSyncing) {
      throw StateError('همگام‌سازی هنوز در حال اجراست.');
    }

    await _centralSync.refreshStatus();
    if (_centralSync.pendingChangesCount > 0) {
      throw StateError(
        'هنوز تغییرات همگام‌نشده‌ای وجود دارد. ابتدا دوباره همگام‌سازی کن.',
      );
    }

    // Re-read the local journal and dirty markers directly. A status refresh
    // must never fail open and permit deletion of unsynced account data.
    if (await _engagementRepository.pendingSyncableEventCount() > 0) {
      throw StateError(
        'رویدادهای جدیدی هنوز همگام نشده‌اند. دوباره همگام‌سازی کن.',
      );
    }
    final favoriteQueue =
        _storage.getString('favorites_pending_ops_v1::user_$userId');
    if (favoriteQueue != null && favoriteQueue.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(favoriteQueue);
        if (decoded is! List || decoded.isNotEmpty) {
          throw StateError('علاقه‌مندی‌های در انتظار همگام‌سازی وجود دارند.');
        }
      } on FormatException {
        throw StateError('صف همگام‌سازی علاقه‌مندی‌ها قابل بررسی نیست.');
      }
    }
    if (_storage.getBool(
          '${StorageKeys.notificationsSyncPending}::user_$userId',
        ) ??
        false) {
      throw StateError('تنظیمات اعلان‌ها هنوز همگام نشده‌اند.');
    }
    if (_storage.getBool(
          '${StorageKeys.dailyGoalSyncPending}::user_$userId',
        ) ??
        false) {
      throw StateError('هدف روزانه هنوز همگام نشده است.');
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
