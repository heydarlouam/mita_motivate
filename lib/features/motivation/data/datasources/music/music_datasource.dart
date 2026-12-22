import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:mita_motivate/features/motivation/data/models/music_item_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class MusicDataSource {
  Future<List<MusicItemModel>> getAll();
  Future<MusicItemModel?> getById(String id);
  Future<List<MusicItemModel>> getBySubcategoryId(String subcategoryId);
  Future<void> clearCache();
}

class MusicDataSourceImpl implements MusicDataSource {
  final SupabaseClient _client = Supabase.instance.client;
  List<MusicItemModel>? _cache;

  Future<List<MusicItemModel>> _fetch({String? subcategoryId}) async {
    try {
    var query = _client
        .from('content_items')
        .select('legacy_key, id, title, body, description, metadata, categories!inner(slug), subcategories!inner(slug)')
        .eq('content_type', 'audio')
        .eq('is_published', true)
        .eq('categories.slug', 'music');

    if (subcategoryId != null) {
      query = query.eq('subcategories.slug', subcategoryId);
    }

    final rows = await query.order('display_order');
    return (rows as List).map((value) {
      final row = value as Map<String, dynamic>;
      final category = row['categories'] as Map<String, dynamic>;
      final subcategory = row['subcategories'] as Map<String, dynamic>;
      final metadata = (row['metadata'] as Map?)?.cast<String, dynamic>() ?? {};
      return MusicItemModel(
        id: (row['legacy_key'] ?? row['id']).toString(),
        title: row['title']?.toString() ?? '',
        content: (row['body'] ?? row['description'] ?? '').toString(),
        categoryId: category['slug'].toString(),
        subcategoryId: subcategory['slug'].toString(),
        durationSec: (metadata['duration_seconds'] as num?)?.toInt(),
        source: metadata['audio_file_pending'] == true
            ? null
            : metadata['source']?.toString() ?? metadata['legacy_source']?.toString(),
      );
    }).toList(growable: false);
    } catch (_) {
      final jsonString = await rootBundle.loadString('assets/data/music.json');
      final jsonData = jsonDecode(jsonString) as Map<String, dynamic>;
      final items = (jsonData['items'] as List).map((value) {
        final item = value as Map<String, dynamic>;
        return MusicItemModel(
          id: item['id'].toString(), title: item['title'].toString(),
          content: item['content'].toString(), categoryId: 'music',
          subcategoryId: item['subcategoryId'].toString(),
          durationSec: item['durationSec'] as int?, source: item['source']?.toString(),
        );
      }).toList();
      return subcategoryId == null
          ? items
          : items.where((item) => item.subcategoryId == subcategoryId).toList(growable: false);
    }
  }

  @override
  Future<List<MusicItemModel>> getAll() async {
    _cache ??= await _fetch();
    return _cache!;
  }

  @override
  Future<MusicItemModel?> getById(String id) async {
    final all = await getAll();
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<List<MusicItemModel>> getBySubcategoryId(String subcategoryId) async {
    return _fetch(subcategoryId: subcategoryId);
  }

  @override
  Future<void> clearCache() async {
    _cache = null;
  }
}
