import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:mita_motivate/features/motivation/data/models/subcategory_model.dart';

abstract class SubcategoryDataSource {
  Future<List<SubcategoryModel>> getAll();
  Future<SubcategoryModel?> getById(String id);
  Future<List<SubcategoryModel>> getByCategoryId(String categoryId);
  Future<void> clearCache();
}

class SubcategoryDataSourceImpl implements SubcategoryDataSource {
  static const String _path = "assets/data/subcategories.json";
  List<SubcategoryModel>? _cache;

  @override
  Future<List<SubcategoryModel>> getAll() async {
    if (_cache != null) return _cache!;

    final jsonString = await rootBundle.loadString(_path);
    final Map<String, dynamic> jsonData = jsonDecode(jsonString);
    final subcategoriesList = jsonData['subcategories'] as List;

    _cache = subcategoriesList
        .map((json) => SubcategoryModel.fromJsonV2(json as Map<String, dynamic>))
        .toList();

    return _cache!;
  }

  @override
  Future<SubcategoryModel?> getById(String id) async {
    final all = await getAll();
    try {
      return all.firstWhere((s) => s.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<SubcategoryModel>> getByCategoryId(String categoryId) async {
    final all = await getAll();
    return all.where((s) => s.categoryId == categoryId).toList();
  }

  @override
  Future<void> clearCache() async {
    _cache = null;
  }
}