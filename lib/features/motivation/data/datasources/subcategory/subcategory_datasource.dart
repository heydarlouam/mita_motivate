import 'package:mita_motivate/core/catalog/catalog_cache_service.dart';
import 'package:mita_motivate/features/motivation/data/models/subcategory_model.dart';

abstract class SubcategoryDataSource {
  Future<List<SubcategoryModel>> getAll();
  Future<SubcategoryModel?> getById(String id);
  Future<List<SubcategoryModel>> getByCategoryId(String categoryId);
  Future<void> clearCache();
}

class SubcategoryDataSourceImpl implements SubcategoryDataSource {
  SubcategoryDataSourceImpl(this._catalog);

  final CatalogCacheService _catalog;

  @override
  Future<List<SubcategoryModel>> getAll() async {
    final result = <SubcategoryModel>[];
    for (final category in await _catalog.loadCategories()) {
      result.addAll(await _catalog.loadSubcategories(category.id));
    }
    return result;
  }

  @override
  Future<SubcategoryModel?> getById(String id) async {
    for (final subcategory in await getAll()) {
      if (subcategory.id == id) return subcategory;
    }
    return null;
  }

  @override
  Future<List<SubcategoryModel>> getByCategoryId(String categoryId) =>
      _catalog.loadSubcategories(categoryId);

  @override
  Future<void> clearCache() async {}
}
