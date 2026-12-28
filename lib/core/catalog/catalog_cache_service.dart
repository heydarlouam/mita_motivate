import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mita_motivate/core/monitoring/mita_error_reporter.dart';
import 'package:mita_motivate/core/audio/local_audio_cache_service.dart';
import 'package:mita_motivate/core/storage/mita_database.dart';
import 'package:mita_motivate/features/motivation/data/models/category_model.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/models/mantra_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/music_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/quote_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/subcategory_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Public catalog data is read from Supabase and cached only on this device.
/// No catalog cache entry or refresh timestamp is ever sent to Supabase.
class CatalogCacheService {
  CatalogCacheService({
    required MitaDatabase database,
    SupabaseClient? client,
  })  : _database = database,
        _client = client ?? Supabase.instance.client;

  final MitaDatabase _database;
  final SupabaseClient _client;
  late final LocalAudioCacheService _audioCache =
      LocalAudioCacheService(client: _client);

  static const Duration refreshInterval = Duration(minutes: 10);
  static const Duration _catalogRequestTimeout = Duration(seconds: 30);
  static const String _categoryScope = 'categories';
  final Map<String, Future<List<Map<String, dynamic>>>> _inFlight = {};

  bool get isAuthenticated => _client.auth.currentUser != null;

  String get visibilityScope {
    final userId = _client.auth.currentUser?.id;
    return userId == null ? 'anon' : 'user:$userId';
  }

  // v4 invalidates older subcategory snapshots that may not contain the
  // Supabase database UUID required to match verified purchase receipts.
  String _subcategoryScope(String categoryId) =>
      'subcategories:v4:$categoryId';

  String _itemsScope(String categoryId, String subcategoryId) =>
      'items:$visibilityScope:v3:$categoryId:$subcategoryId';

  Future<bool> categoriesNeedRefresh() => needsRefresh(_categoryScope);

  Future<bool> subcategoriesNeedRefresh(String categoryId) =>
      needsRefresh(_subcategoryScope(categoryId));

  Future<bool> itemsNeedRefresh(String categoryId, String subcategoryId) =>
      needsRefresh(_itemsScope(categoryId, subcategoryId));

  Future<bool> hasSnapshot(String scopeKey) =>
      _database.hasCatalogSnapshot(scopeKey);

  Future<bool> needsRefresh(String scopeKey) async {
    final lastFetch =
        await _database.readCatalogLastSuccessfulFetch(scopeKey);
    if (lastFetch == null) return true;
    final now = DateTime.now().toUtc();
    if (now.isBefore(lastFetch.toUtc())) return true;
    return now.difference(lastFetch.toUtc()) >= refreshInterval;
  }

  Future<List<CategoryModel>> getCachedCategories() async {
    final rows = await _database.readCatalogEntries(
      entityType: 'category',
      scopeKey: _categoryScope,
    );
    return rows.map(_categoryFromPayload).toList(growable: false);
  }

  Future<List<CategoryModel>> refreshCategories() async {
    final entries = await _refreshScope(
      entityType: 'category',
      scopeKey: _categoryScope,
      loader: () async {
        final rows = await _client
            .from('categories')
            .select('slug, title, description, icon_key, display_order, is_published, updated_at')
            .eq('is_published', true)
            .order('display_order');

        return (rows as List).map((value) {
          final row = Map<String, dynamic>.from(value as Map);
          final slug = row['slug'].toString();
          final category = CategoryModel(
            id: slug,
            title: row['title']?.toString() ?? slug,
            icon: row['icon_key']?.toString() ?? 'self_improvement',
            type: categoryTypeFromId(slug),
            dataFile: '$slug.json',
            description: row['description']?.toString(),
            displayOrder: (row['display_order'] as num?)?.toInt() ?? 0,
            isPublished: row['is_published'] as bool? ?? true,
          );
          return _entry(
            id: slug,
            order: row['display_order'],
            updatedAt: row['updated_at'],
            payload: category.toJson(),
          );
        }).toList(growable: false);
      },
    );
    return entries
        .map((entry) => _categoryFromPayload(
              Map<String, dynamic>.from(entry['payload'] as Map),
            ))
        .toList(growable: false);
  }

