
//
// import "package:flutter/foundation.dart";
//
// import "../../domain/entities/motivation_entities.dart";
// import "../../domain/repositories/motivation_repository.dart";
// import "../../domain/usecases/get_items.dart";
// import "../../domain/usecases/get_item_detail.dart";
// import "../../domain/usecases/get_subcategories.dart";

// class MotivationProvider extends ChangeNotifier {
//   final MotivationRepository repo;
//
//   late final GetSubcategories _getSubcategories;
//   late final GetItems _getItems;
//   late final GetItemDetail _getItemDetail;
//
//   MotivationProvider({required this.repo}) {
//     _getSubcategories = GetSubcategories(repo);
//     _getItems = GetItems(repo);
//     _getItemDetail = GetItemDetail(repo);
//   }
//
//   // ---------------- UI state ----------------
//   bool isLoading = false;
//   String? error;
//
//   List<CategoryEntity> categories = [];
//   List<SubcategoryEntity> subcategories = [];
//   List<ItemEntity> items = [];
//   ItemEntity? selectedItem;
//
//   // ---------------- Local cache ----------------
//   final Map<String, ItemEntity> _itemCache = <String, ItemEntity>{};
//
//   void _cacheItem(ItemEntity it) {
//     _itemCache[it.id] = it;
//   }
//
//   void clearSelectedItem() {
//     if (selectedItem == null) return;
//     selectedItem = null;
//     notifyListeners();
//   }
//
//   // ---------------- Loads ----------------
//   Future<void> loadCategories() async {
//     await _guard(() async {
//       categories = await repo.getCategories();
//     });
//   }
//
//   Future<void> loadSubcategories(String categoryId) async {
//     await _guard(() async {
//       subcategories = await _getSubcategories(categoryId);
//     });
//   }
//
//   Future<void> loadItems(String categoryId, String subcategoryId) async {
//     await _guard(() async {
//       items = await _getItems(categoryId, subcategoryId);
//       for (final it in items) {
//         _cacheItem(it);
//       }
//     });
//   }
//
//   Future<void> loadItemDetail(String itemId) async {
//     await _guard(() async {
//       final cached = _itemCache[itemId];
//       if (cached != null) {
//         selectedItem = cached;
//         return;
//       }
//
//       selectedItem = await _getItemDetail(itemId);
//       if (selectedItem != null) {
//         _cacheItem(selectedItem!);
//       }
//     });
//   }
//
//   // ---------------- Guard ----------------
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
//
//   ItemEntity? getItemById(String id) {
//     // 1) اول کش سریع
//     final cached = _itemCache[id];
//     if (cached != null) return cached;
//
//     // 2) اگر توی لیست فعلی items هست
//     for (final x in items) {
//       if (x.id == id) return x;
//     }
//
//     // 3) اگر همین الان selectedItem همونه
//     final sel = selectedItem;
//     if (sel != null && sel.id == id) return sel;
//
//     return null;
//   }
// }

import 'package:flutter/foundation.dart';
import 'package:mita_motivate/features/motivation/data/models/motivation_models.dart';
import 'package:mita_motivate/features/motivation/data/repositories/motivation_repository_impl.dart';

class MotivationProvider extends ChangeNotifier {
  final MotivationRepositoryImpl repository;

  MotivationProvider({required this.repository});

  // ---------------- UI state ----------------
  bool isLoading = false;
  String? error;

  List<CategoryEntity> categories = [];
  List<SubcategoryEntity> subcategories = [];
  List<ItemEntity> items = [];
  ItemEntity? selectedItem;

  // ---------------- Local cache ----------------
  final Map<String, ItemEntity> _itemCache = <String, ItemEntity>{};

  void _cacheItem(ItemEntity it) {
    _itemCache[it.id] = it;
  }

  void clearSelectedItem() {
    if (selectedItem == null) return;
    selectedItem = null;
    notifyListeners();
  }

  // ---------------- Loads ----------------
  Future<void> loadCategories() async {
    await _guard(() async {
      categories = await repository.getCategories();
    });
  }

  Future<void> loadSubcategories(String categoryId) async {
    await _guard(() async {
      subcategories = await repository.getSubcategories(categoryId);
    });
  }

  Future<void> loadItems(String categoryId, String subcategoryId) async {
    await _guard(() async {
      items = await repository.getItems(categoryId, subcategoryId);
      for (final it in items) {
        _cacheItem(it);
      }
    });
  }

  Future<void> loadItemDetail(String itemId) async {
    await _guard(() async {
      final cached = _itemCache[itemId];
      if (cached != null) {
        selectedItem = cached;
        return;
      }

      selectedItem = await repository.getItemById(itemId);
      if (selectedItem != null) {
        _cacheItem(selectedItem!);
      }
    });
  }

  // ---------------- Guard ----------------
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

  ItemEntity? getItemById(String id) {
    // 1) اول کش سریع
    final cached = _itemCache[id];
    if (cached != null) return cached;

    // 2) اگر توی لیست فعلی items هست
    for (final x in items) {
      if (x.id == id) return x;
    }

    // 3) اگر همین الان selectedItem همونه
    final sel = selectedItem;
    if (sel != null && sel.id == id) return sel;

    return null;
  }
}