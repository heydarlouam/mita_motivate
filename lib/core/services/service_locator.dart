import 'package:flutter/material.dart';
import 'package:mita_motivate/core/payments/myket_purchase_service.dart';
import 'package:get_it/get_it.dart';
import 'package:mita_motivate/core/notifications/notification_service.dart';
import 'package:mita_motivate/core/auth/account_local_data_cleanup_service.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/core/catalog/catalog_cache_service.dart';
import 'package:mita_motivate/core/orders/orders_cache_service.dart';
import 'package:mita_motivate/core/sync/central_sync_service.dart';
import 'package:mita_motivate/core/settings/settings_local_datasource.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/core/storage/shared_prefs_storage.dart';
import 'package:mita_motivate/core/storage/mita_database.dart';
import 'package:mita_motivate/core/settings/app_launch_local_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/category/category_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/mantra/mantra_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/music/music_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/quote/quote_datasource.dart';
import 'package:mita_motivate/features/motivation/data/datasources/subcategory/subcategory_datasource.dart';
import 'package:mita_motivate/core/settings/notifications_local_datasource.dart';
import 'package:mita_motivate/features/motivation/data/repositories/category/category_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/mantra/mantra_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/music/music_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/quote/quote_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/subcategory/subcategory_repository.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/notifications_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/settings_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/motivation_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/user_activity_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final locator = GetIt.instance;

Future<void> setupLocator() async {
  final navKey = GlobalKey<NavigatorState>();
  locator.registerLazySingleton<GlobalKey<NavigatorState>>(() => navKey);

  final prefs = await SharedPreferences.getInstance();
  locator.registerLazySingleton<AppStorage>(() => SharedPrefsStorage(prefs));

  // Drift opens lazily on the first local query so database startup does not
  // delay the first Flutter frame.
  locator.registerLazySingleton<MitaDatabase>(() => MitaDatabase());

  locator.registerLazySingleton<NotificationsLocalDataSource>(
    () => NotificationsLocalDataSource(locator<AppStorage>()),
  );
  locator.registerLazySingleton<SettingsLocalDataSource>(
    () => SettingsLocalDataSource(locator<AppStorage>()),
  );
  locator.registerLazySingleton<AppLaunchLocalDataSource>(
    () => AppLaunchLocalDataSource(locator<AppStorage>()),
  );

  locator.registerLazySingleton<CatalogCacheService>(
    () => CatalogCacheService(database: locator<MitaDatabase>()),
  );

  locator.registerLazySingleton<OrdersCacheService>(
    () => OrdersCacheService(database: locator<MitaDatabase>()),
  );

  locator.registerLazySingleton<EngagementRepository>(
    () => EngagementRepository(
      storage: locator<AppStorage>(),
      database: locator<MitaDatabase>(),
    ),
  );

  locator.registerLazySingleton<CentralSyncService>(
    () => CentralSyncService(
      storage: locator<AppStorage>(),
      engagementRepository: locator<EngagementRepository>(),
      ordersCacheService: locator<OrdersCacheService>(),
    ),
  );

  locator.registerLazySingleton<AccountLocalDataCleanupService>(
    () => AccountLocalDataCleanupService(
      storage: locator<AppStorage>(),
      database: locator<MitaDatabase>(),
      centralSync: locator<CentralSyncService>(),
      engagementRepository: locator<EngagementRepository>(),
    ),
  );

  locator.registerLazySingleton<NotificationService>(
    () => NotificationService(
      navigatorKey: locator<GlobalKey<NavigatorState>>(),
      engagementRepository: locator<EngagementRepository>(),
    ),
  );
  locator.registerLazySingleton<MyketPurchaseService>(
    () => MyketPurchaseService(),
  );
  locator.registerLazySingleton<CategoryDataSource>(
    () => CategoryDataSourceImpl(locator<CatalogCacheService>()),
  );
  locator.registerLazySingleton<SubcategoryDataSource>(
    () => SubcategoryDataSourceImpl(locator<CatalogCacheService>()),
  );
  locator.registerLazySingleton<QuoteDataSource>(
    () => QuoteDataSourceImpl(locator<CatalogCacheService>()),
  );
  locator.registerLazySingleton<MusicDataSource>(
    () => MusicDataSourceImpl(locator<CatalogCacheService>()),
  );
  locator.registerLazySingleton<MantraDataSource>(
    () => MantraDataSourceImpl(locator<CatalogCacheService>()),
  );

  locator.registerLazySingleton<CategoryRepository>(() => CategoryRepositoryImpl());
  locator.registerLazySingleton<SubcategoryRepository>(() => SubcategoryRepositoryImpl());
  locator.registerLazySingleton<QuoteRepository>(() => QuoteRepositoryImpl());
  locator.registerLazySingleton<MusicRepository>(() => MusicRepositoryImpl());
  locator.registerLazySingleton<MantraRepository>(() => MantraRepositoryImpl());

  locator.registerLazySingleton<SettingsProvider>(() => SettingsProvider());
  locator.registerLazySingleton<MotivationProvider>(() => MotivationProvider());
  locator.registerLazySingleton<FavoritesProvider>(() => FavoritesProvider());
  locator.registerLazySingleton<UserActivityProvider>(() => UserActivityProvider());
  locator.registerLazySingleton<NotificationsProvider>(() {
    final provider = NotificationsProvider();
    provider.attachMotivation(locator<MotivationProvider>());
    return provider;
  });
}