  Future<List<SubcategoryModel>> getCachedSubcategories(
    String categoryId,
  ) async {
    final rows = await _database.readCatalogEntries(
      entityType: 'subcategory',
      scopeKey: _subcategoryScope(categoryId),
    );
    return rows.map(_subcategoryFromPayload).toList(growable: false);
  }

  Future<List<SubcategoryModel>> refreshSubcategories(
    String categoryId,
  ) async {
    final scope = _subcategoryScope(categoryId);
    final entries = await _refreshScope(
      entityType: 'subcategory',
      scopeKey: scope,
      loader: () async {
        final rows = await _client
            .from('subcategories')
            .select(
              'id, slug, title, description, icon_key, access_level, sku, price_display, currency, '
              'display_order, is_published, updated_at, categories!inner(slug)',
            )
            .eq('is_published', true)
            .eq('categories.is_published', true)
            .eq('categories.slug', categoryId)
            .order('display_order');

        return (rows as List).map((value) {
          final row = Map<String, dynamic>.from(value as Map);
          final relation = row['categories'];
          final category = relation is List
              ? Map<String, dynamic>.from(relation.first as Map)
              : Map<String, dynamic>.from(relation as Map);
          final subcategory = SubcategoryModel(
            id: row['slug'].toString(),
            databaseId: row['id']?.toString(),
            title: row['title']?.toString() ?? '',
            categoryId: category['slug'].toString(),
            iconKey: row['icon_key']?.toString(),
            accessLevel: row['access_level']?.toString() ?? 'free',
            description: row['description']?.toString(),
            sku: row['sku']?.toString(),
            priceDisplay: row['price_display']?.toString(),
            currency: row['currency']?.toString(),
            displayOrder: (row['display_order'] as num?)?.toInt() ?? 0,
            isPublished: row['is_published'] as bool? ?? true,
          );
          return _entry(
            id: subcategory.id,
            order: row['display_order'],
            updatedAt: row['updated_at'],
            payload: subcategory.toJson(),
          );
        }).toList(growable: false);
      },
    );

    return entries.map((entry) {
      return _subcategoryFromPayload(
        Map<String, dynamic>.from(entry['payload'] as Map),
      );
    }).toList(growable: false);
  }

  Future<List<ItemEntity>> getCachedItems(
    String categoryId,
    String subcategoryId,
  ) async {
    final rows = await _database.readCatalogEntries(
      entityType: 'item',
      scopeKey: _itemsScope(categoryId, subcategoryId),
    );
    return rows.map(_itemFromPayload).toList(growable: false);
  }

