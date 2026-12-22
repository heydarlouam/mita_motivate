import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:mita_motivate/features/motivation/data/models/mantra_item_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class MantraDataSource {
  Future<List<MantraItemModel>> getAll();
  Future<MantraItemModel?> getById(String id);
  Future<List<MantraItemModel>> getBySubcategoryId(String subcategoryId);
  Future<void> clearCache();
}

class MantraDataSourceImpl implements MantraDataSource {
  final SupabaseClient _client = Supabase.instance.client;
  List<MantraItemModel>? _cache;

  Future<List<MantraItemModel>> _fetch({String? subcategoryId}) async {
    try {
    var query = _client
        .from('content_items')
        .select('legacy_key, id, title, body, description, categories!inner(slug), subcategories!inner(slug)')
        .eq('content_type', 'mantra')
        .eq('is_published', true)
        .eq('categories.slug', 'mantra');

    if (subcategoryId != null) {
      query = query.eq('subcategories.slug', subcategoryId);
    }

    final rows = await query.order('display_order');
    return (rows as List).map((value) {
      final row = value as Map<String, dynamic>;
      final category = row['categories'] as Map<String, dynamic>;
      final subcategory = row['subcategories'] as Map<String, dynamic>;
      return MantraItemModel(
        id: (row['legacy_key'] ?? row['id']).toString(),
        title: row['title']?.toString() ?? '',
        content: (row['body'] ?? row['description'] ?? '').toString(),
        categoryId: category['slug'].toString(),
        subcategoryId: subcategory['slug'].toString(),
      );
    }).toList(growable: false);
    } catch (_) {
      final jsonString = await rootBundle.loadString('assets/data/mantra.json');
      final jsonData = jsonDecode(jsonString) as Map<String, dynamic>;
      final items = (jsonData['items'] as List).map((value) {
        final item = value as Map<String, dynamic>;
        return MantraItemModel(
          id: item['id'].toString(), title: item['title'].toString(),
          content: item['content'].toString(), categoryId: 'mantra',
          subcategoryId: item['subcategoryId'].toString(),
        );
      }).toList();
      return subcategoryId == null
          ? items
          : items.where((item) => item.subcategoryId == subcategoryId).toList(growable: false);
    }
  }

  @override
  Future<List<MantraItemModel>> getAll() async {
    _cache ??= await _fetch();
    return _cache!;
  }

  @override
  Future<MantraItemModel?> getById(String id) async {
    final all = await getAll();
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<List<MantraItemModel>> getBySubcategoryId(String subcategoryId) async {
    return _fetch(subcategoryId: subcategoryId);
  }

  @override
  Future<void> clearCache() async {
    _cache = null;
  }
}
