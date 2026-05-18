
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/features/motivation/data/datasources/subcategory/subcategory_datasource.dart';
import 'package:mita_motivate/features/motivation/data/models/subcategory_model.dart';


abstract class SubcategoryRepository {
  Future<List<SubcategoryModel>> getSubcategories();
  Future<List<SubcategoryModel>> getSubcategoriesByCategoryId(String categoryId);
  Future<SubcategoryModel?> getSubcategoryById(String id);
}

class SubcategoryRepositoryImpl implements SubcategoryRepository {
  SubcategoryDataSource get _dataSource => locator.get<SubcategoryDataSource>();

  @override
  Future<List<SubcategoryModel>> getSubcategories() => _dataSource.getAll();

  @override
  Future<List<SubcategoryModel>> getSubcategoriesByCategoryId(String categoryId) =>
      _dataSource.getByCategoryId(categoryId);

  @override
  Future<SubcategoryModel?> getSubcategoryById(String id) => _dataSource.getById(id);
}