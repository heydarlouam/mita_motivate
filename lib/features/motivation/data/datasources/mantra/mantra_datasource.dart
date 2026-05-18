import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:mita_motivate/features/motivation/data/models/mantra_item_model.dart';



abstract class MantraDataSource {
  Future<List<MantraItemModel>> getAll();
  Future<MantraItemModel?> getById(String id);
  Future<List<MantraItemModel>> getBySubcategoryId(String subcategoryId);
  Future<void> clearCache();
}

class MantraDataSourceImpl implements MantraDataSource {
  static const String _path = "assets/data/mantra.json";
  static const String _categoryId = "mantra";
  List<MantraItemModel>? _cache;

  @override
  Future<List<MantraItemModel>> getAll() async {
    if (_cache != null) return _cache!;

    final jsonString = await rootBundle.loadString(_path);
    final Map<String, dynamic> jsonData = jsonDecode(jsonString);
    final itemsList = jsonData['items'] as List;

    _cache = itemsList.map((json) {
      final item = json as Map<String, dynamic>;
      return MantraItemModel(
        id: item['id'].toString(),
        title: item['title'].toString(),
        content: item['content'].toString(),
        categoryId: _categoryId,
        subcategoryId: item['subcategoryId'].toString(),
      );
    }).toList();

    return _cache!;
  }

  @override
  Future<MantraItemModel?> getById(String id) async {
    final all = await getAll();
    try {
      return all.firstWhere((m) => m.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<MantraItemModel>> getBySubcategoryId(String subcategoryId) async {
    final all = await getAll();
    return all.where((m) => m.subcategoryId == subcategoryId).toList();
  }

  @override
  Future<void> clearCache() async {
    _cache = null;
  }
}