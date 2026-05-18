import "package:flutter/foundation.dart";
import "package:mita_motivate/features/motivation/data/models/motivation_models.dart";
import "package:mita_motivate/features/motivation/data/repositories/motivation_repository_impl.dart";

import "../../domain/entities/motivation_entities.dart";




import "../../data/datasources/favorites_local_datasource.dart";

import "../../domain/repositories/motivation_repository.dart";
import "../../domain/usecases/get_item_detail.dart";

// class FavoritesProvider extends ChangeNotifier {
//   final FavoritesLocalDataSource local;
//   late final GetItemDetail _getItemDetail;
//
//   FavoritesProvider({
//     required MotivationRepository repo,
//     required this.local,
//   }) {
//     _getItemDetail = GetItemDetail(repo);
//   }
//
//   bool isLoading = false;
//   String? error;
//
//   final Set<String> _ids = <String>{};
//   final Map<String, ItemEntity> _cache = <String, ItemEntity>{};
//
//   bool isFavorite(String itemId) => _ids.contains(itemId);
//
//   List<ItemEntity> get items => _ids
//       .map((id) => _cache[id])
//       .whereType<ItemEntity>()
//       .toList(growable: false);
//
//   /// حتماً بعد از ساخت Provider صدا زده شود.
//   Future<void> init() async {
//     await _guard(() async {
//       final ids = await local.loadIds();
//       _ids
//         ..clear()
//         ..addAll(ids);
//       await _hydrateMissing();
//     });
//   }
//
//   Future<void> toggle(ItemEntity item) async {
//     await _guard(() async {
//       if (_ids.contains(item.id)) {
//         _ids.remove(item.id);
//         _cache.remove(item.id);
//       } else {
//         _ids.add(item.id);
//         _cache[item.id] = item; // اگر همین الان دیتیل داریم، سریع نمایش بده
//       }
//
//       await local.saveIds(_ids.toList());
//       await _hydrateMissing(); // اگر فقط summary بود، دیتیل رو بکش
//     });
//   }
//
//   Future<void> remove(String itemId) async {
//     await _guard(() async {
//       if (!_ids.contains(itemId)) return;
//       _ids.remove(itemId);
//       _cache.remove(itemId);
//       await local.saveIds(_ids.toList());
//     });
//   }
//
//   Future<void> clear() async {
//     await _guard(() async {
//       _ids.clear();
//       _cache.clear();
//       await local.clear();
//     });
//   }
//
//   Future<void> _hydrateMissing() async {
//     // هر id که کش نشده، دیتیلش رو بگیر
//     for (final id in _ids) {
//       if (_cache.containsKey(id)) continue;
//       final it = await _getItemDetail(id);
//       _cache[id] = it!;
//     }
//   }
//
//   Future<void> _guard(Future<void> Function() action) async {
//     isLoading = true;
//     error = null;
//     notifyListeners();
//
//     try {
//       await action();
//     } catch (e) {
//       error = e.toString();
//     } finally {
//       isLoading = false;
//       notifyListeners();
//     }
//   }
// }


class FavoritesProvider extends ChangeNotifier {
  final FavoritesLocalDataSource local;
  final MotivationRepositoryImpl repository;

  FavoritesProvider({
    required this.repository,
    required this.local,
  });

  bool isLoading = false;
  String? error;

  final Set<String> _ids = <String>{};
  final Map<String, ItemEntity> _cache = <String, ItemEntity>{};

  bool isFavorite(String itemId) => _ids.contains(itemId);

  List<ItemEntity> get items => _ids
      .map((id) => _cache[id])
      .whereType<ItemEntity>()
      .toList(growable: false);

  /// حتماً بعد از ساخت Provider صدا زده شود.
  Future<void> init() async {
    await _guard(() async {
      final ids = await local.loadIds();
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

      await local.saveIds(_ids.toList());
      await _hydrateMissing();
    });
  }

  Future<void> remove(String itemId) async {
    await _guard(() async {
      if (!_ids.contains(itemId)) return;
      _ids.remove(itemId);
      _cache.remove(itemId);
      await local.saveIds(_ids.toList());
    });
  }

  Future<void> clear() async {
    await _guard(() async {
      _ids.clear();
      _cache.clear();
      await local.clear();
    });
  }

  Future<void> _hydrateMissing() async {
    for (final id in _ids) {
      if (_cache.containsKey(id)) continue;
      final it = await repository.getItemById(id);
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