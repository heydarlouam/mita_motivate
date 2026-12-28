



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
import 'package:mita_motivate/core/orders/orders_cache_service.dart';
import 'package:mita_motivate/core/sync/central_sync_service.dart';
import 'package:mita_motivate/features/motivation/data/repositories/mantra/mantra_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/music/music_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/quote/quote_repository.dart';

import '../../data/models/category_model.dart';
import '../../data/models/subcategory_model.dart';
import '../../data/models/item_entity.dart';

class MotivationProvider extends ChangeNotifier {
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
  int _categoriesRequestId = 0;
  int _subcategoriesRequestId = 0;
  int _itemsRequestId = 0;

  // ---------------- Local cache ----------------
  final Map<String, ItemEntity> _itemCache = <String, ItemEntity>{};
  /// Read-only snapshot used by the home screen for its daily featured item.
  List<ItemEntity> get cachedItems => List<ItemEntity>.unmodifiable(_itemCache.values);

  late final StreamSubscription<AuthState> _authSubscription;
  String? _lastUserId;

  MotivationProvider() {
    _quoteRepo = locator.get<QuoteRepository>();
    _musicRepo = locator.get<MusicRepository>();
    _mantraRepo = locator.get<MantraRepository>();
    _catalogCache = locator.get<CatalogCacheService>();
    locator<CentralSyncService>().registerCatalogRefresh(
      () => loadCategories(forceRefresh: true, allowNetwork: true),
    );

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
    _categoriesRequestId++;
    _subcategoriesRequestId++;
    _itemsRequestId++;
    isLoadingRecommendations = false;
    recommendationItems = const [];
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

  /// Reads the category-scoped catalog without mutating the subcategory
  /// list currently displayed by a MotivationFlowScreen.
  Future<SubcategoryModel?> _findCatalogSubcategory(
    String categorySlug,
    String subcategorySlug, {
    bool allowNetwork = true,
  }) async {
    final cached = await _catalogCache.getCachedSubcategories(categorySlug);
    var catalog = cached;
    final hasSnapshot =
        await _catalogCache.hasSnapshot('subcategories:v4:$categorySlug');
    final shouldRefresh = !hasSnapshot ||
        await _catalogCache.subcategoriesNeedRefresh(categorySlug);

    if (shouldRefresh && allowNetwork) {
      try {
        catalog = await _catalogCache.refreshSubcategories(categorySlug);
      } catch (refreshError, stackTrace) {
        debugPrint(
          '[MITA_ACCESS_TRACE][CATALOG] category=$categorySlug refresh failed: $refreshError',
        );
        debugPrintStack(stackTrace: stackTrace);
        // A previously cached catalog remains usable, matching the normal
        // screen loader's stale-while-revalidate behavior.
        if (cached.isEmpty) return null;
      }
    }

    for (final candidate in catalog) {
      if (candidate.categoryId == categorySlug &&
          candidate.id == subcategorySlug &&
          candidate.isPublished) {
        return candidate;
      }
    }
    return null;
  }

  /// Resolve paid access exclusively from the verified receipt snapshot in
  /// SQLite. This check must not change the screen's shared catalog state.
  Future<bool> _canAccessSubcategory(
    String categorySlug,
    String subcategorySlug, {
    bool allowNetwork = true,
  }) async {
    final authenticated = Supabase.instance.client.auth.currentUser != null;
    debugPrint('[MITA_ACCESS_TRACE][RESOLVE] start; category=$categorySlug; subcategory=$subcategorySlug; auth=$authenticated');

    SubcategoryModel? catalogItem;
    try {
      catalogItem = await _findCatalogSubcategory(
        categorySlug,
        subcategorySlug,
        allowNetwork: allowNetwork,
      );
    } catch (error, stackTrace) {
      debugPrint('[MITA_ACCESS_TRACE][RESOLVE] catalog read failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }

    if (catalogItem == null) {
      debugPrint('[MITA_ACCESS_TRACE][RESOLVE] DENY; reason=subcategory_missing_or_unpublished');
      return false;
    }
    debugPrint('[MITA_ACCESS_TRACE][RESOLVE] subcategory; id=${catalogItem.id}; category=${catalogItem.categoryId}; databaseId=${catalogItem.databaseId}; access=${catalogItem.accessLevel}; published=${catalogItem.isPublished}');
    if (!catalogItem.isPaid) {
      debugPrint('[MITA_ACCESS_TRACE][RESOLVE] ALLOW; reason=free');
      return true;
    }
    if (!authenticated) {
      debugPrint('[MITA_ACCESS_TRACE][RESOLVE] DENY; reason=guest_paid_content');
      return false;
    }

    final databaseId = catalogItem.databaseId;
    if (databaseId == null || databaseId.isEmpty) {
      debugPrint('[MITA_ACCESS_TRACE][RESOLVE] DENY; reason=missing_database_id');
      return false;
    }
    try {
      final verifiedIds =
          await locator<OrdersCacheService>().readVerifiedSubcategoryIds();
      final owned = verifiedIds.contains(databaseId);
      debugPrint('[MITA_ACCESS_TRACE][LOCAL_ENTITLEMENT] checked SQLite; owned=$owned; databaseId=$databaseId');
      return owned;
    } catch (error, stackTrace) {
      debugPrint('[MITA_ACCESS_TRACE][LOCAL_ENTITLEMENT] SQLite read failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  Future<List<ItemEntity>> _onlyAccessibleItems(
    List<ItemEntity> candidates, {
    bool allowNetwork = true,
  }) async {
    final groups = <String, List<ItemEntity>>{};
    for (final item in candidates) {
      final key = '${item.categoryId}::${item.subcategoryId}';
      groups.putIfAbsent(key, () => <ItemEntity>[]).add(item);
    }

    final accessible = <ItemEntity>[];
    // Access checks read category-scoped cache snapshots and do not mutate
    // the screen-level subcategories state. Keep the loop sequential to
    // avoid unnecessary concurrent catalog refreshes.
    for (final group in groups.values) {
      final first = group.first;
      if (await _canAccessSubcategory(
        first.categoryId,
        first.subcategoryId,
        allowNetwork: allowNetwork,
      )) {
        accessible.addAll(group);
      }
    }
    return accessible;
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
  Future<void> loadRecommendationItems({bool allowNetwork = true}) async {
    final requestId = ++_recommendationRequestId;
    isLoadingRecommendations = true;
    recommendationError = null;
    notifyListeners();

    try {
      final cached = await _catalogCache.getAllCachedItems();
      if (requestId == _recommendationRequestId) {
        final accessibleCached = await _onlyAccessibleItems(
          cached,
          allowNetwork: allowNetwork,
        );
        if (requestId != _recommendationRequestId) return;
        recommendationItems = accessibleCached;
        _itemCache.clear();
        for (final item in accessibleCached) {
          _cacheItem(item);
        }
        debugPrint(
          '[MITA_CATALOG][LOCAL_RECOMMENDATIONS] cached_items=${cached.length}; accessible_items=${accessibleCached.length}; '
          'access=${_catalogCache.isAuthenticated ? 'authenticated' : 'anonymous'}',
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
  Future<void> loadCategories({
    bool forceRefresh = false,
    bool allowNetwork = true,
  }) async {
    final requestId = ++_categoriesRequestId;
    final hadLocal = categories.isNotEmpty;
    isLoading = !hadLocal;
    error = null;
    notifyListeners();

    try {
      final cached = await _catalogCache.getCachedCategories();
      if (requestId != _categoriesRequestId) return;
      categories = cached;
      notifyListeners();

      final hasSnapshot = await _catalogCache.hasSnapshot('categories');
      final shouldRefresh = !hasSnapshot ||
          forceRefresh ||
          await _catalogCache.categoriesNeedRefresh();
      if (shouldRefresh && allowNetwork) {
        try {
          final refreshed = await _catalogCache.refreshCategories();
          if (requestId != _categoriesRequestId) return;
          categories = refreshed;
        } catch (refreshError, stackTrace) {
          if (requestId != _categoriesRequestId) return;
          debugPrint('[MITA_CATALOG][CATEGORIES] refresh failed: $refreshError');
          debugPrintStack(stackTrace: stackTrace);
          if (cached.isEmpty) {
            error = 'دریافت دسته‌بندی‌ها انجام نشد. اتصال اینترنت را بررسی کنید.';
          }
        }
      }
    } catch (readError, stackTrace) {
      if (requestId != _categoriesRequestId) return;
      debugPrint('[MITA_CATALOG][CATEGORIES] local read failed: $readError');
      debugPrintStack(stackTrace: stackTrace);
      error = 'خواندن دسته‌بندی‌های ذخیره‌شده انجام نشد.';
    } finally {
      if (requestId == _categoriesRequestId) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> loadSubcategories(String categoryId, {bool forceRefresh = false}) async {
    final requestId = ++_subcategoriesRequestId;
    subcategories = [];
    isLoading = true;
    error = null;
    notifyListeners();

    try {
      final cached =
          await _catalogCache.getCachedSubcategories(categoryId);
      if (requestId != _subcategoriesRequestId) return false;
      subcategories = cached;
      notifyListeners();

      final hasSnapshot = await _catalogCache.hasSnapshot('subcategories:v4:$categoryId');
      final shouldRefresh = forceRefresh ||
          !hasSnapshot ||
          await _catalogCache.subcategoriesNeedRefresh(categoryId);
      if (shouldRefresh) {
        try {
          final refreshed =
              await _catalogCache.refreshSubcategories(categoryId);
          if (requestId != _subcategoriesRequestId) return false;
          subcategories = refreshed;
        } catch (refreshError, stackTrace) {
          if (requestId != _subcategoriesRequestId) return false;
          debugPrint(
            '[MITA_CATALOG][SUBCATEGORIES] category=$categoryId refresh failed: $refreshError',
          );
          debugPrintStack(stackTrace: stackTrace);
          if (cached.isEmpty || forceRefresh) {
            error = 'دریافت تازهٔ زیر‌دسته‌ها انجام نشد. برای جلوگیری از باز شدن اشتباه بخش پولی، دوباره تلاش کنید.';
          }
        }
      }
    } catch (readError, stackTrace) {
      if (requestId != _subcategoriesRequestId) return false;
      debugPrint('[MITA_CATALOG][SUBCATEGORIES] local read failed: $readError');
      debugPrintStack(stackTrace: stackTrace);
      error = 'خواندن زیر‌دسته‌های ذخیره‌شده انجام نشد.';
    } finally {
      if (requestId == _subcategoriesRequestId) {
        isLoading = false;
        notifyListeners();
      }
    }
    return requestId == _subcategoriesRequestId && error == null &&
        (subcategories.isNotEmpty ||
            await _catalogCache.hasSnapshot('subcategories:v4:$categoryId'));
  }

  Future<bool> loadItems(
    String categoryId,
    String subcategoryId, {
    bool forceRefresh = false,
  }) async {
    debugPrint('[MITA_ITEMS_FLOW][PROVIDER] loadItems started; '
        'categorySlug=$categoryId; subcategorySlug=$subcategoryId; '
        'forceRefresh=$forceRefresh');
    final requestId = ++_itemsRequestId;
    items = [];
    isLoading = true;
    error = null;
    notifyListeners();

    try {
      // Gate before reading the local item cache or querying content_items.
      debugPrint('[MITA_ITEMS_FLOW][PROVIDER] access gate START; category=$categoryId; subcategory=$subcategoryId; auth=${Supabase.instance.client.auth.currentUser != null}');
      final accessWatch = Stopwatch()..start();
      final allowed = await _canAccessSubcategory(categoryId, subcategoryId);
      debugPrint('[MITA_ITEMS_FLOW][PROVIDER] access gate RESULT; allowed=$allowed; elapsedMs=${accessWatch.elapsedMilliseconds}');
      if (!allowed) {
        if (requestId == _itemsRequestId) {
          error = 'برای مشاهده این محتوا ابتدا باید دسترسی خریداری‌شده تأیید شود.';
          isLoading = false;
          notifyListeners();
        }
        return false;
      }
      if (requestId != _itemsRequestId) return false;

      debugPrint('[MITA_ITEMS_FLOW][PROVIDER] access passed; reading local item cache NOW');
      final cacheWatch = Stopwatch()..start();
      final cached = await _catalogCache.getCachedItems(categoryId, subcategoryId);
      debugPrint('[MITA_ITEMS_FLOW][PROVIDER] local cache response; count=${cached.length}; elapsedMs=${cacheWatch.elapsedMilliseconds}');
      if (requestId != _itemsRequestId) return false;
      items = cached;
      debugPrint('[MITA_ITEMS_FLOW][PROVIDER] local cache loaded; count=${cached.length}');
      for (final item in cached) {
        _cacheItem(item);
      }
      notifyListeners();

      final scopeKey = 'items:${_catalogCache.visibilityScope}:v3:$categoryId:$subcategoryId';
      final hasSnapshot = await _catalogCache.hasSnapshot(scopeKey);
      final cacheNeedsRefresh = !hasSnapshot ||
          await _catalogCache.itemsNeedRefresh(categoryId, subcategoryId);
      final shouldRefresh = forceRefresh || cacheNeedsRefresh;
      debugPrint('[MITA_ITEMS_FLOW][PROVIDER] refresh decision; '
          'forceRefresh=$forceRefresh; hasSnapshot=$hasSnapshot; '
          'cachedCount=${cached.length}; cacheNeedsRefresh=$cacheNeedsRefresh; '
          'shouldRefresh=$shouldRefresh');
      if (shouldRefresh) {
        try {
          debugPrint('[MITA_ITEMS_FLOW][PROVIDER] content_items refresh START; category=$categoryId; subcategory=$subcategoryId');
          final remoteWatch = Stopwatch()..start();
          final refreshed = await _catalogCache.refreshItems(categoryId, subcategoryId);
          debugPrint('[MITA_ITEMS_FLOW][PROVIDER] content_items refresh RESPONSE; count=${refreshed.length}; elapsedMs=${remoteWatch.elapsedMilliseconds}');
          if (requestId != _itemsRequestId) return false;
          items = refreshed;
          debugPrint('[MITA_ITEMS_FLOW][PROVIDER] remote refresh completed; count=${refreshed.length}');
          for (final item in items) {
            _cacheItem(item);
          }
          await loadRecommendationItems();
        } catch (refreshError, stackTrace) {
          if (requestId != _itemsRequestId) return false;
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
      if (requestId != _itemsRequestId) return false;
      debugPrint('[MITA_CATALOG][ITEMS] local read failed: $readError');
      debugPrintStack(stackTrace: stackTrace);
      error = 'خواندن محتوای ذخیره‌شده انجام نشد.';
    } finally {
      if (requestId == _itemsRequestId) {
        isLoading = false;
        notifyListeners();
      }
    }
    final scopeKey = 'items:${_catalogCache.visibilityScope}:v3:$categoryId:$subcategoryId';
    debugPrint('[MITA_ITEMS_FLOW][PROVIDER] loadItems finished; '
        'count=${items.length}; error=$error; requestCurrent=${requestId == _itemsRequestId}');
    return requestId == _itemsRequestId && error == null &&
        (items.isNotEmpty || await _catalogCache.hasSnapshot(scopeKey));
  }

  Future<bool> loadItemDetail(String itemId) async {
    var allowed = false;
    await _guard(() async {
      ItemEntity? item = await _catalogCache.getCachedItemById(itemId);
      item ??= _itemCache[itemId];
      item ??= await _quoteRepo.getQuoteById(itemId);
      item ??= await _musicRepo.getMusicById(itemId);
      item ??= await _mantraRepo.getMantraById(itemId);

      if (item == null) {
        selectedItem = null;
        return;
      }

      // Resolve authoritative access before exposing cached content in UI.
      final canOpen = await _canAccessSubcategory(
        item.categoryId,
        item.subcategoryId,
      );
      if (!canOpen) {
        selectedItem = null;
        error = 'این محتوا ویژه است یا دسترسی خرید آن تأیید نشده است.';
        return;
      }

      selectedItem = item;
      _cacheItem(item);
      allowed = true;
    });
    return allowed;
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

  /// Reads a reminder item by ID from the complete local catalog cache.
  /// Unlike getItemById, this can find items outside the currently loaded
  /// recommendation subset without making any network request.
  Future<ItemEntity?> getCachedItemById(String id) {
    return _catalogCache.getCachedItemById(id);
  }

  ItemEntity? getItemById(String id) {
    debugPrint('🔍 getItemById called for: $id'); // دیباگ
    debugPrint('🔍 _itemCache size: ${_itemCache.length}');
    debugPrint('🔍 items list size: ${items.length}');

    // 1) اول کش سریع
    final cached = _itemCache[id];
    if (cached != null) {
      debugPrint('✅ Found in cache: ${cached.title}');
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
        debugPrint('✅ Found in items list: ${x.title}');
        return x;
      }
    }

    // 3) اگر همین الان selectedItem همونه
    final sel = selectedItem;
    if (sel != null && sel.id == id) {
      debugPrint('✅ Found as selectedItem: ${sel.title}');
      return sel;
    }

    debugPrint('❌ Item NOT found: $id');
    return null;
  }

}