import "dart:convert";
import "package:flutter/services.dart";

import "../models/motivation_models.dart";

class MotivationLocalDataSource {
  final String assetPath;
  Map<String, dynamic>? _cache;

  MotivationLocalDataSource({this.assetPath = "assets/data/motivation.json"});

  Future<Map<String, dynamic>> _loadRoot() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.loadString(assetPath);
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException("Invalid JSON root");
    }
    _cache = decoded;
    return decoded;
  }

  Future<List<CategoryModel>> getCategories() async {
    final root = await _loadRoot();
    final list = root["categories"];
    if (list is! List) return [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(CategoryModel.fromJson)
        .toList();
  }

  Future<List<SubcategoryModel>> getSubcategories(String categoryId) async {
    final root = await _loadRoot();
    final cats = root["categories"];
    if (cats is! List) return [];

    final cat = cats.whereType<Map<String, dynamic>>().firstWhere(
          (c) => (c["id"] ?? "").toString() == categoryId,
          orElse: () => <String, dynamic>{},
        );
    final subs = cat["subcategories"];
    if (subs is! List) return [];

    return subs
        .whereType<Map<String, dynamic>>()
        .map((s) => SubcategoryModel.fromJson(s, categoryId: categoryId))
        .toList();
  }

  Future<List<ItemModel>> getItems(String categoryId, String subcategoryId) async {
    final root = await _loadRoot();
    final cats = root["categories"];
    if (cats is! List) return [];

    final cat = cats.whereType<Map<String, dynamic>>().firstWhere(
          (c) => (c["id"] ?? "").toString() == categoryId,
          orElse: () => <String, dynamic>{},
        );

    final subs = cat["subcategories"];
    if (subs is! List) return [];

    final sub = subs.whereType<Map<String, dynamic>>().firstWhere(
          (s) => (s["id"] ?? "").toString() == subcategoryId,
          orElse: () => <String, dynamic>{},
        );

    final items = sub["items"];
    if (items is! List) return [];

    return items
        .whereType<Map<String, dynamic>>()
        .map((i) => ItemModel.fromJson(i, categoryId: categoryId, subcategoryId: subcategoryId))
        .toList();
  }

  Future<ItemModel?> getItemById(String itemId) async {
    final root = await _loadRoot();
    final cats = root["categories"];
    if (cats is! List) return null;

    for (final c in cats.whereType<Map<String, dynamic>>()) {
      final categoryId = (c["id"] ?? "").toString();
      final subs = c["subcategories"];
      if (subs is! List) continue;

      for (final s in subs.whereType<Map<String, dynamic>>()) {
        final subId = (s["id"] ?? "").toString();
        final items = s["items"];
        if (items is! List) continue;

        for (final it in items.whereType<Map<String, dynamic>>()) {
          if ((it["id"] ?? "").toString() == itemId) {
            return ItemModel.fromJson(it, categoryId: categoryId, subcategoryId: subId);
          }
        }
      }
    }
    return null;
  }
}
