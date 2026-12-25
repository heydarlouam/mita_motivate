



import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mita_motivate/features/motivation/data/datasources/category/category_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/subcategory/subcategory_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/quote/quote_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/music/music_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/mantra/mantra_datasource.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/catalog/catalog_cache_service.dart';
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
  late final CatalogCacheService _catalogCache;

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
    _catalogCache = locator.get<CatalogCacheService>();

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
  /// Home refresh always revalidates only the top-level categories.
  /// Subcategories and content keep their independent ten-minute windows.
  Future<void> refreshHomeData() async {
    await loadCategories(forceRefresh: true);
    await loadRecommendationItems();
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
  /// Recommendation candidates are read exclusively from the local catalog
  /// repository. Browsing into subcategories gradually fills this collection.
  Future<void> loadRecommendationItems() async {
    final requestId = ++_recommendationRequestId;
    isLoadingRecommendations = true;
    recommendationError = null;
    notifyListeners();

    try {
      final cached = await _catalogCache.getAllCachedItems();
      if (requestId == _recommendationRequestId) {
        recommendationItems = cached;
        for (final item in cached) {
          _cacheItem(item);
        }
        debugPrint(
          '[MITA_CATALOG][LOCAL_RECOMMENDATIONS] cached_items=${cached.length}; '
          'visibility_scope=${_catalogCache.visibilityScope}',
        );
      }
    } catch (error, stackTrace) {
      debugPrint('[MITA_CATALOG][LOCAL_RECOMMENDATIONS] read failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (requestId == _recommendationRequestId) {
        recommendationError = 'خواندن محتوای ذخیره‌شده انجام نشد.';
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
  Future<void> loadCategories({bool forceRefresh = false}) async {
    final hadLocal = categories.isNotEmpty;
    isLoading = !hadLocal;
    error = null;
    notifyListeners();

    try {
      final cached = await _catalogCache.getCachedCategories();
      categories = cached;
      notifyListeners();

      if (cached.isEmpty || forceRefresh) {
        try {
          categories = await _catalogCache.refreshCategories();
        } catch (refreshError, stackTrace) {
          debugPrint('[MITA_CATALOG][CATEGORIES] refresh failed: $refreshError');
          debugPrintStack(stackTrace: stackTrace);
          if (cached.isEmpty) {
            error = 'دریافت دسته‌بندی‌ها انجام نشد. اتصال اینترنت را بررسی کنید.';
          }
        }
      }
    } catch (readError, stackTrace) {
      debugPrint('[MITA_CATALOG][CATEGORIES] local read failed: $readError');
      debugPrintStack(stackTrace: stackTrace);
      error = 'خواندن دسته‌بندی‌های ذخیره‌شده انجام نشد.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadSubcategories(String categoryId) async {
    final scopeHasData = subcategories.isNotEmpty;
    isLoading = !scopeHasData;
    error = null;
    notifyListeners();

    try {
      final cached =
          await _catalogCache.getCachedSubcategories(categoryId);
      subcategories = cached;
      notifyListeners();

      final shouldRefresh = cached.isEmpty ||
          await _catalogCache.subcategoriesNeedRefresh(categoryId);
      if (shouldRefresh) {
        try {
          subcategories =
              await _catalogCache.refreshSubcategories(categoryId);
        } catch (refreshError, stackTrace) {
          debugPrint(
            '[MITA_CATALOG][SUBCATEGORIES] category=$categoryId refresh failed: $refreshError',
          );
          debugPrintStack(stackTrace: stackTrace);
          if (cached.isEmpty) {
            error = 'دریافت زیر‌دسته‌ها انجام نشد. اتصال اینترنت را بررسی کنید.';
          }
        }
      }
    } catch (readError, stackTrace) {
      debugPrint('[MITA_CATALOG][SUBCATEGORIES] local read failed: $readError');
      debugPrintStack(stackTrace: stackTrace);
      error = 'خواندن زیر‌دسته‌های ذخیره‌شده انجام نشد.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadItems(String categoryId, String subcategoryId) async {
    final cachedVisible = items.isNotEmpty;
    isLoading = !cachedVisible;
    error = null;
    notifyListeners();

    try {
      final cached =
          await _catalogCache.getCachedItems(categoryId, subcategoryId);
      items = cached;
      for (final item in cached) {
        _cacheItem(item);
      }
      notifyListeners();

      final shouldRefresh = cached.isEmpty ||
          await _catalogCache.itemsNeedRefresh(categoryId, subcategoryId);
      if (shouldRefresh) {
        try {
          items = await _catalogCache.refreshItems(categoryId, subcategoryId);
          for (final item in items) {
            _cacheItem(item);
          }
          await loadRecommendationItems();
        } catch (refreshError, stackTrace) {
          debugPrint(
            '[MITA_CATALOG][ITEMS] category=$categoryId subcategory=$subcategoryId refresh failed: $refreshError',
          );
          debugPrintStack(stackTrace: stackTrace);
          if (cached.isEmpty) {
            error = 'دریافت محتوا انجام نشد. اتصال اینترنت را بررسی کنید.';
          }
        }
      } else if (recommendationItems.isEmpty && cached.isNotEmpty) {
        await loadRecommendationItems();
      }
    } catch (readError, stackTrace) {
      debugPrint('[MITA_CATALOG][ITEMS] local read failed: $readError');
      debugPrintStack(stackTrace: stackTrace);
      error = 'خواندن محتوای ذخیره‌شده انجام نشد.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadItemDetail(String itemId) async {
    await _guard(() async {
      ItemEntity? item = await _catalogCache.getCachedItemById(itemId);
      item ??= _itemCache[itemId];
      item ??= await _quoteRepo.getQuoteById(itemId);
      item ??= await _musicRepo.getMusicById(itemId);
      item ??= await _mantraRepo.getMantraById(itemId);

      if (item is MusicItemModel) {
        item = await _catalogCache.resolveAudioSource(item);
      }
      selectedItem = item;
      if (item != null) _cacheItem(item);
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