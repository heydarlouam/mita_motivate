import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:mita_motivate/features/motivation/data/models/quote_item_model.dart';



abstract class QuoteDataSource {
  Future<List<QuoteItemModel>> getAll();
  Future<QuoteItemModel?> getById(String id);
  Future<List<QuoteItemModel>> getBySubcategoryId(String subcategoryId);
  Future<void> clearCache();
}

class QuoteDataSourceImpl implements QuoteDataSource {
  static const String _path = "assets/data/quotes.json";
  static const String _categoryId = "quotes";
  List<QuoteItemModel>? _cache;

  @override
  Future<List<QuoteItemModel>> getAll() async {
    if (_cache != null) return _cache!;

    final jsonString = await rootBundle.loadString(_path);
    final Map<String, dynamic> jsonData = jsonDecode(jsonString);
    final itemsList = jsonData['items'] as List;

    _cache = itemsList.map((json) {
      final item = json as Map<String, dynamic>;
      return QuoteItemModel(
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
  Future<QuoteItemModel?> getById(String id) async {
    final all = await getAll();
    try {
      return all.firstWhere((q) => q.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<QuoteItemModel>> getBySubcategoryId(String subcategoryId) async {
    final all = await getAll();
    return all.where((q) => q.subcategoryId == subcategoryId).toList();
  }

  @override
  Future<void> clearCache() async {
    _cache = null;
  }
}