  Future<List<ItemEntity>> refreshItems(
    String categoryId,
    String subcategoryId,
  ) async {
    debugPrint('[MITA_ITEMS_FLOW][FETCH] refresh started; '
        'categorySlug=$categoryId; subcategorySlug=$subcategoryId; '
        'authenticated=$isAuthenticated');
    final scope = _itemsScope(categoryId, subcategoryId);
    final entries = await _refreshScope(
      entityType: 'item',
      scopeKey: scope,
      loader: () async {
        // Resolve the selected subcategory to its real database UUIDs.
        // Filtering through nested PostgREST relations was returning empty
        // collections on some app builds despite the rows existing in SQL.
        final categoryRow = await _client
            .from('categories')
            .select('id')
            .eq('slug', categoryId)
            .single();
        final categoryUuid = categoryRow['id'].toString();

        final subcategoryRow = await _client
            .from('subcategories')
            .select('id, access_level')
            .eq('slug', subcategoryId)
            .eq('category_id', categoryUuid)
            .single();
        final subcategoryUuid = subcategoryRow['id'].toString();
        debugPrint('[MITA_ITEMS_FLOW][FETCH] UUIDs resolved; '
            'categoryUuid=$categoryUuid; subcategoryUuid=$subcategoryUuid; '
            'subcategoryAccess=${subcategoryRow['access_level']}');

        // Fetch content rows independently from optional audio metadata.
        // An embedding/relationship error in audio_assets must never hide
        // every content item in an otherwise valid subcategory.
        const selection = 'legacy_key, id, content_type, title, body, description, '
            'icon_key, language, display_order, published_at, is_published, created_at, updated_at';

        final rows = <dynamic>[];
        const pageSize = 500;
        for (var offset = 0;; offset += pageSize) {
          final page = await _client
              .from('content_items')
              .select(selection)
              .eq('is_published', true)
              .eq('category_id', categoryUuid)
              .eq('subcategory_id', subcategoryUuid)
              .order('display_order')
              .order('id')
              .range(offset, offset + pageSize - 1);
          final pageRows = page as List;
          rows.addAll(pageRows);
          debugPrint('[MITA_ITEMS_FLOW][FETCH] content page; offset=$offset; '
              'pageCount=${pageRows.length}; total=${rows.length}');
          if (pageRows.length < pageSize) break;
        }

        debugPrint('[MITA_ITEMS_FLOW][FETCH] content query completed; '
            'publishedRows=${rows.length}');
        final contentIds = rows
            .map((value) => (value as Map)['id'].toString())
            .toList(growable: false);
        final audioByContentId = <String, Map<String, dynamic>>{};
        if (contentIds.isNotEmpty) {
          try {
            final audioRows = await _client
                .from('audio_assets')
                .select('id, content_item_id, bucket_id, object_path, mime_type, duration_seconds, file_size_bytes, checksum, is_downloadable, created_at')
                .inFilter('content_item_id', contentIds);
            for (final value in audioRows as List) {
              final audio = Map<String, dynamic>.from(value as Map);
              audioByContentId[audio['content_item_id'].toString()] = audio;
            }
          } catch (error, stackTrace) {
            // Audio metadata is optional for rendering text content.
            // Keep the content list visible even if audio metadata is denied
            // or temporarily unavailable.
            debugPrint('[MITA_CATALOG][AUDIO_METADATA] load failed: $error');
            MitaErrorReporter.report('catalog_audio_metadata', stackTrace);
          }
        }

        return rows.map((value) {
          final row = Map<String, dynamic>.from(value as Map);
          final audioAsset = audioByContentId[row['id'].toString()];
          final itemId = (row['legacy_key'] ?? row['id']).toString();
          final payload = <String, dynamic>{
            'id': itemId,
            'contentItemId': row['id']?.toString(),
            'contentType': row['content_type']?.toString() ?? 'quote',
            'title': row['title']?.toString() ?? '',
            'content': (row['body'] ?? '').toString(),
            'description': row['description']?.toString(),
            'categoryId': categoryId,
            'subcategoryId': subcategoryId,
            'categoryUuid': categoryUuid,
            'subcategoryUuid': subcategoryUuid,
            'iconKey': row['icon_key']?.toString(),
            'language': row['language']?.toString() ?? 'fa',
            'accessLevel': subcategoryRow['access_level']?.toString() ?? 'free',
            'displayOrder': (row['display_order'] as num?)?.toInt() ?? 0,
            'publishedAt': row['published_at']?.toString(),
            'createdAt': row['created_at']?.toString(),
            'updatedAt': row['updated_at']?.toString(),
            'isPublished': row['is_published'] as bool? ?? true,
            'durationSec':
                (audioAsset?['duration_seconds'] as num?)?.toInt(),
            'audioBucketId': audioAsset?['bucket_id']?.toString(),
            'audioObjectPath': audioAsset?['object_path']?.toString(),
            'audioAssetId': audioAsset?['id']?.toString(),
            'audioMimeType': audioAsset?['mime_type']?.toString(),
            'audioFileSizeBytes': (audioAsset?['file_size_bytes'] as num?)?.toInt(),
            'audioChecksum': audioAsset?['checksum']?.toString(),
            'audioIsDownloadable': audioAsset?['is_downloadable'] as bool?,
            'audioCreatedAt': audioAsset?['created_at']?.toString(),
          };
          return _entry(
            id: itemId,
            order: row['display_order'],
            updatedAt: row['updated_at'],
            payload: payload,
          );
        }).toList(growable: false);
      },
    );

    return entries.map((entry) {
      return _itemFromPayload(
        Map<String, dynamic>.from(entry['payload'] as Map),
      );
    }).toList(growable: false);
  }

