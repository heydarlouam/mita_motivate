
import 'package:mita_motivate/core/storage/app_storage.dart' show AppStorage, StorageKeys;

class FavoritesLocalDataSource {
  final AppStorage storage;
  FavoritesLocalDataSource(this.storage);

  Future<List<String>> loadIds() async {
    return storage.getStringList(StorageKeys.favoritesItemIds);
  }

  Future<void> saveIds(List<String> ids) async {
    await storage.setStringList(StorageKeys.favoritesItemIds, ids);
  }

  Future<void> clear() async {
    await storage.remove(StorageKeys.favoritesItemIds);
  }
}