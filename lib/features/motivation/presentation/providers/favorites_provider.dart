import "package:flutter/foundation.dart";
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/settings/favorites_local_datasource.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/repositories/mantra/mantra_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/music/music_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/quote/quote_repository.dart';








class FavoritesProvider extends ChangeNotifier {
  late final FavoritesLocalDataSource _local;
  late final QuoteRepository _quoteRepo;
  late final MusicRepository _musicRepo;
  late final MantraRepository _mantraRepo;

  bool isLoading = false;
  String? error;

  final Set<String> _ids = <String>{};
  final Map<String, ItemEntity> _cache = <String, ItemEntity>{};

  FavoritesProvider() {
    _local = FavoritesLocalDataSource(locator.get<AppStorage>());
    _quoteRepo = locator<QuoteRepository>();
    _musicRepo = locator<MusicRepository>();
    _mantraRepo = locator<MantraRepository>();
    _init();
  }

  bool isFavorite(String itemId) => _ids.contains(itemId);

  List<ItemEntity> get items => _ids
      .map((id) => _cache[id])
      .whereType<ItemEntity>()
      .toList(growable: false);

  Future<void> _init() async {
    await _guard(() async {
      final ids = await _local.loadIds();
      _ids
        ..clear()
        ..addAll(ids);
      await _hydrateMissing();
    });
  }

  Future<void> toggle(ItemEntity item) async {
    await _guard(() async {
      if (_ids.contains(item.id)) {
        _ids.remove(item.id);
        _cache.remove(item.id);
      } else {
        _ids.add(item.id);
        _cache[item.id] = item;
      }

      await _local.saveIds(_ids.toList());
      await _hydrateMissing();
    });
  }

  Future<void> remove(String itemId) async {
    await _guard(() async {
      if (!_ids.contains(itemId)) return;
      _ids.remove(itemId);
      _cache.remove(itemId);
      await _local.saveIds(_ids.toList());
    });
  }

  Future<void> clear() async {
    await _guard(() async {
      _ids.clear();
      _cache.clear();
      await _local.clear();
    });
  }

  Future<void> _hydrateMissing() async {
    for (final id in _ids) {
      if (_cache.containsKey(id)) continue;

      // جستجو در همه ریپازیتوری‌ها
      ItemEntity? it = await _quoteRepo.getQuoteById(id);
      if (it == null) it = await _musicRepo.getMusicById(id);
      if (it == null) it = await _mantraRepo.getMantraById(id);

      if (it != null) {
        _cache[id] = it;
      }
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    isLoading = true;
    error = null;
    notifyListeners();

    try {
      await action();
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}