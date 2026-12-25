import 'package:mita_motivate/core/catalog/catalog_cache_service.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/models/quote_item_model.dart';

abstract class QuoteDataSource {
  Future<List<QuoteItemModel>> getAll();
  Future<QuoteItemModel?> getById(String id);
  Future<List<QuoteItemModel>> getBySubcategoryId(String subcategoryId);
  Future<void> clearCache();
}

class QuoteDataSourceImpl implements QuoteDataSource {
  QuoteDataSourceImpl(this._catalog);

  final CatalogCacheService _catalog;

  List<QuoteItemModel> _quotes(List<ItemEntity> items) =>
      items.whereType<QuoteItemModel>().toList(growable: false);

  @override
  Future<List<QuoteItemModel>> getAll() async {
    final result = <QuoteItemModel>[];
    for (final category in await _catalog.loadCategories()) {
      if (category.id != 'quotes') continue;
      for (final box in await _catalog.loadSubcategories(category.id)) {
        result.addAll(_quotes(
          await _catalog.loadItems(category.id, box.id),
        ));
      }
    }
    return result;
  }

  @override
  Future<QuoteItemModel?> getById(String id) async {
    for (final item in await getAll()) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<List<QuoteItemModel>> getBySubcategoryId(String subcategoryId) async {
    final box = await _catalog.loadSubcategories('quotes');
    final match = box.where((item) => item.id == subcategoryId);
    if (match.isEmpty) return const [];
    return _quotes(await _catalog.loadItems('quotes', subcategoryId));
  }

  @override
  Future<void> clearCache() async {}
}
