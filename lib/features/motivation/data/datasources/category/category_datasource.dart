import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:mita_motivate/features/motivation/data/models/category_model.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class CategoryDataSource {
  Future<List<CategoryModel>> getAll();
  Future<CategoryModel?> getById(String id);
  Future<void> clearCache();
}

class CategoryDataSourceImpl implements CategoryDataSource {
  final SupabaseClient _client = Supabase.instance.client;
  List<CategoryModel>? _cache;

  @override
  Future<List<CategoryModel>> getAll() async {
    if (_cache != null) return _cache!;

    try {
      final rows = await _client
          .from('categories')
          .select('slug, title, icon_key')
          .eq('is_published', true)
          .order('display_order');

      _cache = (rows as List).map((value) {
      final row = value as Map<String, dynamic>;
      final slug = row['slug'].toString();
      return CategoryModel(
        id: slug,
        title: row['title']?.toString() ?? slug,
        icon: row['icon_key']?.toString() ?? 'self_improvement',
        type: categoryTypeFromId(slug),
        dataFile: '$slug.json',
      );
      }).toList(growable: false);
    } catch (_) {
      final jsonString = await rootBundle.loadString('assets/data/categories.json');
      final jsonData = jsonDecode(jsonString) as Map<String, dynamic>;
      _cache = (jsonData['categories'] as List)
          .map((row) => CategoryModel.fromJson(row as Map<String, dynamic>))
          .toList(growable: false);
    }

    return _cache!;
  }

  @override
  Future<CategoryModel?> getById(String id) async {
    final all = await getAll();
    for (final category in all) {
      if (category.id == id) return category;
    }
    return null;
  }

  @override
  Future<void> clearCache() async {
    _cache = null;
  }
}
