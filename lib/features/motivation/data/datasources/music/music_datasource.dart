import 'package:mita_motivate/core/catalog/catalog_cache_service.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/models/music_item_model.dart';

abstract class MusicDataSource {
  Future<List<MusicItemModel>> getAll();
  Future<List<MusicItemModel>> getForRecommendations();
  Future<MusicItemModel?> getById(String id);
  Future<MusicItemModel?> getByIdForNotification(String id);
  Future<List<MusicItemModel>> getBySubcategoryId(String subcategoryId);
  Future<void> clearCache();
}

class MusicDataSourceImpl implements MusicDataSource {
  MusicDataSourceImpl(this._catalog);

  final CatalogCacheService _catalog;

  List<MusicItemModel> _music(List<ItemEntity> items) =>
      items.whereType<MusicItemModel>().toList(growable: false);

  Future<List<MusicItemModel>> _all() async {
    final result = <MusicItemModel>[];
    for (final category in await _catalog.loadCategories()) {
      if (category.id != 'music') continue;
      for (final box in await _catalog.loadSubcategories(category.id)) {
        result.addAll(_music(
          await _catalog.loadItems(category.id, box.id),
        ));
      }
    }
    return result;
  }

  @override
  Future<List<MusicItemModel>> getAll() => _all();

  @override
  Future<List<MusicItemModel>> getForRecommendations() => _all();

  @override
  Future<MusicItemModel?> getById(String id) async {
    for (final item in await _all()) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<MusicItemModel?> getByIdForNotification(String id) => getById(id);

  @override
  Future<List<MusicItemModel>> getBySubcategoryId(String subcategoryId) async {
    final boxes = await _catalog.loadSubcategories('music');
    if (!boxes.any((item) => item.id == subcategoryId)) return const [];
    return _music(await _catalog.loadItems('music', subcategoryId));
  }

  @override
  Future<void> clearCache() async {}
}
