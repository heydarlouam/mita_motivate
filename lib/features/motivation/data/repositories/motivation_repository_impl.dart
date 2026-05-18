import "../../domain/entities/motivation_entities.dart";
import "../../domain/repositories/motivation_repository.dart";
import "../datasources/motivation_local_datasource.dart";

class MotivationRepositoryImpl implements MotivationRepository {
  final MotivationLocalDataSource local;
  const MotivationRepositoryImpl(this.local);

  @override
  Future<List<CategoryEntity>> getCategories() => local.getCategories();

  @override
  Future<List<SubcategoryEntity>> getSubcategories(String categoryId) =>
      local.getSubcategories(categoryId);

  @override
  Future<List<ItemEntity>> getItems(String categoryId, String subcategoryId) =>
      local.getItems(categoryId, subcategoryId);

  @override
  Future<ItemEntity?> getItemById(String itemId) => local.getItemById(itemId);
}
