import 'package:mita_motivate/core/catalog/catalog_cache_service.dart';
import 'package:mita_motivate/features/motivation/data/models/category_model.dart';

abstract class CategoryDataSource {
  Future<List<CategoryModel>> getAll();
  Future<CategoryModel?> getById(String id);
  Future<void> clearCache();
}

class CategoryDataSourceImpl implements CategoryDataSource {
  CategoryDataSourceImpl(this._catalog);

  final CatalogCacheService _catalog;

  @override
  Future<List<CategoryModel>> getAll() => _catalog.loadCategories();

  @override
  Future<CategoryModel?> getById(String id) async {
    for (final category in await getAll()) {
      if (category.id == id) return category;
    }
    return null;
  }

  @override
  Future<void> clearCache() async {}
}
