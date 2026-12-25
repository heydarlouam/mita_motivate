import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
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
        final rows = mappedRows
            .map((row) => {
                  'user_id': user.id,
                  'content_item_id': row['id'],
                })
            .toList();
        if (rows.isNotEmpty) {
          await _client
              .from('favorites')
              .upsert(rows, onConflict: 'user_id,content_item_id');
        }
      }

      debugPrint('[MITA_SYNC][FAVORITES] fetching cloud favorites...');
      final favoriteRows = await _client
          .from('favorites')
          .select('content_item_id')
          .eq('user_id', user.id);
      final contentIds = (favoriteRows as List)
          .map((row) => row['content_item_id'].toString())
          .toList();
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

      debugPrint('[MITA_SYNC][FAVORITES] cloud favorites mapped; count=${nextIds.length}');
      _ids
        ..clear()
        ..addAll(nextIds);
      await _storage.setStringList(accountCacheKey, _ids.toList());
      await _mergeGuestItemSnapshots(user.id, matchedGuestIds);
      await _hydrateMissing();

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

  Future<String?> _contentUuidFor(String legacyKey) async {
    final row = await _client
        .from('content_items')
        .select('id')
        .eq('legacy_key', legacyKey)
        .maybeSingle();
    return row?['id']?.toString();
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
              if (itemTitle != null) 'item_title': itemTitle,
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
            if (itemTitle != null) 'item_title': itemTitle,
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
        if (favorite) {
          await _client.from('favorites').upsert({
            'user_id': userId,
            'content_item_id': contentUuid,
          }, onConflict: 'user_id,content_item_id');
        } else {
          await _client.from('favorites')
              .delete()
              .eq('user_id', userId)
              .eq('content_item_id', contentUuid);
        }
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
        'title': item.title,
        'content': item.content,
        'categoryId': item.categoryId,
        'subcategoryId': item.subcategoryId,
        'iconKey': item.iconKey,
        if (item is MusicItemModel && item.durationSec != null)
          'durationSec': item.durationSec,
        'type': item is QuoteItemModel
            ? 'quote'
            : item is MusicItemModel
                ? 'music'
                : item is MantraItemModel
                    ? 'mantra'
                    : 'unknown',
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
    // This method is intentionally local-only. Opening Favorites must never
    // fetch catalog rows or signed Storage URLs from Supabase.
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
        final common = {
          'id': id,
          'title': row['title']?.toString() ?? '',
          'content': row['content']?.toString() ?? '',
          'categoryId': row['categoryId']?.toString() ?? '',
          'subcategoryId': row['subcategoryId']?.toString() ?? '',
          'iconKey': row['iconKey']?.toString(),
        };
        final type = row['type']?.toString();
        if (type == 'quote') {
          _cache[id] = QuoteItemModel(
            id: common['id'] as String,
            title: common['title'] as String,
            content: common['content'] as String,
            categoryId: common['categoryId'] as String,
            subcategoryId: common['subcategoryId'] as String,
            iconKey: common['iconKey'] as String?,
          );
        } else if (type == 'music') {
          _cache[id] = MusicItemModel(
            id: common['id'] as String,
            title: common['title'] as String,
            content: common['content'] as String,
            categoryId: common['categoryId'] as String,
            subcategoryId: common['subcategoryId'] as String,
            iconKey: common['iconKey'] as String?,
            durationSec: (row['durationSec'] as num?)?.toInt(),
          );
        } else if (type == 'mantra') {
          _cache[id] = MantraItemModel(
            id: common['id'] as String,
            title: common['title'] as String,
            content: common['content'] as String,
            categoryId: common['categoryId'] as String,
            subcategoryId: common['subcategoryId'] as String,
            iconKey: common['iconKey'] as String?,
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
