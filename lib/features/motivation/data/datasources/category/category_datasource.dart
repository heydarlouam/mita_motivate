import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:mita_motivate/features/motivation/data/models/category_model.dart';

abstract class CategoryDataSource {
  Future<List<CategoryModel>> getAll();
  Future<CategoryModel?> getById(String id);
  Future<void> clearCache();
}

class CategoryDataSourceImpl implements CategoryDataSource {
  static const String _path = "assets/data/categories.json";
  List<CategoryModel>? _cache;

  @override
  Future<List<CategoryModel>> getAll() async {
    if (_cache != null) return _cache!;

    final jsonString = await rootBundle.loadString(_path);
    final Map<String, dynamic> jsonData = jsonDecode(jsonString);
    final categoriesList = jsonData['categories'] as List;

    _cache = categoriesList
        .map((json) => CategoryModel.fromJson(json as Map<String, dynamic>))
        .toList();

    return _cache!;
  }

  @override
  Future<CategoryModel?> getById(String id) async {
    final all = await getAll();
    try {
      return all.firstWhere((c) => c.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearCache() async {
    _cache = null;
  }
}