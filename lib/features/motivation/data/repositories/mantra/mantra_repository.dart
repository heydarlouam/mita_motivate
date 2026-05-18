
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/features/motivation/data/datasources/mantra/mantra_datasource.dart';
import 'package:mita_motivate/features/motivation/data/models/mantra_item_model.dart';

abstract class MantraRepository {
  Future<List<MantraItemModel>> getAllMantras();
  Future<List<MantraItemModel>> getMantrasBySubcategory(String subcategoryId);
  Future<MantraItemModel?> getMantraById(String id);
}

class MantraRepositoryImpl implements MantraRepository {
  MantraDataSource get _dataSource => locator.get<MantraDataSource>();

  @override
  Future<List<MantraItemModel>> getAllMantras() => _dataSource.getAll();

  @override
  Future<List<MantraItemModel>> getMantrasBySubcategory(String subcategoryId) =>
      _dataSource.getBySubcategoryId(subcategoryId);

  @override
  Future<MantraItemModel?> getMantraById(String id) => _dataSource.getById(id);
}