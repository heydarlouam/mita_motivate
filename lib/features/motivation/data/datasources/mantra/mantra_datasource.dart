import 'package:mita_motivate/core/catalog/catalog_cache_service.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/models/mantra_item_model.dart';

abstract class MantraDataSource {
  Future<List<MantraItemModel>> getAll();
  Future<MantraItemModel?> getById(String id);
  Future<List<MantraItemModel>> getBySubcategoryId(String subcategoryId);
  Future<void> clearCache();
}

class MantraDataSourceImpl implements MantraDataSource {
  MantraDataSourceImpl(this._catalog);

  final CatalogCacheService _catalog;

  List<MantraItemModel> _mantras(List<ItemEntity> items) =>
      items.whereType<MantraItemModel>().toList(growable: false);

  @override
  Future<List<MantraItemModel>> getAll() async {
    final result = <MantraItemModel>[];
    for (final category in await _catalog.loadCategories()) {
      if (category.id != 'mantra') continue;
      for (final box in await _catalog.loadSubcategories(category.id)) {
        result.addAll(_mantras(
          await _catalog.loadItems(category.id, box.id),
        ));
      }
    }
    return result;
  }

  @override
  Future<MantraItemModel?> getById(String id) async {
    for (final item in await getAll()) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<List<MantraItemModel>> getBySubcategoryId(String subcategoryId) async {
    final boxes = await _catalog.loadSubcategories('mantra');
    if (!boxes.any((item) => item.id == subcategoryId)) return const [];
    return _mantras(await _catalog.loadItems('mantra', subcategoryId));
  }

  @override
  Future<void> clearCache() async {}
}
