import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:mita_motivate/core/notifications/notification_service.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/core/settings/settings_local_datasource.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/core/storage/shared_prefs_storage.dart';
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
import 'package:shared_preferences/shared_preferences.dart';


final locator = GetIt.instance;

Future<void> setupLocator() async {
  // ============ Core ============
  // Navigator Key for Notification Service
  final navKey = GlobalKey<NavigatorState>();
  locator.registerLazySingleton<GlobalKey<NavigatorState>>(() => navKey);

  // Storage
  final prefs = await SharedPreferences.getInstance();
  locator.registerLazySingleton<AppStorage>(() => SharedPrefsStorage(prefs));

  // ============ Local Data Sources (نیاز به storage دارند) ============
  locator.registerLazySingleton<NotificationsLocalDataSource>(
        () => NotificationsLocalDataSource(locator<AppStorage>()),
  );

  locator.registerLazySingleton<SettingsLocalDataSource>(
        () => SettingsLocalDataSource(locator<AppStorage>()),
  );

  locator.registerLazySingleton<AppLaunchLocalDataSource>(
        () => AppLaunchLocalDataSource(locator<AppStorage>()),
  );

  // ============ Engagement Journal ============
  locator.registerLazySingleton<EngagementRepository>(
        () => EngagementRepository(storage: locator<AppStorage>()),
  );

  // ============ Notification Service ============
  locator.registerLazySingleton<NotificationService>(
        () => NotificationService(
          navigatorKey: locator<GlobalKey<NavigatorState>>(),
          engagementRepository: locator<EngagementRepository>(),
        ),
  );

  // Initialize notification service after registration
  await locator<NotificationService>().ensureInitialized();

  // ============ Data Sources (JSON files) ============
  locator.registerLazySingleton<CategoryDataSource>(() => CategoryDataSourceImpl());
  locator.registerLazySingleton<SubcategoryDataSource>(() => SubcategoryDataSourceImpl());
  locator.registerLazySingleton<QuoteDataSource>(() => QuoteDataSourceImpl());
  locator.registerLazySingleton<MusicDataSource>(() => MusicDataSourceImpl());
  locator.registerLazySingleton<MantraDataSource>(() => MantraDataSourceImpl());

  // ============ Repositories ============
  locator.registerLazySingleton<CategoryRepository>(() => CategoryRepositoryImpl());
  locator.registerLazySingleton<SubcategoryRepository>(() => SubcategoryRepositoryImpl());
  locator.registerLazySingleton<QuoteRepository>(() => QuoteRepositoryImpl());
  locator.registerLazySingleton<MusicRepository>(() => MusicRepositoryImpl());
  locator.registerLazySingleton<MantraRepository>(() => MantraRepositoryImpl());

  // ============ Providers ============

  locator.registerLazySingleton<SettingsProvider>(() => SettingsProvider());
  locator.registerLazySingleton<MotivationProvider>(() => MotivationProvider());
  locator.registerLazySingleton<FavoritesProvider>(() => FavoritesProvider());
  locator.registerLazySingleton<NotificationsProvider>(() {
    final provider = NotificationsProvider();
    final motivationProvider = locator<MotivationProvider>();
    provider.attachMotivation(motivationProvider);
    return provider;
  });
}

