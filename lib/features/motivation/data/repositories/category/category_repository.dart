
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/features/motivation/data/datasources/category/category_datasource.dart';
import 'package:mita_motivate/features/motivation/data/models/category_model.dart';


abstract class CategoryRepository {
  Future<List<CategoryModel>> getCategories();
  Future<CategoryModel?> getCategoryById(String id);
}

class CategoryRepositoryImpl implements CategoryRepository {
  CategoryDataSource get _dataSource => locator.get<CategoryDataSource>();

  @override
  Future<List<CategoryModel>> getCategories() => _dataSource.getAll();

  @override
  Future<CategoryModel?> getCategoryById(String id) => _dataSource.getById(id);
}