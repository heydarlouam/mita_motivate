



import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mita_motivate/features/motivation/data/datasources/category/category_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/subcategory/subcategory_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/quote/quote_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/music/music_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/mantra/mantra_datasource.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/features/motivation/data/repositories/category/category_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/mantra/mantra_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/music/music_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/quote/quote_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/subcategory/subcategory_repository.dart';

import '../../data/models/category_model.dart';
import '../../data/models/subcategory_model.dart';
import '../../data/models/item_entity.dart';

class MotivationProvider extends ChangeNotifier {
  late final CategoryRepository _categoryRepo;
  late final SubcategoryRepository _subcategoryRepo;
  late final QuoteRepository _quoteRepo;
  late final MusicRepository _musicRepo;
  late final MantraRepository _mantraRepo;

  // ---------------- UI state ----------------
  bool isLoading = false;
  String? error;

  List<CategoryModel> categories = [];
  List<SubcategoryModel> subcategories = [];
  List<ItemEntity> items = [];
  ItemEntity? selectedItem;

  // ---------------- Local cache ----------------
  final Map<String, ItemEntity> _itemCache = <String, ItemEntity>{};

  /// Read-only snapshot used by the home screen for its daily featured item.
  List<ItemEntity> get cachedItems => List<ItemEntity>.unmodifiable(_itemCache.values);

  late final StreamSubscription<AuthState> _authSubscription;
  String? _lastUserId;

  MotivationProvider() {
    _categoryRepo = locator.get<CategoryRepository>();
    _subcategoryRepo = locator.get<SubcategoryRepository>();
    _quoteRepo = locator.get<QuoteRepository>();
    _musicRepo = locator.get<MusicRepository>();
    _mantraRepo = locator.get<MantraRepository>();

    final client = Supabase.instance.client;
    _lastUserId = client.auth.currentUser?.id;
    _authSubscription = client.auth.onAuthStateChange.listen((_) {
      final nextUserId = client.auth.currentUser?.id;
      if (nextUserId == _lastUserId) return;
      _lastUserId = nextUserId;
      unawaited(_refreshForAccountChange());
    });
  }

  Future<void> _refreshForAccountChange() async {
    // Drop every previously visible item before requesting the new RLS view.
    _itemCache.clear();
    categories = [];
    subcategories = [];
    items = [];
    selectedItem = null;
    notifyListeners();

    await Future.wait<void>([
      locator<CategoryDataSource>().clearCache(),
      locator<SubcategoryDataSource>().clearCache(),
      locator<QuoteDataSource>().clearCache(),
      locator<MusicDataSource>().clearCache(),
      locator<MantraDataSource>().clearCache(),
    ]);
    await loadAllData();
  }

  void _cacheItem(ItemEntity it) {
    _itemCache[it.id] = it;
  }
  Future<void> refreshHomeData() async {
    // Pull-to-refresh must bypass every catalog/content cache so newly
    // published categories and their content are fetched from the server.
    _itemCache.clear();
    categories = [];
    subcategories = [];
    items = [];
    selectedItem = null;
    notifyListeners();

    await Future.wait<void>([
      locator<CategoryDataSource>().clearCache(),
      locator<SubcategoryDataSource>().clearCache(),
      locator<QuoteDataSource>().clearCache(),
      locator<MusicDataSource>().clearCache(),
      locator<MantraDataSource>().clearCache(),
    ]);

    await loadAllData();
  }

  Future<void> loadAllData() async {
    print('📦 loadAllData: STARTED');

    await loadCategories();
    print('📦 loadAllData: Categories loaded = ${categories.length}');

    for (final category in categories) {
      await loadSubcategories(category.id);
      print('📦 loadAllData: Subcategories for ${category.id} = ${subcategories.length}');

      // مهم: باید subcategories رو ذخیره کنی قبل از استفاده
      final currentSubs = List<SubcategoryModel>.from(subcategories);

      for (final subcategory in currentSubs) {
        await loadItems(category.id, subcategory.id);
        print('📦 loadAllData: Items for ${subcategory.id} = ${items.length}');
      }
    }

    print('📦 loadAllData: FINISHED. Cache size = ${_itemCache.length}');
  }


  void clearSelectedItem() {
    if (selectedItem == null) return;
    selectedItem = null;
    notifyListeners();
  }

  // ---------------- Loads ----------------
  Future<void> loadCategories() async {
    await _guard(() async {
      categories = await _categoryRepo.getCategories();
    });
  }

  Future<void> loadSubcategories(String categoryId) async {
    await _guard(() async {
      subcategories = await _subcategoryRepo.getSubcategoriesByCategoryId(categoryId);
    });
  }

  Future<void> loadItems(String categoryId, String subcategoryId) async {
    await _guard(() async {
      switch (categoryId) {
        case 'quotes':
          items = await _quoteRepo.getQuotesBySubcategory(subcategoryId);
          break;
        case 'music':
          items = await _musicRepo.getMusicBySubcategory(subcategoryId);
          break;
        case 'mantra':
          items = await _mantraRepo.getMantrasBySubcategory(subcategoryId);
          break;
        default:
          items = [];
      }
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

      // جستجو در همه ریپازیتوری‌ها
      selectedItem = await _quoteRepo.getQuoteById(itemId);
      if (selectedItem == null) {
        selectedItem = await _musicRepo.getMusicById(itemId);
      }
      if (selectedItem == null) {
        selectedItem = await _mantraRepo.getMantraById(itemId);
      }

      if (selectedItem != null) {
        _cacheItem(selectedItem!);
      }
    });
  }
// اضافه کن به کلاس MotivationProvider
  bool isCacheEmpty() => _itemCache.isEmpty;
  int getCacheSize() => _itemCache.length;
  // ---------------- Guard ----------------
  Future<void> _guard(Future<void> Function() action) async {
    isLoading = true;
    error = null;
    notifyListeners();

    try {
      await action();
    } catch (_) {
      error = 'دریافت اطلاعات انجام نشد. اتصال اینترنت را بررسی کنید و دوباره تلاش کنید.';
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

  ItemEntity? getItemById(String id) {
    print('🔍 getItemById called for: $id'); // دیباگ
    print('🔍 _itemCache size: ${_itemCache.length}');
    print('🔍 items list size: ${items.length}');

    // 1) اول کش سریع
    final cached = _itemCache[id];
    if (cached != null) {
      print('✅ Found in cache: ${cached.title}');
      return cached;
    }

    // 2) اگر توی لیست فعلی items هست
    for (final x in items) {
      if (x.id == id) {
        print('✅ Found in items list: ${x.title}');
        return x;
      }
    }

    // 3) اگر همین الان selectedItem همونه
    final sel = selectedItem;
    if (sel != null && sel.id == id) {
      print('✅ Found as selectedItem: ${sel.title}');
      return sel;
    }

    print('❌ Item NOT found: $id');
    return null;
  }

}