  /// Returns a local snapshot immediately when available and refreshes it
  /// when stale. A failed refresh never discards a usable local snapshot.
  Future<List<CategoryModel>> loadCategories() async {
    final cached = await getCachedCategories();
    final hasLocalSnapshot = await hasSnapshot(_categoryScope);
    if (hasLocalSnapshot && !await categoriesNeedRefresh()) return cached;
    try {
      return await refreshCategories();
    } catch (_) {
      if (hasLocalSnapshot || cached.isNotEmpty) return cached;
      rethrow;
    }
  }

  Future<List<SubcategoryModel>> loadSubcategories(String categoryId) async {
    final cached = await getCachedSubcategories(categoryId);
    final scope = _subcategoryScope(categoryId);
    final hasLocalSnapshot = await hasSnapshot(scope);
    if (hasLocalSnapshot && !await subcategoriesNeedRefresh(categoryId)) {
      return cached;
    }
    try {
      return await refreshSubcategories(categoryId);
    } catch (_) {
      if (hasLocalSnapshot || cached.isNotEmpty) return cached;
      rethrow;
    }
  }

  Future<List<ItemEntity>> loadItems(
    String categoryId,
    String subcategoryId,
  ) async {
    final cached = await getCachedItems(categoryId, subcategoryId);
    final scope = _itemsScope(categoryId, subcategoryId);
    final hasLocalSnapshot = await hasSnapshot(scope);
    if (hasLocalSnapshot &&
        !await itemsNeedRefresh(categoryId, subcategoryId)) {
      return cached;
    }
    try {
      return await refreshItems(categoryId, subcategoryId);
    } catch (_) {
      if (hasLocalSnapshot || cached.isNotEmpty) return cached;
      rethrow;
    }
  }

