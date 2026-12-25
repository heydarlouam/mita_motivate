import 'package:mita_motivate/features/motivation/data/models/music_item_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class MusicDataSource {
  Future<List<MusicItemModel>> getAll();
  Future<List<MusicItemModel>> getForRecommendations();
  Future<MusicItemModel?> getById(String id);
  Future<MusicItemModel?> getByIdForNotification(String id);
  Future<List<MusicItemModel>> getBySubcategoryId(String subcategoryId);
  Future<void> clearCache();
}

class MusicDataSourceImpl implements MusicDataSource {
  final SupabaseClient _client = Supabase.instance.client;
  List<MusicItemModel>? _cache;

  Future<List<MusicItemModel>> _fetch({
    String? subcategoryId,
    bool includeAudioAssets = true,
  }) async {
    final selection = includeAudioAssets
        ? 'legacy_key, id, title, body, description, icon_key, metadata, '
            'categories!inner(slug), subcategories!inner(slug), '
            'audio_assets(bucket_id, object_path, mime_type, duration_seconds)'
        : 'legacy_key, id, title, body, description, icon_key, metadata, '
            'categories!inner(slug), subcategories!inner(slug)';
    var query = _client
        .from('content_items')
        .select(selection)
        .eq('content_type', 'audio')
        .eq('is_published', true)
        .eq('categories.slug', 'music');

    if (subcategoryId != null) {
      query = query.eq('subcategories.slug', subcategoryId);
    }

    final rows = await query.order('display_order');
    final items = <MusicItemModel>[];

    for (final value in rows as List) {
      final row = value as Map<String, dynamic>;
      final category = row['categories'] as Map<String, dynamic>;
      final subcategory = row['subcategories'] as Map<String, dynamic>;
      final metadata = (row['metadata'] as Map?)?.cast<String, dynamic>() ?? {};

      final rawAssets = includeAudioAssets ? row['audio_assets'] : null;
      Map<String, dynamic>? audioAsset;
      if (rawAssets is List && rawAssets.isNotEmpty) {
        audioAsset = (rawAssets.first as Map).cast<String, dynamic>();
      } else if (rawAssets is Map) {
        audioAsset = rawAssets.cast<String, dynamic>();
      }

      String? source;
      if (includeAudioAssets && audioAsset != null) {
        final bucketId = audioAsset['bucket_id']?.toString() ?? 'private-audio';
        final objectPath = audioAsset['object_path']?.toString();
        if (objectPath != null && objectPath.isNotEmpty) {
          try {
            // Private bucket URLs are temporary and are only issued after
            // Storage RLS confirms free access or an active entitlement.
            source = await _client.storage
                .from(bucketId)
                .createSignedUrl(objectPath, 21600);
          } catch (_) {
            // Keep the catalog visible; playback stays unavailable when the
            // current session cannot access this audio asset.
            source = null;
          }
        }
      }

      items.add(
        MusicItemModel(
          id: (row['legacy_key'] ?? row['id']).toString(),
          title: row['title']?.toString() ?? '',
          content: (row['body'] ?? row['description'] ?? '').toString(),
          categoryId: category['slug'].toString(),
          subcategoryId: subcategory['slug'].toString(),
          iconKey: row['icon_key']?.toString(),
          durationSec:
              (audioAsset?['duration_seconds'] as num?)?.toInt() ??
              (metadata['duration_seconds'] as num?)?.toInt(),
          source: source,
          audioBucketId: audioAsset?['bucket_id']?.toString() ??
              (audioAsset == null ? null : 'private-audio'),
          audioObjectPath: audioAsset?['object_path']?.toString(),
        ),
      );
    }

    return items;
  }

  @override
  Future<List<MusicItemModel>> getAll() async {
    _cache ??= await _fetch();
    return _cache!;
  }

  @override
  Future<List<MusicItemModel>> getForRecommendations() =>
      _fetch(includeAudioAssets: false);

  @override
  Future<MusicItemModel?> getById(String id) async {
    final all = await getAll();
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<MusicItemModel?> getByIdForNotification(String id) async {
    final all = await _fetch(includeAudioAssets: false);
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<List<MusicItemModel>> getBySubcategoryId(String subcategoryId) =>
      _fetch(subcategoryId: subcategoryId);

  @override
  Future<void> clearCache() async {
    _cache = null;
  }
}
