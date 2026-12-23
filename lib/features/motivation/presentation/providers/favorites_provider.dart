import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/core/settings/favorites_local_datasource.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/repositories/mantra/mantra_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/music/music_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/quote/quote_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FavoritesProvider extends ChangeNotifier {
  late final FavoritesLocalDataSource _local;
  late final QuoteRepository _quoteRepo;
  late final MusicRepository _musicRepo;
  late final MantraRepository _mantraRepo;

  final SupabaseClient _client = Supabase.instance.client;
  late final StreamSubscription<AuthState> _authSubscription;

  bool isLoading = false;
  String? error;
  bool _syncingAccount = false;

  final Set<String> _ids = <String>{};
  final Map<String, ItemEntity> _cache = <String, ItemEntity>{};

  FavoritesProvider() {
    _local = FavoritesLocalDataSource(locator.get<AppStorage>());
    _quoteRepo = locator<QuoteRepository>();
    _musicRepo = locator<MusicRepository>();
    _mantraRepo = locator<MantraRepository>();

    _authSubscription = _client.auth.onAuthStateChange.listen((_) {
      unawaited(_syncForCurrentAccount());
    });
    unawaited(_init());
  }

  bool isFavorite(String itemId) => _ids.contains(itemId);

  List<ItemEntity> get items => _ids
      .map((id) => _cache[id])
      .whereType<ItemEntity>()
      .toList(growable: false);

  Future<void> _init() async {
    await _guard(() async {
      await _loadGuestFavorites();
      if (_client.auth.currentUser != null) {
        await _syncForCurrentAccount(notifyState: false);
      }
    });
  }

  Future<void> _loadGuestFavorites() async {
    final ids = await _local.loadIds();
    _ids
      ..clear()
      ..addAll(ids);
    await _hydrateMissing();
  }

  Future<void> _syncForCurrentAccount({bool notifyState = true}) async {
    if (_syncingAccount) return;
    _syncingAccount = true;
    try {
      if (notifyState) {
        isLoading = true;
        error = null;
        notifyListeners();
      }

      final user = _client.auth.currentUser;
      if (user == null) {
        await _loadGuestFavorites();
        return;
      }

      // Merge guest favorites into the signed-in account once, using stable
      // database UUIDs while the UI continues to use the existing legacy keys.
      final guestIds = await _local.loadIds();
      if (guestIds.isNotEmpty) {
        final contentRows = await _client
            .from('content_items')
            .select('id, legacy_key')
            .inFilter('legacy_key', guestIds);
        final rows = (contentRows as List)
            .whereType<Map<String, dynamic>>()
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

      final favoriteRows = await _client
          .from('favorites')
          .select('content_item_id')
          .eq('user_id', user.id);
      final contentIds = (favoriteRows as List)
          .map((row) => row['content_item_id'].toString())
          .toList();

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

      _ids
        ..clear()
        ..addAll(nextIds);
      await _hydrateMissing();

      // Guest favorites are now safely merged into this account. Clear the
      // device-only staging area so a later account on this device cannot inherit them.
      if (guestIds.isNotEmpty) {
        await _local.clear();
      }
    } catch (e) {
      error = 'همگام‌سازی علاقه‌مندی‌ها انجام نشد. بعداً دوباره تلاش کنید.';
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
        await _hydrateMissing();
        await locator<EngagementRepository>().record(
          itemId: item.id,
          eventType: wasFavorite ? 'item_unfavorited' : 'item_favorited',
          source: 'app',
          metadata: {'item_title': item.title},
        );
        return;
      }

      final contentUuid = await _contentUuidFor(item.id);
      if (contentUuid == null) {
        throw StateError('Content item was not found or is not accessible.');
      }

      if (_ids.contains(item.id)) {
        await _client
            .from('favorites')
            .delete()
            .eq('user_id', user.id)
            .eq('content_item_id', contentUuid);
        _ids.remove(item.id);
        _cache.remove(item.id);
      } else {
        await _client.from('favorites').upsert({
          'user_id': user.id,
          'content_item_id': contentUuid,
        }, onConflict: 'user_id,content_item_id');
        _ids.add(item.id);
        _cache[item.id] = item;
      }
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

      final contentUuid = await _contentUuidFor(itemId);
      if (contentUuid != null) {
        await _client
            .from('favorites')
            .delete()
            .eq('user_id', user.id)
            .eq('content_item_id', contentUuid);
      }
      _ids.remove(itemId);
      _cache.remove(itemId);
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
      } else {
        await _client.from('favorites').delete().eq('user_id', user.id);
      }
      _ids.clear();
      _cache.clear();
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

  Future<void> _hydrateMissing() async {
    for (final id in _ids) {
      if (_cache.containsKey(id)) continue;

      ItemEntity? item = await _quoteRepo.getQuoteById(id);
      item ??= await _musicRepo.getMusicById(id);
      item ??= await _mantraRepo.getMantraById(id);

      if (item != null) {
        _cache[id] = item;
      }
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