  /// Hydrates favorite item details by stable legacy keys during explicit Sync Now.
  Future<List<ItemEntity>> fetchItemsByLegacyKeys(List<String> legacyKeys) async {
    if (legacyKeys.isEmpty) return const <ItemEntity>[];
    final requested = legacyKeys.toSet();
    final found = <String, ItemEntity>{};
    // Favorites hydration requires the current complete payload version.
    // Older v2 snapshots remain available to offline recommendations only.
    final currentRows = await _database.readAllCatalogEntries(
      entityType: 'item',
      scopePrefix: 'items:$visibilityScope:v3:',
    );
    for (final payload in currentRows) {
      // readAllCatalogEntries already JSON-decodes each row's payload and
      // returns the payload map itself (not the SQLite row wrapper).
      final item = _itemFromPayload(payload);
      if (requested.contains(item.id)) found[item.id] = item;
    }
    final missing = requested.where((key) => !found.containsKey(key)).toList();
    if (missing.isEmpty) return found.values.toList(growable: false);

    final rows = await _client.from('content_items').select(
      'legacy_key, id, content_type, title, body, description, icon_key, language, '
      'display_order, published_at, is_published, created_at, updated_at, category_id, subcategory_id, '
      'categories!inner(id, slug), subcategories!inner(id, slug, access_level), '
      'audio_assets(id, bucket_id, object_path, mime_type, duration_seconds, file_size_bytes, checksum, is_downloadable, created_at)',
    ).inFilter('legacy_key', missing).eq('is_published', true);

    for (final value in rows as List) {
      final row = Map<String, dynamic>.from(value as Map);
      final key = row['legacy_key']?.toString();
      if (key == null || key.isEmpty) continue;
      Map<String, dynamic> relationMap(dynamic relation) {
        if (relation is List) {
          return relation.isEmpty
              ? <String, dynamic>{}
              : Map<String, dynamic>.from(relation.first as Map);
        }
        return relation is Map
            ? Map<String, dynamic>.from(relation)
            : <String, dynamic>{};
      }

      final category = relationMap(row['categories']);
      final subcategory = relationMap(row['subcategories']);
      final rawAssets = row['audio_assets'];
      final asset = rawAssets is List && rawAssets.isNotEmpty
          ? Map<String, dynamic>.from(rawAssets.first as Map)
          : rawAssets is Map
              ? Map<String, dynamic>.from(rawAssets)
              : <String, dynamic>{};
      final title = row['title']?.toString() ?? '';
      final body = (row['body'] ?? '').toString();
      final categoryId = category['slug']?.toString() ?? '';
      final subcategoryId = subcategory['slug']?.toString() ?? '';
      final iconKey = row['icon_key']?.toString();
      final type = row['content_type']?.toString();
      final ItemEntity item;
      if (type == 'audio') {
        item = MusicItemModel(
          id: key,
          contentItemId: row['id']?.toString(),
          contentType: type ?? 'audio',
          title: title,
          content: body,
          categoryId: categoryId,
          subcategoryId: subcategoryId,
          categoryUuid: category['id']?.toString(),
          subcategoryUuid: subcategory['id']?.toString(),
          iconKey: iconKey,
          accessLevel: subcategory['access_level']?.toString() ?? 'free',
          description: row['description']?.toString(),
          language: row['language']?.toString() ?? 'fa',
          displayOrder: (row['display_order'] as num?)?.toInt() ?? 0,
          publishedAt: row['published_at']?.toString(),
          createdAt: row['created_at']?.toString(),
          updatedAt: row['updated_at']?.toString(),
          isPublished: row['is_published'] as bool? ?? true,
          durationSec: (asset['duration_seconds'] as num?)?.toInt(),
          audioBucketId: asset['bucket_id']?.toString(),
          audioObjectPath: asset['object_path']?.toString(),
          audioAssetId: asset['id']?.toString(),
          audioMimeType: asset['mime_type']?.toString(),
          audioFileSizeBytes: (asset['file_size_bytes'] as num?)?.toInt(),
          audioChecksum: asset['checksum']?.toString(),
          audioIsDownloadable: asset['is_downloadable'] as bool?,
          audioCreatedAt: asset['created_at']?.toString(),
        );
      } else if (type == 'mantra') {
        item = MantraItemModel(
          id: key, contentItemId: row['id']?.toString(),
          contentType: type ?? 'mantra',
          title: title, content: body, categoryId: categoryId,
          subcategoryId: subcategoryId,
          categoryUuid: category['id']?.toString(),
          subcategoryUuid: subcategory['id']?.toString(),
          iconKey: iconKey,
          accessLevel: subcategory['access_level']?.toString() ?? 'free',
          language: row['language']?.toString() ?? 'fa',
          description: row['description']?.toString(),
          displayOrder: (row['display_order'] as num?)?.toInt() ?? 0,
          publishedAt: row['published_at']?.toString(),
          createdAt: row['created_at']?.toString(),
          updatedAt: row['updated_at']?.toString(),
          isPublished: row['is_published'] as bool? ?? true,
        );
      } else {
        item = QuoteItemModel(
          id: key, contentItemId: row['id']?.toString(),
          contentType: type ?? 'quote',
          title: title, content: body, categoryId: categoryId,
          subcategoryId: subcategoryId,
          categoryUuid: category['id']?.toString(),
          subcategoryUuid: subcategory['id']?.toString(),
          iconKey: iconKey,
          accessLevel: subcategory['access_level']?.toString() ?? 'free',
          language: row['language']?.toString() ?? 'fa',
          description: row['description']?.toString(),
          displayOrder: (row['display_order'] as num?)?.toInt() ?? 0,
          publishedAt: row['published_at']?.toString(),
          isPublished: row['is_published'] as bool? ?? true,
        );
      }
      found[key] = item;
    }
    return found.values.toList(growable: false);
  }

  /// Returns only the content already cached for the current RLS visibility
  /// scope. This is the recommendation engine's complete local data source.
  Future<List<ItemEntity>> getAllCachedItems() async {
    // Keep already-cached v2 items available for the home recommendation
    // while v3 catalog scopes are populated lazily after this upgrade.
    // Prefer v3 entries whenever the same legacy key exists in both versions.
    final legacyRows = await _database.readAllCatalogEntries(
      entityType: 'item',
      scopePrefix: 'items:$visibilityScope:v2:',
    );
    final currentRows = await _database.readAllCatalogEntries(
      entityType: 'item',
      scopePrefix: 'items:$visibilityScope:v3:',
    );
    final byLegacyKey = <String, ItemEntity>{};
    for (final payload in legacyRows) {
      // readAllCatalogEntries returns decoded payload maps, not raw DB rows.
      if (payload.isEmpty) {
        debugPrint(
          '[MITA_CATALOG][LOCAL_RECOMMENDATIONS] skipping empty v2 cache payload',
        );
        continue;
      }
      final item = _itemFromPayload(payload);
      byLegacyKey[item.id] = item;
    }
    for (final payload in currentRows) {
      if (payload.isEmpty) {
        debugPrint(
          '[MITA_CATALOG][LOCAL_RECOMMENDATIONS] skipping empty v3 cache payload',
        );
        continue;
      }
      final item = _itemFromPayload(payload);
      byLegacyKey[item.id] = item;
    }
    return byLegacyKey.values.toList(growable: false);
  }

