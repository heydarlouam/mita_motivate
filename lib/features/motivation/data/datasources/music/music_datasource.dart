import 'dart:convert';
import 'package:flutter/services.dart';

import 'package:mita_motivate/features/motivation/data/models/music_item_model.dart';

abstract class MusicDataSource {
  Future<List<MusicItemModel>> getAll();
  Future<MusicItemModel?> getById(String id);
  Future<List<MusicItemModel>> getBySubcategoryId(String subcategoryId);
  Future<void> clearCache();
}

class MusicDataSourceImpl implements MusicDataSource {
  static const String _path = "assets/data/music.json";
  static const String _categoryId = "music";
  List<MusicItemModel>? _cache;

  @override
  Future<List<MusicItemModel>> getAll() async {
    if (_cache != null) return _cache!;

    final jsonString = await rootBundle.loadString(_path);
    final Map<String, dynamic> jsonData = jsonDecode(jsonString);
    final itemsList = jsonData['items'] as List;

    _cache = itemsList.map((json) {
      final item = json as Map<String, dynamic>;
      return MusicItemModel(
        id: item['id'].toString(),
        title: item['title'].toString(),
        content: item['content'].toString(),
        categoryId: _categoryId,
        subcategoryId: item['subcategoryId'].toString(),
        durationSec: item['durationSec'] as int?,
        source: item['source']?.toString(),
      );
    }).toList();

    return _cache!;
  }

  @override
  Future<MusicItemModel?> getById(String id) async {
    final all = await getAll();
    try {
      return all.firstWhere((m) => m.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<MusicItemModel>> getBySubcategoryId(String subcategoryId) async {
    final all = await getAll();
    return all.where((m) => m.subcategoryId == subcategoryId).toList();
  }

  @override
  Future<void> clearCache() async {
    _cache = null;
  }
}

