import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/core/catalog/catalog_cache_service.dart';
import 'package:mita_motivate/core/settings/favorites_local_datasource.dart';
import 'package:mita_motivate/core/sync/central_sync_service.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/models/mantra_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/music_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/quote_item_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FavoritesProvider extends ChangeNotifier {
  late final FavoritesLocalDataSource _local;

  final SupabaseClient _client = Supabase.instance.client;
  final AppStorage _storage = locator<AppStorage>();
  late final StreamSubscription<AuthState> _authSubscription;

  bool isLoading = false;
  String? error;
  bool _syncingAccount = false;

  final Set<String> _ids = <String>{};
  final Map<String, ItemEntity> _cache = <String, ItemEntity>{};

  FavoritesProvider() {
    _local = FavoritesLocalDataSource(locator.get<AppStorage>());
    locator<CentralSyncService>().registerFavoritesSync(
      () => _syncForCurrentAccount(notifyState: false),
    );
    // Authentication changes only switch the local favorites namespace.
    // Cloud transfer and restoration are available exclusively through Sync Now.
    _authSubscription = _client.auth.onAuthStateChange.listen((_) {
      unawaited(_loadLocalFavoritesForCurrentAccount());
    });
    unawaited(_init());
  }

  bool isFavorite(String itemId) => _ids.contains(itemId);

  /// Reloads the active local namespace after an account transition.
  Future<void> refreshLocalForCurrentAccount() =>
      _loadLocalFavoritesForCurrentAccount();

  List<ItemEntity> get items => _ids
      .map((id) => _cache[id])
      .whereType<ItemEntity>()
      .toList(growable: false);

  Future<void> _init() async {
    await _loadLocalFavoritesForCurrentAccount();
  }

  Future<void> _loadLocalFavoritesForCurrentAccount() async {
    final user = _client.auth.currentUser;
    final accountCacheKey = user == null ? null : _favoritesCacheKey(user.id);
    final List<String> ids;
    if (accountCacheKey == null || _storage.getString(accountCacheKey) == null) {
      ids = await _local.loadIds();
    } else {
      ids = _storage.getStringList(accountCacheKey);
    }
    _ids
      ..clear()
      ..addAll(ids);
    _cache.clear();
    await _hydrateMissing();
    notifyListeners();
  }

  Future<void> _syncForCurrentAccount({bool notifyState = true}) async {
    if (_syncingAccount) {
      debugPrint('[MITA_SYNC][FAVORITES] skipped: another favorites sync is running');
      return;
    }
    debugPrint('[MITA_SYNC][FAVORITES] begin');
    _syncingAccount = true;
    try {
      if (notifyState) {
        isLoading = true;
        error = null;
        notifyListeners();
      }

      final user = _client.auth.currentUser;
      if (user == null) {
        debugPrint('[MITA_SYNC][FAVORITES] skipped: no authenticated user');
        await _loadLocalFavoritesForCurrentAccount();
        return;
      }

      // Restore this account's local snapshot immediately. Any queued edits
      // are replayed before pulling the authoritative cloud snapshot.
      final accountCacheKey = _favoritesCacheKey(user.id);
      if (_storage.getString(accountCacheKey) != null) {
        _ids
          ..clear()
          ..addAll(_storage.getStringList(accountCacheKey));
        await _hydrateMissing();
      }
      debugPrint('[MITA_SYNC][FAVORITES] replaying pending local operations');
      await _syncPendingFavoriteOps(user.id);
      debugPrint('[MITA_SYNC][FAVORITES] pending operations replayed');

      // Merge the current local snapshot into the cloud before pulling it.
      // This preserves favorites already on this device as well as favorites
      // that exist only in the account's Supabase row.
      final localIdsToMerge = _ids.toSet();
      final unmatchedLocalIds = <String>{};
      if (localIdsToMerge.isNotEmpty) {
        final localRows = await _client
            .from('content_items')
            .select('id, legacy_key')
            .inFilter('legacy_key', localIdsToMerge.toList());
        final mappedLocalRows = (localRows as List)
            .whereType<Map<String, dynamic>>()
            .toList(growable: false);
        final mappedLocalIds = mappedLocalRows
            .map((row) => row['id'].toString())
            .toList(growable: false);
        final mappedLegacyKeys = mappedLocalRows
            .map((row) => row['legacy_key']?.toString())
            .whereType<String>()
            .toSet();
        unmatchedLocalIds.addAll(localIdsToMerge.difference(mappedLegacyKeys));
        if (mappedLocalIds.isNotEmpty) {
          await _client.rpc(
            'merge_favorites',
            params: {'p_content_item_ids': mappedLocalIds},
          );
        }
      }

      // Merge guest favorites into the signed-in account once. Keep any
      // guest IDs that cannot yet be mapped so an incomplete catalog lookup
      // never silently destroys local favorites.
      final guestIds = await _local.loadIds();
      final matchedGuestIds = <String>{};
      if (guestIds.isNotEmpty) {
        final contentRows = await _client
            .from('content_items')
            .select('id, legacy_key')
            .inFilter('legacy_key', guestIds);
        final mappedRows = (contentRows as List)
            .whereType<Map<String, dynamic>>()
            .toList(growable: false);
        for (final row in mappedRows) {
          final legacyKey = row['legacy_key']?.toString();
          if (legacyKey != null && guestIds.contains(legacyKey)) {
            matchedGuestIds.add(legacyKey);
          }
        }
        final mappedContentIds = mappedRows
            .map((row) => row['id'].toString())
            .toList(growable: false);
        if (mappedContentIds.isNotEmpty) {
          await _client.rpc(
            'merge_favorites',
            params: {'p_content_item_ids': mappedContentIds},
          );
        }
      }

      debugPrint('[MITA_SYNC][FAVORITES] fetching cloud favorites...');
      final favoriteRow = await _client
          .from('favorites')
          .select('content_item_ids')
          .eq('user_id', user.id)
          .maybeSingle();
      final contentIds = ((favoriteRow?['content_item_ids'] as List?) ?? const [])
          .map((id) => id.toString())
          .toList(growable: false);
      debugPrint('[MITA_SYNC][FAVORITES] cloud favorite rows=${contentIds.length}');

      final nextIds = <String>{};
      if (contentIds.isNotEmpty) {
        final contentRows = await _client
            .from('content_items')
            .select('id, legacy_key')
            .inFilter('id', contentIds);
        for (final row in contentRows as List) {
          final legacyKey = row['legacy_key']?.toString();
          if (legacyKey != null && legacyKey.isNotEmpty) {
            nextIds.add(legacyKey);
          }
        }
      }

      // Preserve local IDs that could not yet be mapped to content_items.
      // They remain on-device and can be retried after the catalog is repaired.
      nextIds.addAll(unmatchedLocalIds);
      debugPrint('[MITA_SYNC][FAVORITES] cloud favorites mapped; count=${nextIds.length}');
      _ids
        ..clear()
        ..addAll(nextIds);
      await _storage.setStringList(accountCacheKey, _ids.toList());
      await _mergeGuestItemSnapshots(user.id, matchedGuestIds);
      await _hydrateMissing();

      // Resolve cloud favorite IDs into renderable catalog models.
      final missingFavoriteIds = _ids
          .where((id) => !_cache.containsKey(id))
          .toList(growable: false);
      if (missingFavoriteIds.isNotEmpty) {
        try {
          final hydratedItems = await locator<CatalogCacheService>()
              .fetchItemsByLegacyKeys(missingFavoriteIds);
          for (final item in hydratedItems) {
            _cache[item.id] = item;
          }
          await _saveItemSnapshots(user.id);
          debugPrint(
            '[MITA_SYNC][FAVORITES] item details hydrated=${hydratedItems.length}/${missingFavoriteIds.length}',
          );
        } catch (hydrateError, hydrateStack) {
          debugPrint('[MITA_SYNC][FAVORITES] item detail hydration failed: $hydrateError');
          debugPrintStack(stackTrace: hydrateStack);
        }
      }

      // Remove only the guest rows that were confirmed as mapped and merged.
      // Unmatched rows and their snapshots remain local for a later retry.
      final unmatchedGuestIds = guestIds
          .where((id) => !matchedGuestIds.contains(id))
          .toList(growable: false);
      if (unmatchedGuestIds.isEmpty) {
        await _local.clear();
        await _storage.remove(_itemSnapshotsKey(null));
      } else {
        await _local.saveIds(unmatchedGuestIds);
        await _retainGuestItemSnapshots(unmatchedGuestIds.toSet());
      }
    } catch (e, stackTrace) {
      debugPrint('[MITA_SYNC][FAVORITES] FAILED: $e');
      debugPrintStack(stackTrace: stackTrace);
      error = 'همگام‌سازی علاقه‌مندی‌ها انجام نشد: $e';
      rethrow;
    } finally {
      _syncingAccount = false;
      if (notifyState) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<String?> _contentUuidFor(String itemId) async {
    // Current app snapshots use legacy_key as ItemEntity.id. Resolve that
    // stable key first, then accept a database UUID from older snapshots.
    final legacyRow = await _client
        .from('content_items')
        .select('id')
        .eq('legacy_key', itemId)
        .maybeSingle();
    final legacyUuid = legacyRow?['id']?.toString();
    if (legacyUuid != null && legacyUuid.isNotEmpty) return legacyUuid;

    // A queued operation may have been created by an older build that stored
    // content_items.id instead of legacy_key. Avoid sending arbitrary legacy
    // strings (such as q2) into a UUID column comparison.
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}

  Future<void> toggle(ItemEntity item) async {
    await _guard(() async {
      final wasFavorite = _ids.contains(item.id);
      final user = _client.auth.currentUser;
      if (user == null) {
        if (_ids.contains(item.id)) {
          _ids.remove(item.id);
          _cache.remove(item.id);
        } else {
          _ids.add(item.id);
          _cache[item.id] = item;
        }
        await _local.saveIds(_ids.toList());
        await _saveItemSnapshots(null);
        await locator<EngagementRepository>().record(
          itemId: item.id,
          eventType: wasFavorite ? 'item_unfavorited' : 'item_favorited',
          source: 'app',
          metadata: {'item_title': item.title},
        );
        return;
      }

      final nextFavorite = !wasFavorite;
      if (nextFavorite) {
        _ids.add(item.id);
        _cache[item.id] = item;
      } else {
        _ids.remove(item.id);
        _cache.remove(item.id);
      }
      // Queue the cloud operation before writing the visible snapshot. If the
      // process is killed between writes, Central Sync can still replay it.
      await _queueFavoriteOperation(user.id, item.id, nextFavorite);
      await _storage.setStringList(_favoritesCacheKey(user.id), _ids.toList());
      await _saveItemSnapshots(user.id);
      await locator<EngagementRepository>().record(
        itemId: item.id,
        eventType: wasFavorite ? 'item_unfavorited' : 'item_favorited',
        source: 'app',
        metadata: {'item_title': item.title},
      );
    });
  }

  Future<void> remove(String itemId) async {
    await _guard(() async {
      final wasFavorite = _ids.contains(itemId);
      final itemTitle = _cache[itemId]?.title;
      final user = _client.auth.currentUser;
      if (user == null) {
        if (!_ids.contains(itemId)) return;
        _ids.remove(itemId);
        _cache.remove(itemId);
        await _local.saveIds(_ids.toList());
        await _saveItemSnapshots(null);
        if (wasFavorite) {
          await locator<EngagementRepository>().record(
            itemId: itemId,
            eventType: 'item_unfavorited',
            source: 'app',
            metadata: {
              'item_title': ?itemTitle,
            },
          );
        }
        return;
      }

      _ids.remove(itemId);
      _cache.remove(itemId);
      if (wasFavorite) {
        await _queueFavoriteOperation(user.id, itemId, false);
      }
      await _storage.setStringList(_favoritesCacheKey(user.id), _ids.toList());
      await _saveItemSnapshots(user.id);
      if (wasFavorite) {
        await locator<EngagementRepository>().record(
          itemId: itemId,
          eventType: 'item_unfavorited',
          source: 'app',
          metadata: {
            'item_title': ?itemTitle,
          },
        );
      }
    });
  }

  Future<void> clear() async {
    await _guard(() async {
      final removedIds = _ids.toList(growable: false);
      final removedTitles = {
        for (final id in removedIds)
          if (_cache[id]?.title != null) id: _cache[id]!.title,
      };
      final user = _client.auth.currentUser;
      if (user == null) {
        await _local.clear();
        await _storage.remove(_itemSnapshotsKey(null));
      } else {
        for (final itemId in removedIds) {
          await _queueFavoriteOperation(user.id, itemId, false);
        }
        _ids.clear();
        _cache.clear();
        await _storage.setStringList(_favoritesCacheKey(user.id), const []);
        await _storage.remove(_itemSnapshotsKey(user.id));
      }
      if (user == null) {
        _ids.clear();
        _cache.clear();
      }
      for (final itemId in removedIds) {
        await locator<EngagementRepository>().record(
          itemId: itemId,
          eventType: 'item_unfavorited',
          source: 'app',
          metadata: {
            if (removedTitles[itemId] != null) 'item_title': removedTitles[itemId],
          },
        );
      }
    });
  }

  String _favoritesCacheKey(String userId) =>
      '${StorageKeys.favoritesItemIds}::user_$userId';

  String _favoritesPendingKey(String userId) =>
      'favorites_pending_ops_v1::user_$userId';

  Future<void> _queueFavoriteOperation(
    String userId,
    String itemId,
    bool favorite,
  ) async {
    final key = _favoritesPendingKey(userId);
    final raw = _storage.getString(key);
    List<Map<String, dynamic>> operations = [];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          operations = decoded.whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList();
        }
      } catch (_) {}
    }
    operations.add({
      'item_id': itemId,
      'favorite': favorite,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    await _storage.setString(key, jsonEncode(operations));
  }

  Future<void> _syncPendingFavoriteOps(String userId) async {
    if (_client.auth.currentUser?.id != userId) return;
    final key = _favoritesPendingKey(userId);
    final raw = _storage.getString(key);
    if (raw == null || raw.isEmpty) return;
    List<Map<String, dynamic>> operations;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw const FormatException('Pending favorites queue is not a JSON list');
      }
      operations = decoded.whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    } catch (error, stackTrace) {
      debugPrint('[MITA_SYNC][FAVORITES] invalid pending queue: $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }

    debugPrint('[MITA_SYNC][FAVORITES] pending operations=${operations.length}');
    final unresolved = <Map<String, dynamic>>[];
    for (var index = 0; index < operations.length; index++) {
      if (_client.auth.currentUser?.id != userId) return;
      final operation = operations[index];
      final itemId = operation['item_id']?.toString() ?? '';
      final favorite = operation['favorite'] == true;
      if (itemId.isEmpty) {
        debugPrint('[MITA_SYNC][FAVORITES] discarded malformed operation with empty item_id');
        continue;
      }

      String? contentUuid;
      try {
        contentUuid = await _contentUuidFor(itemId);
      } catch (error, stackTrace) {
        // Preserve this operation and all later operations if lookup itself
        // failed (for example, a temporary network or PostgREST error).
        unresolved
          ..add(operation)
          ..addAll(operations.skip(index + 1));
        await _storage.setString(key, jsonEncode(unresolved));
        debugPrint('[MITA_SYNC][FAVORITES] lookup failed; itemId=$itemId, error=$error');
        debugPrintStack(stackTrace: stackTrace);
        rethrow;
      }

      if (contentUuid == null || contentUuid.isEmpty) {
        // A stale/unknown legacy key must not block valid operations behind it.
        // Keep it on-device so a later catalog repair can retry it.
        unresolved.add(operation);
        debugPrint('[MITA_SYNC][FAVORITES] unresolved item retained; itemId=$itemId');
        continue;
      }

      try {
        await _client.rpc(
          'set_favorite',
          params: {
            'p_content_item_id': contentUuid,
            'p_favorite': favorite,
          },
        );
        debugPrint('[MITA_SYNC][FAVORITES] operation applied; itemId=$itemId');
      } catch (error, stackTrace) {
        unresolved
          ..add(operation)
          ..addAll(operations.skip(index + 1));
        await _storage.setString(key, jsonEncode(unresolved));
        debugPrint('[MITA_SYNC][FAVORITES] operation failed; itemId=$itemId, favorite=$favorite, error=$error');
        debugPrintStack(stackTrace: stackTrace);
        rethrow;
      }
    }

    if (unresolved.isEmpty) {
      await _storage.remove(key);
      debugPrint('[MITA_SYNC][FAVORITES] pending queue cleared');
    } else {
      await _storage.setString(key, jsonEncode(unresolved));
      debugPrint('[MITA_SYNC][FAVORITES] completed with unresolved operations=${unresolved.length}; retained locally');
    }
  }

  String _itemSnapshotsKey(String? userId) =>
      'favorites_item_snapshots_v1::${userId ?? 'guest'}';

  Future<void> _saveItemSnapshots(String? userId) async {
    final snapshots = <Map<String, dynamic>>[];
    for (final id in _ids) {
      final item = _cache[id];
      if (item == null) continue;
      snapshots.add({
        'id': item.id,
        'contentItemId': item.contentItemId,
        'contentType': item.contentType,
        'title': item.title,
        'content': item.content,
        'description': item.description,
        'categoryId': item.categoryId,
        'subcategoryId': item.subcategoryId,
        'categoryUuid': item.categoryUuid,
        'subcategoryUuid': item.subcategoryUuid,
        'iconKey': item.iconKey,
        'language': item.language,
        'accessLevel': item.accessLevel,
        'displayOrder': item.displayOrder,
        'publishedAt': item.publishedAt,
        'createdAt': item.createdAt,
        'updatedAt': item.updatedAt,
        'isPublished': item.isPublished,
        if (item is MusicItemModel) ...{
          'durationSec': item.durationSec,
          'audioBucketId': item.audioBucketId,
          'audioObjectPath': item.audioObjectPath,
          'audioAssetId': item.audioAssetId,
          'audioMimeType': item.audioMimeType,
          'audioFileSizeBytes': item.audioFileSizeBytes,
          'audioChecksum': item.audioChecksum,
          'audioIsDownloadable': item.audioIsDownloadable,
          'audioCreatedAt': item.audioCreatedAt,
        },
        'type': item is MusicItemModel
            ? 'music'
            : item is MantraItemModel
                ? 'mantra'
                : 'quote',
      });
    }
    await _storage.setString(_itemSnapshotsKey(userId), jsonEncode(snapshots));
  }

  Future<void> _mergeGuestItemSnapshots(
    String userId,
    Set<String> mergedGuestIds,
  ) async {
    if (mergedGuestIds.isEmpty) return;
    final guestRaw = _storage.getString(_itemSnapshotsKey(null));
    if (guestRaw == null || guestRaw.isEmpty) return;

    try {
      final accountSnapshots = <String, Map<String, dynamic>>{};
      final accountRaw = _storage.getString(_itemSnapshotsKey(userId));
      if (accountRaw != null && accountRaw.isNotEmpty) {
        final decodedAccount = jsonDecode(accountRaw);
        if (decodedAccount is List) {
          for (final value in decodedAccount.whereType<Map>()) {
            final row = Map<String, dynamic>.from(value);
            final id = row['id']?.toString();
            if (id != null && id.isNotEmpty) accountSnapshots[id] = row;
          }
        }
      }

      final decodedGuest = jsonDecode(guestRaw);
      if (decodedGuest is! List) return;
      for (final value in decodedGuest.whereType<Map>()) {
        final row = Map<String, dynamic>.from(value);
        final id = row['id']?.toString();
        if (id != null && mergedGuestIds.contains(id)) {
          // Existing account snapshots take precedence over guest snapshots.
          accountSnapshots.putIfAbsent(id, () => row);
        }
      }
      await _storage.setString(
        _itemSnapshotsKey(userId),
        jsonEncode(accountSnapshots.values.toList()),
      );
    } catch (error) {
      debugPrint('[MITA_SYNC][FAVORITES] guest snapshot merge failed: $error');
      rethrow;
    }
  }

  Future<void> _retainGuestItemSnapshots(Set<String> remainingGuestIds) async {
    final key = _itemSnapshotsKey(null);
    final raw = _storage.getString(key);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final remaining = decoded.whereType<Map>().where((value) {
        return remainingGuestIds.contains(value['id']?.toString());
      }).toList(growable: false);
      if (remaining.isEmpty) {
        await _storage.remove(key);
      } else {
        await _storage.setString(key, jsonEncode(remaining));
      }
    } catch (error) {
      debugPrint('[MITA_SYNC][FAVORITES] guest snapshot filtering failed: $error');
      rethrow;
    }
  }

  Future<void> _hydrateMissing() async {
    // Local-only: opening Favorites never contacts Supabase or requests URLs.
    final raw = _storage.getString(_itemSnapshotsKey(
      _client.auth.currentUser?.id,
    ));
    if (raw == null || raw.isEmpty) return;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final value in decoded.whereType<Map>()) {
        final row = Map<String, dynamic>.from(value);
        final id = row['id']?.toString();
        if (id == null || !_ids.contains(id) || _cache.containsKey(id)) {
          continue;
        }

        final type = row['type']?.toString();
        final contentType = row['contentType']?.toString() ??
            (type == 'music' ? 'audio' : type ?? 'quote');
        final common = {
          'id': id,
          'contentItemId': row['contentItemId']?.toString(),
          'contentType': contentType,
          'title': row['title']?.toString() ?? '',
          'content': row['content']?.toString() ?? '',
          'description': row['description']?.toString(),
          'categoryId': row['categoryId']?.toString() ?? '',
          'subcategoryId': row['subcategoryId']?.toString() ?? '',
          'categoryUuid': row['categoryUuid']?.toString(),
          'subcategoryUuid': row['subcategoryUuid']?.toString(),
          'iconKey': row['iconKey']?.toString(),
          'language': row['language']?.toString() ?? 'fa',
          'accessLevel': row['accessLevel']?.toString() ?? 'free',
          'displayOrder': (row['displayOrder'] as num?)?.toInt() ?? 0,
          'publishedAt': row['publishedAt']?.toString(),
          'createdAt': row['createdAt']?.toString(),
          'updatedAt': row['updatedAt']?.toString(),
          'isPublished': row['isPublished'] as bool? ?? true,
        };

        if (type == 'music' || contentType == 'audio') {
          _cache[id] = MusicItemModel(
            id: id,
            title: common['title'] as String,
            content: common['content'] as String,
            description: common['description'] as String?,
            categoryId: common['categoryId'] as String,
            subcategoryId: common['subcategoryId'] as String,
            categoryUuid: common['categoryUuid'] as String?,
            subcategoryUuid: common['subcategoryUuid'] as String?,
            iconKey: common['iconKey'] as String?,
            language: common['language'] as String,
            accessLevel: common['accessLevel'] as String,
            contentItemId: common['contentItemId'] as String?,
            contentType: contentType,
            displayOrder: common['displayOrder'] as int,
            publishedAt: common['publishedAt'] as String?,
            createdAt: common['createdAt'] as String?,
            updatedAt: common['updatedAt'] as String?,
            isPublished: common['isPublished'] as bool,
            durationSec: (row['durationSec'] as num?)?.toInt(),
            audioBucketId: row['audioBucketId']?.toString(),
            audioObjectPath: row['audioObjectPath']?.toString(),
            audioAssetId: row['audioAssetId']?.toString(),
            audioMimeType: row['audioMimeType']?.toString(),
            audioFileSizeBytes: (row['audioFileSizeBytes'] as num?)?.toInt(),
            audioChecksum: row['audioChecksum']?.toString(),
            audioIsDownloadable: row['audioIsDownloadable'] as bool?,
            audioCreatedAt: row['audioCreatedAt']?.toString(),
          );
        } else if (type == 'mantra' || contentType == 'mantra') {
          _cache[id] = MantraItemModel(
            id: id,
            title: common['title'] as String,
            content: common['content'] as String,
            description: common['description'] as String?,
            categoryId: common['categoryId'] as String,
            subcategoryId: common['subcategoryId'] as String,
            categoryUuid: common['categoryUuid'] as String?,
            subcategoryUuid: common['subcategoryUuid'] as String?,
            iconKey: common['iconKey'] as String?,
            language: common['language'] as String,
            accessLevel: common['accessLevel'] as String,
            contentItemId: common['contentItemId'] as String?,
            contentType: contentType,
            displayOrder: common['displayOrder'] as int,
            publishedAt: common['publishedAt'] as String?,
            createdAt: common['createdAt'] as String?,
            updatedAt: common['updatedAt'] as String?,
            isPublished: common['isPublished'] as bool,
          );
        } else {
          // Unknown future content types retain their Supabase contentType
          // while using the generic text-item presentation model.
          _cache[id] = QuoteItemModel(
            id: id,
            title: common['title'] as String,
            content: common['content'] as String,
            description: common['description'] as String?,
            categoryId: common['categoryId'] as String,
            subcategoryId: common['subcategoryId'] as String,
            categoryUuid: common['categoryUuid'] as String?,
            subcategoryUuid: common['subcategoryUuid'] as String?,
            iconKey: common['iconKey'] as String?,
            language: common['language'] as String,
            accessLevel: common['accessLevel'] as String,
            contentItemId: common['contentItemId'] as String?,
            contentType: contentType,
            displayOrder: common['displayOrder'] as int,
            publishedAt: common['publishedAt'] as String?,
            createdAt: common['createdAt'] as String?,
            updatedAt: common['updatedAt'] as String?,
            isPublished: common['isPublished'] as bool,
          );
        }
      }
    } catch (e) {
      debugPrint('[MITA_FAVORITES][LOCAL] item snapshot restore failed: $e');
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      await action();
    } catch (_) {
      error = 'عملیات علاقه‌مندی‌ها انجام نشد. اتصال اینترنت را بررسی کنید.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }
}
,
    ).hasMatch(itemId);
    if (!isUuid) return null;

    final uuidRow = await _client
        .from('content_items')
        .select('id')
        .eq('id', itemId)
        .maybeSingle();
    return uuidRow?['id']?.toString();
  }

  Future<void> toggle(ItemEntity item) async {
    await _guard(() async {
      final wasFavorite = _ids.contains(item.id);
      final user = _client.auth.currentUser;
      if (user == null) {
        if (_ids.contains(item.id)) {
          _ids.remove(item.id);
          _cache.remove(item.id);
        } else {
          _ids.add(item.id);
          _cache[item.id] = item;
        }
        await _local.saveIds(_ids.toList());
        await _saveItemSnapshots(null);
        await locator<EngagementRepository>().record(
          itemId: item.id,
          eventType: wasFavorite ? 'item_unfavorited' : 'item_favorited',
          source: 'app',
          metadata: {'item_title': item.title},
        );
        return;
      }

      final nextFavorite = !wasFavorite;
      if (nextFavorite) {
        _ids.add(item.id);
        _cache[item.id] = item;
      } else {
        _ids.remove(item.id);
        _cache.remove(item.id);
      }
      // Queue the cloud operation before writing the visible snapshot. If the
      // process is killed between writes, Central Sync can still replay it.
      await _queueFavoriteOperation(user.id, item.id, nextFavorite);
      await _storage.setStringList(_favoritesCacheKey(user.id), _ids.toList());
      await _saveItemSnapshots(user.id);
      await locator<EngagementRepository>().record(
        itemId: item.id,
        eventType: wasFavorite ? 'item_unfavorited' : 'item_favorited',
        source: 'app',
        metadata: {'item_title': item.title},
      );
    });
  }

  Future<void> remove(String itemId) async {
    await _guard(() async {
      final wasFavorite = _ids.contains(itemId);
      final itemTitle = _cache[itemId]?.title;
      final user = _client.auth.currentUser;
      if (user == null) {
        if (!_ids.contains(itemId)) return;
        _ids.remove(itemId);
        _cache.remove(itemId);
        await _local.saveIds(_ids.toList());
        await _saveItemSnapshots(null);
        if (wasFavorite) {
          await locator<EngagementRepository>().record(
            itemId: itemId,
            eventType: 'item_unfavorited',
            source: 'app',
            metadata: {
              'item_title': ?itemTitle,
            },
          );
        }
        return;
      }

      _ids.remove(itemId);
      _cache.remove(itemId);
      if (wasFavorite) {
        await _queueFavoriteOperation(user.id, itemId, false);
      }
      await _storage.setStringList(_favoritesCacheKey(user.id), _ids.toList());
      await _saveItemSnapshots(user.id);
      if (wasFavorite) {
        await locator<EngagementRepository>().record(
          itemId: itemId,
          eventType: 'item_unfavorited',
          source: 'app',
          metadata: {
            'item_title': ?itemTitle,
          },
        );
      }
    });
  }

  Future<void> clear() async {
    await _guard(() async {
      final removedIds = _ids.toList(growable: false);
      final removedTitles = {
        for (final id in removedIds)
          if (_cache[id]?.title != null) id: _cache[id]!.title,
      };
      final user = _client.auth.currentUser;
      if (user == null) {
        await _local.clear();
        await _storage.remove(_itemSnapshotsKey(null));
      } else {
        for (final itemId in removedIds) {
          await _queueFavoriteOperation(user.id, itemId, false);
        }
        _ids.clear();
        _cache.clear();
        await _storage.setStringList(_favoritesCacheKey(user.id), const []);
        await _storage.remove(_itemSnapshotsKey(user.id));
      }
      if (user == null) {
        _ids.clear();
        _cache.clear();
      }
      for (final itemId in removedIds) {
        await locator<EngagementRepository>().record(
          itemId: itemId,
          eventType: 'item_unfavorited',
          source: 'app',
          metadata: {
            if (removedTitles[itemId] != null) 'item_title': removedTitles[itemId],
          },
        );
      }
    });
  }

  String _favoritesCacheKey(String userId) =>
      '${StorageKeys.favoritesItemIds}::user_$userId';

  String _favoritesPendingKey(String userId) =>
      'favorites_pending_ops_v1::user_$userId';

  Future<void> _queueFavoriteOperation(
    String userId,
    String itemId,
    bool favorite,
  ) async {
    final key = _favoritesPendingKey(userId);
    final raw = _storage.getString(key);
    List<Map<String, dynamic>> operations = [];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          operations = decoded.whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList();
        }
      } catch (_) {}
    }
    operations.add({
      'item_id': itemId,
      'favorite': favorite,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    await _storage.setString(key, jsonEncode(operations));
  }

  Future<void> _syncPendingFavoriteOps(String userId) async {
    if (_client.auth.currentUser?.id != userId) return;
    final key = _favoritesPendingKey(userId);
    final raw = _storage.getString(key);
    if (raw == null || raw.isEmpty) return;
    List<Map<String, dynamic>> operations;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw const FormatException('Pending favorites queue is not a JSON list');
      }
      operations = decoded.whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    } catch (error, stackTrace) {
      debugPrint('[MITA_SYNC][FAVORITES] invalid pending queue: $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }

    debugPrint('[MITA_SYNC][FAVORITES] pending operations=${operations.length}');
    while (operations.isNotEmpty) {
      if (_client.auth.currentUser?.id != userId) return;
      final operation = operations.first;
      final itemId = operation['item_id']?.toString() ?? '';
      final favorite = operation['favorite'] == true;
      if (itemId.isEmpty) {
        operations.removeAt(0);
        await _storage.setString(key, jsonEncode(operations));
        continue;
      }
      try {
        final contentUuid = await _contentUuidFor(itemId);
        if (contentUuid == null) {
          throw StateError('No content_items row found for legacy_key=$itemId');
        }
        await _client.rpc(
          'set_favorite',
          params: {
            'p_content_item_id': contentUuid,
            'p_favorite': favorite,
          },
        );
        operations.removeAt(0);
        await _storage.setString(key, jsonEncode(operations));
      } catch (error, stackTrace) {
        debugPrint('[MITA_SYNC][FAVORITES] operation failed; itemId=$itemId, favorite=$favorite, error=$error');
        debugPrintStack(stackTrace: stackTrace);
        rethrow;
      }
    }
    await _storage.remove(key);
    debugPrint('[MITA_SYNC][FAVORITES] pending queue cleared');
  }

  String _itemSnapshotsKey(String? userId) =>
      'favorites_item_snapshots_v1::${userId ?? 'guest'}';

  Future<void> _saveItemSnapshots(String? userId) async {
    final snapshots = <Map<String, dynamic>>[];
    for (final id in _ids) {
      final item = _cache[id];
      if (item == null) continue;
      snapshots.add({
        'id': item.id,
        'contentItemId': item.contentItemId,
        'contentType': item.contentType,
        'title': item.title,
        'content': item.content,
        'description': item.description,
        'categoryId': item.categoryId,
        'subcategoryId': item.subcategoryId,
        'categoryUuid': item.categoryUuid,
        'subcategoryUuid': item.subcategoryUuid,
        'iconKey': item.iconKey,
        'language': item.language,
        'accessLevel': item.accessLevel,
        'displayOrder': item.displayOrder,
        'publishedAt': item.publishedAt,
        'createdAt': item.createdAt,
        'updatedAt': item.updatedAt,
        'isPublished': item.isPublished,
        if (item is MusicItemModel) ...{
          'durationSec': item.durationSec,
          'audioBucketId': item.audioBucketId,
          'audioObjectPath': item.audioObjectPath,
          'audioAssetId': item.audioAssetId,
          'audioMimeType': item.audioMimeType,
          'audioFileSizeBytes': item.audioFileSizeBytes,
          'audioChecksum': item.audioChecksum,
          'audioIsDownloadable': item.audioIsDownloadable,
          'audioCreatedAt': item.audioCreatedAt,
        },
        'type': item is MusicItemModel
            ? 'music'
            : item is MantraItemModel
                ? 'mantra'
                : 'quote',
      });
    }
    await _storage.setString(_itemSnapshotsKey(userId), jsonEncode(snapshots));
  }

  Future<void> _mergeGuestItemSnapshots(
    String userId,
    Set<String> mergedGuestIds,
  ) async {
    if (mergedGuestIds.isEmpty) return;
    final guestRaw = _storage.getString(_itemSnapshotsKey(null));
    if (guestRaw == null || guestRaw.isEmpty) return;

    try {
      final accountSnapshots = <String, Map<String, dynamic>>{};
      final accountRaw = _storage.getString(_itemSnapshotsKey(userId));
      if (accountRaw != null && accountRaw.isNotEmpty) {
        final decodedAccount = jsonDecode(accountRaw);
        if (decodedAccount is List) {
          for (final value in decodedAccount.whereType<Map>()) {
            final row = Map<String, dynamic>.from(value);
            final id = row['id']?.toString();
            if (id != null && id.isNotEmpty) accountSnapshots[id] = row;
          }
        }
      }

      final decodedGuest = jsonDecode(guestRaw);
      if (decodedGuest is! List) return;
      for (final value in decodedGuest.whereType<Map>()) {
        final row = Map<String, dynamic>.from(value);
        final id = row['id']?.toString();
        if (id != null && mergedGuestIds.contains(id)) {
          // Existing account snapshots take precedence over guest snapshots.
          accountSnapshots.putIfAbsent(id, () => row);
        }
      }
      await _storage.setString(
        _itemSnapshotsKey(userId),
        jsonEncode(accountSnapshots.values.toList()),
      );
    } catch (error) {
      debugPrint('[MITA_SYNC][FAVORITES] guest snapshot merge failed: $error');
      rethrow;
    }
  }

  Future<void> _retainGuestItemSnapshots(Set<String> remainingGuestIds) async {
    final key = _itemSnapshotsKey(null);
    final raw = _storage.getString(key);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final remaining = decoded.whereType<Map>().where((value) {
        return remainingGuestIds.contains(value['id']?.toString());
      }).toList(growable: false);
      if (remaining.isEmpty) {
        await _storage.remove(key);
      } else {
        await _storage.setString(key, jsonEncode(remaining));
      }
    } catch (error) {
      debugPrint('[MITA_SYNC][FAVORITES] guest snapshot filtering failed: $error');
      rethrow;
    }
  }

  Future<void> _hydrateMissing() async {
    // Local-only: opening Favorites never contacts Supabase or requests URLs.
    final raw = _storage.getString(_itemSnapshotsKey(
      _client.auth.currentUser?.id,
    ));
    if (raw == null || raw.isEmpty) return;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final value in decoded.whereType<Map>()) {
        final row = Map<String, dynamic>.from(value);
        final id = row['id']?.toString();
        if (id == null || !_ids.contains(id) || _cache.containsKey(id)) {
          continue;
        }

        final type = row['type']?.toString();
        final contentType = row['contentType']?.toString() ??
            (type == 'music' ? 'audio' : type ?? 'quote');
        final common = {
          'id': id,
          'contentItemId': row['contentItemId']?.toString(),
          'contentType': contentType,
          'title': row['title']?.toString() ?? '',
          'content': row['content']?.toString() ?? '',
          'description': row['description']?.toString(),
          'categoryId': row['categoryId']?.toString() ?? '',
          'subcategoryId': row['subcategoryId']?.toString() ?? '',
          'categoryUuid': row['categoryUuid']?.toString(),
          'subcategoryUuid': row['subcategoryUuid']?.toString(),
          'iconKey': row['iconKey']?.toString(),
          'language': row['language']?.toString() ?? 'fa',
          'accessLevel': row['accessLevel']?.toString() ?? 'free',
          'displayOrder': (row['displayOrder'] as num?)?.toInt() ?? 0,
          'publishedAt': row['publishedAt']?.toString(),
          'createdAt': row['createdAt']?.toString(),
          'updatedAt': row['updatedAt']?.toString(),
          'isPublished': row['isPublished'] as bool? ?? true,
        };

        if (type == 'music' || contentType == 'audio') {
          _cache[id] = MusicItemModel(
            id: id,
            title: common['title'] as String,
            content: common['content'] as String,
            description: common['description'] as String?,
            categoryId: common['categoryId'] as String,
            subcategoryId: common['subcategoryId'] as String,
            categoryUuid: common['categoryUuid'] as String?,
            subcategoryUuid: common['subcategoryUuid'] as String?,
            iconKey: common['iconKey'] as String?,
            language: common['language'] as String,
            accessLevel: common['accessLevel'] as String,
            contentItemId: common['contentItemId'] as String?,
            contentType: contentType,
            displayOrder: common['displayOrder'] as int,
            publishedAt: common['publishedAt'] as String?,
            createdAt: common['createdAt'] as String?,
            updatedAt: common['updatedAt'] as String?,
            isPublished: common['isPublished'] as bool,
            durationSec: (row['durationSec'] as num?)?.toInt(),
            audioBucketId: row['audioBucketId']?.toString(),
            audioObjectPath: row['audioObjectPath']?.toString(),
            audioAssetId: row['audioAssetId']?.toString(),
            audioMimeType: row['audioMimeType']?.toString(),
            audioFileSizeBytes: (row['audioFileSizeBytes'] as num?)?.toInt(),
            audioChecksum: row['audioChecksum']?.toString(),
            audioIsDownloadable: row['audioIsDownloadable'] as bool?,
            audioCreatedAt: row['audioCreatedAt']?.toString(),
          );
        } else if (type == 'mantra' || contentType == 'mantra') {
          _cache[id] = MantraItemModel(
            id: id,
            title: common['title'] as String,
            content: common['content'] as String,
            description: common['description'] as String?,
            categoryId: common['categoryId'] as String,
            subcategoryId: common['subcategoryId'] as String,
            categoryUuid: common['categoryUuid'] as String?,
            subcategoryUuid: common['subcategoryUuid'] as String?,
            iconKey: common['iconKey'] as String?,
            language: common['language'] as String,
            accessLevel: common['accessLevel'] as String,
            contentItemId: common['contentItemId'] as String?,
            contentType: contentType,
            displayOrder: common['displayOrder'] as int,
            publishedAt: common['publishedAt'] as String?,
            createdAt: common['createdAt'] as String?,
            updatedAt: common['updatedAt'] as String?,
            isPublished: common['isPublished'] as bool,
          );
        } else {
          // Unknown future content types retain their Supabase contentType
          // while using the generic text-item presentation model.
          _cache[id] = QuoteItemModel(
            id: id,
            title: common['title'] as String,
            content: common['content'] as String,
            description: common['description'] as String?,
            categoryId: common['categoryId'] as String,
            subcategoryId: common['subcategoryId'] as String,
            categoryUuid: common['categoryUuid'] as String?,
            subcategoryUuid: common['subcategoryUuid'] as String?,
            iconKey: common['iconKey'] as String?,
            language: common['language'] as String,
            accessLevel: common['accessLevel'] as String,
            contentItemId: common['contentItemId'] as String?,
            contentType: contentType,
            displayOrder: common['displayOrder'] as int,
            publishedAt: common['publishedAt'] as String?,
            createdAt: common['createdAt'] as String?,
            updatedAt: common['updatedAt'] as String?,
            isPublished: common['isPublished'] as bool,
          );
        }
      }
    } catch (e) {
      debugPrint('[MITA_FAVORITES][LOCAL] item snapshot restore failed: $e');
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      await action();
    } catch (_) {
      error = 'عملیات علاقه‌مندی‌ها انجام نشد. اتصال اینترنت را بررسی کنید.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }
}