  Future<ItemEntity?> getCachedItemById(String id) async {
    final items = await getAllCachedItems();
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// Uses a completed local cache immediately. On a cache miss, returns a
  /// short-lived streaming URL instead of waiting for the full audio download.
  /// The audio file is prefetched after playback starts.
  Future<MusicItemModel> resolveAudioSource(MusicItemModel item) async {
    final path = item.audioObjectPath;
    if (path == null || path.isEmpty) return item;

    final bucketId = item.audioBucketId ?? 'private-audio';
    final cachedPath = await _audioCache.getCachedPath(
      bucketId: bucketId,
      objectPath: path,
    );
    if (cachedPath != null) {
      debugPrint('[MITA_AUDIO][CACHE] hit; item=${item.id}');
      return _copyMusicWithSource(item, cachedPath);
    }

    debugPrint('[MITA_AUDIO][CACHE] miss; item=${item.id}; requesting stream URL');
    try {
      final streamingUrl = await _client.storage
          .from(bucketId)
          .createSignedUrl(path, 21600);
      debugPrint('[MITA_AUDIO][SOURCE] stream URL ready; item=${item.id}');
      return _copyMusicWithSource(item, streamingUrl);
    } catch (error, stackTrace) {
      debugPrint('[MITA_AUDIO][SOURCE] signed URL request failed');
      MitaErrorReporter.report('audio_signed_url', stackTrace);
      debugPrintStack(stackTrace: stackTrace);
      return item;
    }
  }

  MusicItemModel _copyMusicWithSource(
    MusicItemModel item,
    String source,
  ) =>
      MusicItemModel(
        id: item.id,
        title: item.title,
        content: item.content,
        categoryId: item.categoryId,
        subcategoryId: item.subcategoryId,
        iconKey: item.iconKey,
        language: item.language,
        accessLevel: item.accessLevel,
        description: item.description,
        contentItemId: item.contentItemId,
        contentType: item.contentType,
        categoryUuid: item.categoryUuid,
        subcategoryUuid: item.subcategoryUuid,
        displayOrder: item.displayOrder,
        publishedAt: item.publishedAt,
        createdAt: item.createdAt,
        updatedAt: item.updatedAt,
        isPublished: item.isPublished,
        durationSec: item.durationSec,
        source: source,
        audioBucketId: item.audioBucketId,
        audioObjectPath: item.audioObjectPath,
        audioAssetId: item.audioAssetId,
        audioMimeType: item.audioMimeType,
        audioFileSizeBytes: item.audioFileSizeBytes,
        audioChecksum: item.audioChecksum,
        audioIsDownloadable: item.audioIsDownloadable,
        audioCreatedAt: item.audioCreatedAt,
      );

  Future<List<Map<String, dynamic>>> _refreshScope({
    required String entityType,
    required String scopeKey,
    required Future<List<Map<String, dynamic>>> Function() loader,
  }) async {
    final active = _inFlight[scopeKey];
    if (active != null) return active;

    final request = () async {
      // A failed or timed-out network fetch must never reach the cache write.
      final entries = await loader().timeout(_catalogRequestTimeout);
      await _database.mergeCatalogCacheScope(
        entityType: entityType,
        scopeKey: scopeKey,
        entries: entries,
        fetchedAt: DateTime.now(),
      );
      return entries;
    }();

    _inFlight[scopeKey] = request;
    try {
      return await request;
    } catch (error, stackTrace) {
      debugPrint('[MITA_CATALOG] refresh failed for $entityType; scope=$scopeKey; error=$error');
      debugPrintStack(stackTrace: stackTrace);
      MitaErrorReporter.report('catalog_refresh_$entityType', stackTrace);
      rethrow;
    } finally {
      if (identical(_inFlight[scopeKey], request)) {
        _inFlight.remove(scopeKey);
      }
    }
  }

  Map<String, dynamic> _entry({
    required String id,
    required dynamic order,
    required dynamic updatedAt,
    required Map<String, dynamic> payload,
  }) =>
      {
        'entity_id': id,
        'display_order': (order as num?)?.toInt() ?? 0,
        'server_updated_at': updatedAt?.toString(),
        'payload': payload,
      };

  CategoryModel _categoryFromPayload(Map<String, dynamic> json) =>
      CategoryModel.fromJson(json);

  SubcategoryModel _subcategoryFromPayload(Map<String, dynamic> json) =>
      SubcategoryModel.fromJsonV2(json);

  ItemEntity _itemFromPayload(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? '';
    final title = json['title']?.toString() ?? '';
    final content = json['content']?.toString() ?? '';
    final categoryId = json['categoryId']?.toString() ?? '';
    final subcategoryId = json['subcategoryId']?.toString() ?? '';
    final iconKey = json['iconKey']?.toString();
    final description = json['description']?.toString();
    final contentType = json['contentType']?.toString() ?? 'quote';
    final language = json['language']?.toString() ?? 'fa';
    final accessLevel = json['accessLevel']?.toString() ?? 'free';
    final contentItemId = json['contentItemId']?.toString();
    final categoryUuid = json['categoryUuid']?.toString();
    final subcategoryUuid = json['subcategoryUuid']?.toString();
    final displayOrder = (json['displayOrder'] as num?)?.toInt() ?? 0;
    final publishedAt = json['publishedAt']?.toString();
    final createdAt = json['createdAt']?.toString();
    final updatedAt = json['updatedAt']?.toString();
    final isPublished = json['isPublished'] as bool? ?? true;

    switch (contentType) {
      case 'audio':
        return MusicItemModel(
          id: id,
          title: title,
          content: content,
          categoryId: categoryId,
          subcategoryId: subcategoryId,
          iconKey: iconKey,
          description: description,
          language: language,
          accessLevel: accessLevel,
          contentItemId: contentItemId,
          contentType: contentType,
          categoryUuid: categoryUuid,
          subcategoryUuid: subcategoryUuid,
          displayOrder: displayOrder,
          publishedAt: publishedAt,
          createdAt: createdAt,
          updatedAt: updatedAt,
          isPublished: isPublished,
          durationSec: (json['durationSec'] as num?)?.toInt(),
          audioBucketId: json['audioBucketId']?.toString(),
          audioObjectPath: json['audioObjectPath']?.toString(),
          audioAssetId: json['audioAssetId']?.toString(),
          audioMimeType: json['audioMimeType']?.toString(),
          audioFileSizeBytes: (json['audioFileSizeBytes'] as num?)?.toInt(),
          audioChecksum: json['audioChecksum']?.toString(),
          audioIsDownloadable: json['audioIsDownloadable'] as bool?,
          audioCreatedAt: json['audioCreatedAt']?.toString(),
        );
      case 'mantra':
        return MantraItemModel(
          id: id,
          title: title,
          content: content,
          categoryId: categoryId,
          subcategoryId: subcategoryId,
          iconKey: iconKey,
          description: description,
          language: language,
          accessLevel: accessLevel,
          contentItemId: contentItemId,
          contentType: contentType,
          categoryUuid: categoryUuid,
          subcategoryUuid: subcategoryUuid,
          displayOrder: displayOrder,
          publishedAt: publishedAt,
          createdAt: createdAt,
          updatedAt: updatedAt,
          isPublished: isPublished,
        );
      default:
        return QuoteItemModel(
          id: id,
          title: title,
          content: content,
          categoryId: categoryId,
          subcategoryId: subcategoryId,
          iconKey: iconKey,
          description: description,
          language: language,
          accessLevel: accessLevel,
          contentItemId: contentItemId,
          contentType: contentType,
          categoryUuid: categoryUuid,
          subcategoryUuid: subcategoryUuid,
          displayOrder: displayOrder,
          publishedAt: publishedAt,
          createdAt: createdAt,
          updatedAt: updatedAt,
          isPublished: isPublished,
        );
    }
  }
}