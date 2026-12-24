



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

  // Independent, lightweight catalog used only by the home recommendation engine.
  List<ItemEntity> recommendationItems = const [];
  bool isLoadingRecommendations = false;
  String? recommendationError;
  int _recommendationRequestId = 0;

  // ---------------- Local cache ----------------
  final Map<String, ItemEntity> _itemCache = <String, ItemEntity>{};
  final Map<String, List<SubcategoryModel>> _subcategoryCache = {};
  final Map<String, List<ItemEntity>> _itemsBySubcategoryCache = {};

  String _itemsCacheKey(String categoryId, String subcategoryId) =>
      '$categoryId::$subcategoryId';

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
    _recommendationRequestId++;
    isLoadingRecommendations = false;
    recommendationItems = const [];
    categories = [];
    subcategories = [];
    items = [];
    _subcategoryCache.clear();
    _itemsBySubcategoryCache.clear();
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
    // Pull-to-refresh invalidates every catalog layer (including lazy
    // subcategory/item caches) and reloads the home metadata. Detail screens
    // fetch their subcategories/items afresh when opened again.
    _itemCache.clear();
    _recommendationRequestId++;
    isLoadingRecommendations = false;
    recommendationItems = const [];
    _subcategoryCache.clear();
    _itemsBySubcategoryCache.clear();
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

  /// Loads the visible top-level catalog and the independent lightweight
  /// recommendation catalog. Subcategories and screen content remain lazy.
  Future<void> loadAllData() async {
    await Future.wait<void>([
      loadCategories(),
      loadRecommendationItems(),
    ]);
  }

  /// Loads metadata/content needed for recommendations without touching the
  /// screen-level lazy caches or requesting signed audio URLs.
  Future<void> loadRecommendationItems() async {
    final requestId = ++_recommendationRequestId;
    isLoadingRecommendations = true;
    recommendationError = null;
    notifyListeners();

    try {
      final results = await Future.wait<List<ItemEntity>>([
        _quoteRepo.getAllQuotes(),
        _mantraRepo.getAllMantras(),
        _musicRepo.getMusicForRecommendations(),
      ]);
      if (requestId == _recommendationRequestId) {
        recommendationItems = results
            .expand((group) => group)
            .toList(growable: false);
        // Make the already-loaded recommendation catalog available to local
        // reminder resolution too; this must not trigger another repository read.
        for (final item in recommendationItems) {
          _cacheItem(item);
        }
        debugPrint(
          '[MITA_CATALOG][CACHE] recommendation items cached='+
          recommendationItems.length.toString()+'; totalItemCache='+_itemCache.length.toString(),
        );
      }
    } catch (_) {
      if (requestId == _recommendationRequestId) {
        recommendationError =
            'دریافت پیشنهاد روزانه انجام نشد. اتصال اینترنت را بررسی کنید.';
      }
    } finally {
      if (requestId == _recommendationRequestId) {
        isLoadingRecommendations = false;
        notifyListeners();
      }
    }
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
      final cached = _subcategoryCache[categoryId];
      if (cached != null) {
        subcategories = cached;
        return;
      }

      final result = await _subcategoryRepo.getSubcategoriesByCategoryId(categoryId);
      _subcategoryCache[categoryId] = result;
      subcategories = result;
    });
  }

  Future<void> loadItems(String categoryId, String subcategoryId) async {
    await _guard(() async {
      final key = _itemsCacheKey(categoryId, subcategoryId);
      final cached = _itemsBySubcategoryCache[key];
      if (cached != null) {
        items = cached;
        return;
      }

      late final List<ItemEntity> result;
      switch (categoryId) {
        case 'quotes':
          result = await _quoteRepo.getQuotesBySubcategory(subcategoryId);
          break;
        case 'music':
          result = await _musicRepo.getMusicBySubcategory(subcategoryId);
          break;
        case 'mantra':
          result = await _mantraRepo.getMantrasBySubcategory(subcategoryId);
          break;
        default:
          result = <ItemEntity>[];
      }

      items = result;
      _itemsBySubcategoryCache[key] = result;
      for (final it in result) {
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

    // 2) Reuse the already-loaded recommendation catalog for reminders.
    // This avoids per-item repository reads during app startup.
    for (final x in recommendationItems) {
      if (x.id == id) {
        _cacheItem(x);
        return x;
      }
    }

    // 3) اگر توی لیست فعلی items هست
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