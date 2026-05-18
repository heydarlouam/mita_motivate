
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/features/motivation/data/datasources/quote/quote_datasource.dart';
import 'package:mita_motivate/features/motivation/data/models/quote_item_model.dart';


abstract class QuoteRepository {
  Future<List<QuoteItemModel>> getAllQuotes();
  Future<List<QuoteItemModel>> getQuotesBySubcategory(String subcategoryId);
  Future<QuoteItemModel?> getQuoteById(String id);
}

class QuoteRepositoryImpl implements QuoteRepository {
  QuoteDataSource get _dataSource => locator.get<QuoteDataSource>();

  @override
  Future<List<QuoteItemModel>> getAllQuotes() => _dataSource.getAll();

  @override
  Future<List<QuoteItemModel>> getQuotesBySubcategory(String subcategoryId) =>
      _dataSource.getBySubcategoryId(subcategoryId);

  @override
  Future<QuoteItemModel?> getQuoteById(String id) => _dataSource.getById(id);
}