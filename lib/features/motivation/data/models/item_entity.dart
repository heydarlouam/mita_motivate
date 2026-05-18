import 'package:flutter/material.dart';

enum CategoryType { quotes, music, mantra }

CategoryType categoryTypeFromId(String id) {
  switch (id) {
    case "quotes":
      return CategoryType.quotes;
    case "music":
      return CategoryType.music;
    case "mantra":
      return CategoryType.mantra;
    default:
      return CategoryType.quotes;
  }
}

/// Base abstract entity for all items
abstract class ItemEntity {
  final String id;
  final String title;
  final String content;
  final String categoryId;
  final String subcategoryId;

  const ItemEntity({
    required this.id,
    required this.title,
    required this.content,
    required this.categoryId,
    required this.subcategoryId,
  });

  CategoryType get categoryType => categoryTypeFromId(categoryId);
}