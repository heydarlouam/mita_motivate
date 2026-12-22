import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:mita_motivate/features/motivation/data/models/subcategory_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class SubcategoryDataSource {
  Future<List<SubcategoryModel>> getAll();
  Future<SubcategoryModel?> getById(String id);
  Future<List<SubcategoryModel>> getByCategoryId(String categoryId);
  Future<void> clearCache();
}

class SubcategoryDataSourceImpl implements SubcategoryDataSource {
  final SupabaseClient _client = Supabase.instance.client;
  final Map<String, List<SubcategoryModel>> _cache = {};

  Future<List<SubcategoryModel>> _loadLocal() async {
    final jsonString = await rootBundle.loadString('assets/data/subcategories.json');
    final jsonData = jsonDecode(jsonString) as Map<String, dynamic>;
    return (jsonData['subcategories'] as List)
        .map((row) => SubcategoryModel.fromJsonV2(row as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<List<SubcategoryModel>> getAll() async {
    try {
      final rows = await _client
          .from('subcategories')
          .select('slug, title, categories!inner(slug)')
          .eq('is_published', true)
          .eq('categories.is_published', true)
          .order('display_order');

      return (rows as List).map((value) {
        final row = value as Map<String, dynamic>;
        final category = row['categories'] as Map<String, dynamic>;
        return SubcategoryModel(
          id: row['slug'].toString(),
          title: row['title']?.toString() ?? '',
          categoryId: category['slug'].toString(),
        );
      }).toList(growable: false);
    } catch (_) {
      return _loadLocal();
    }
  }

  @override
  Future<SubcategoryModel?> getById(String id) async {
    final all = await getAll();
    for (final subcategory in all) {
      if (subcategory.id == id) return subcategory;
    }
    return null;
  }

  @override
  Future<List<SubcategoryModel>> getByCategoryId(String categoryId) async {
    final cached = _cache[categoryId];
    if (cached != null) return cached;

    try {
      final rows = await _client
          .from('subcategories')
          .select('slug, title, categories!inner(slug)')
          .eq('is_published', true)
          .eq('categories.slug', categoryId)
          .eq('categories.is_published', true)
          .order('display_order');

      final result = (rows as List).map((value) {
        final row = value as Map<String, dynamic>;
        final category = row['categories'] as Map<String, dynamic>;
        return SubcategoryModel(
          id: row['slug'].toString(),
          title: row['title']?.toString() ?? '',
          categoryId: category['slug'].toString(),
        );
      }).toList(growable: false);

      _cache[categoryId] = result;
      return result;
    } catch (_) {
      final all = await _loadLocal();
      final result = all
          .where((item) => item.categoryId == categoryId)
          .toList(growable: false);
      _cache[categoryId] = result;
      return result;
    }
  }

  @override
  Future<void> clearCache() async {
    _cache.clear();
  }
}
