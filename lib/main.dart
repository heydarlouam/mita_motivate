// import "package:flutter/material.dart";
// import "package:mita/features/motivation/data/datasources/notifications_local_datasource.dart";
// import "package:mita/features/motivation/data/datasources/settings_local_datasource.dart";
// import "package:mita/features/motivation/presentation/providers/favorites_provider.dart";
// import "package:mita/features/motivation/presentation/providers/notifications_provider.dart";
// import "package:mita/features/motivation/presentation/providers/settings_provider.dart";
// import "package:provider/provider.dart";
// import "features/motivation/data/datasources/motivation_local_datasource.dart";
// import "features/motivation/data/repositories/motivation_repository_impl.dart";
// import "features/motivation/domain/repositories/motivation_repository.dart";
// import "features/motivation/presentation/providers/motivation_provider.dart";
// import "package:shared_preferences/shared_preferences.dart";
// import "core/storage/app_storage.dart";
// import "core/storage/shared_prefs_storage.dart";
// import "features/motivation/data/datasources/favorites_local_datasource.dart";
// import "core/notifications/notification_service.dart";
// import "features/motivation/data/datasources/app_launch_local_datasource.dart";
// import "features/motivation/presentation/screens/splash_gate.dart";
//
// final _navKey = GlobalKey<NavigatorState>();
// Future<void> main() async {
//   WidgetsFlutterBinding.ensureInitialized();
//   final prefs = await SharedPreferences.getInstance();
//   runApp(AppRoot(prefs: prefs));
// }
//
// class AppRoot extends StatelessWidget {
//   final SharedPreferences prefs;
//   const AppRoot({super.key, required this.prefs});
//
//   @override
//   Widget build(BuildContext context) {
//     return MultiProvider(
//       providers: [
//         // Core storage
//         Provider<AppStorage>(create: (_) => SharedPrefsStorage(prefs)),
//
//         // Notification service
//         Provider<NotificationService>(
//           create: (_) => NotificationService(navigatorKey: _navKey)..init(),
//         ),
//
//         // ---------- Motivation (باید قبل از NotificationsProvider ساخته بشه) ----------
//         Provider<MotivationLocalDataSource>(create: (_) => MotivationLocalDataSource()),
//         ProxyProvider<MotivationLocalDataSource, MotivationRepository>(
//           update: (_, local, __) => MotivationRepositoryImpl(local),
//         ),
//         ChangeNotifierProvider<MotivationProvider>(
//           create: (context) => MotivationProvider(
//             repo: context.read<MotivationRepository>(),
//           ),
//         ),
//
//         // ---------- Notifications DS + Provider ----------
//         ProxyProvider<AppStorage, NotificationsLocalDataSource>(
//           update: (_, storage, __) => NotificationsLocalDataSource(storage),
//         ),
//
//         ChangeNotifierProvider<NotificationsProvider>(
//           create: (context) => NotificationsProvider(
//             local: context.read<NotificationsLocalDataSource>(),
//             notif: context.read<NotificationService>(),
//           )
//             ..attachMotivation(context.read<MotivationProvider>()) // ✅ خیلی مهم
//             ..init(),
//         ),
//
//         // App launch flags
//         ProxyProvider<AppStorage, AppLaunchLocalDataSource>(
//           update: (_, storage, __) => AppLaunchLocalDataSource(storage),
//         ),
//
//         // Settings DS + Provider
//         ProxyProvider<AppStorage, SettingsLocalDataSource>(
//           update: (_, storage, __) => SettingsLocalDataSource(storage),
//         ),
//         ChangeNotifierProvider<SettingsProvider>(
//           create: (context) => SettingsProvider(
//             local: context.read<SettingsLocalDataSource>(),
//           )..init(),
//         ),
//
//         // Favorites DS + Provider
//         ProxyProvider<AppStorage, FavoritesLocalDataSource>(
//           update: (_, storage, __) => FavoritesLocalDataSource(storage),
//         ),
//         ChangeNotifierProvider<FavoritesProvider>(
//           create: (context) => FavoritesProvider(
//             repo: context.read<MotivationRepository>(),
//             local: context.read<FavoritesLocalDataSource>(),
//           )..init(),
//         ),
//       ],
//       child: Consumer<SettingsProvider>(
//         builder: (context, s, _) {
//           final font = s.mapToThemeFontFamily(s.fontFamily);
//
//           final lightTheme = ThemeData(
//             useMaterial3: true,
//             colorScheme: ColorScheme.fromSeed(
//               seedColor: Colors.indigo,
//               brightness: Brightness.light,
//             ),
//             fontFamily: font,
//           );
//
//           final darkTheme = ThemeData(
//             useMaterial3: true,
//             colorScheme: ColorScheme.fromSeed(
//               seedColor: Colors.indigo,
//               brightness: Brightness.dark,
//             ),
//             fontFamily: font,
//           );
//
//           return MaterialApp(
//             navigatorKey: _navKey,
//             debugShowCheckedModeBanner: false,
//             title: "Motivation App",
//             theme: lightTheme,
//             darkTheme: darkTheme,
//             themeMode: s.effectiveThemeMode,
//             builder: (context, child) {
//               final mq = MediaQuery.of(context);
//               return MediaQuery(
//                 data: mq.copyWith(textScaler: TextScaler.linear(s.textScale)),
//                 child: child ?? const SizedBox.shrink(),
//               );
//             },
//             home: const SplashGate(),
//           );
//         },
//       ),
//     );
//
//   }
// }

import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/data/datasources/notifications_local_datasource.dart";
import "package:mita_motivate/features/motivation/data/datasources/settings_local_datasource.dart";
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/notifications_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/settings_provider.dart";
import "package:provider/provider.dart";
import "features/motivation/data/datasources/motivation_local_datasource.dart";
import "features/motivation/data/repositories/motivation_repository_impl.dart";
import "features/motivation/domain/repositories/motivation_repository.dart";
import "features/motivation/presentation/providers/motivation_provider.dart";
import "package:shared_preferences/shared_preferences.dart";
import "core/storage/app_storage.dart";
import "core/storage/shared_prefs_storage.dart";
import "features/motivation/data/datasources/favorites_local_datasource.dart";
import "core/notifications/notification_service.dart";
import "features/motivation/data/datasources/app_launch_local_datasource.dart";
import "features/motivation/presentation/screens/splash_gate.dart";


import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/data/datasources/notifications_local_datasource.dart";
import "package:mita_motivate/features/motivation/data/datasources/settings_local_datasource.dart";
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/notifications_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/settings_provider.dart";
import "package:provider/provider.dart";
import "features/motivation/data/datasources/motivation_local_datasource.dart";
import "features/motivation/data/repositories/motivation_repository_impl.dart";
import "features/motivation/presentation/providers/motivation_provider.dart";
import "package:shared_preferences/shared_preferences.dart";
import "core/storage/app_storage.dart";
import "core/storage/shared_prefs_storage.dart";
import "features/motivation/data/datasources/favorites_local_datasource.dart";
import "core/notifications/notification_service.dart";
import "features/motivation/data/datasources/app_launch_local_datasource.dart";
import "features/motivation/presentation/screens/splash_gate.dart";

final _navKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();

  runApp(AppRoot(prefs: prefs));
}

class AppRoot extends StatelessWidget {
  final SharedPreferences prefs;
  const AppRoot({super.key, required this.prefs});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Core storage
        Provider<AppStorage>(create: (_) => SharedPrefsStorage(prefs)),

        // Notification service
        Provider<NotificationService>(
          create: (_) => NotificationService(navigatorKey: _navKey)..init(),
        ),

        // ---------- Motivation ----------
        Provider<MotivationLocalDataSource>(
          create: (_) => MotivationLocalDataSource(),
        ),
        Provider<MotivationRepositoryImpl>(
          create: (context) => MotivationRepositoryImpl(
            context.read<MotivationLocalDataSource>(),
          ),
        ),
        ChangeNotifierProvider<MotivationProvider>(
          create: (context) => MotivationProvider(
            repository: context.read<MotivationRepositoryImpl>(),
          ),
        ),

        // ---------- Notifications DS + Provider ----------
        ProxyProvider<AppStorage, NotificationsLocalDataSource>(
          update: (_, storage, __) => NotificationsLocalDataSource(storage),
        ),
        ChangeNotifierProvider<NotificationsProvider>(
          create: (context) => NotificationsProvider(
            local: context.read<NotificationsLocalDataSource>(),
            notif: context.read<NotificationService>(),
          )
            ..attachMotivation(context.read<MotivationProvider>())
            ..init(),
        ),

        // App launch flags
        ProxyProvider<AppStorage, AppLaunchLocalDataSource>(
          update: (_, storage, __) => AppLaunchLocalDataSource(storage),
        ),

        // Settings DS + Provider
        ProxyProvider<AppStorage, SettingsLocalDataSource>(
          update: (_, storage, __) => SettingsLocalDataSource(storage),
        ),
        ChangeNotifierProvider<SettingsProvider>(
          create: (context) => SettingsProvider(
            local: context.read<SettingsLocalDataSource>(),
          )..init(),
        ),

        // Favorites DS + Provider
        ProxyProvider<AppStorage, FavoritesLocalDataSource>(
          update: (_, storage, __) => FavoritesLocalDataSource(storage),
        ),
        ChangeNotifierProvider<FavoritesProvider>(
          create: (context) => FavoritesProvider(
            repository: context.read<MotivationRepositoryImpl>(),
            local: context.read<FavoritesLocalDataSource>(),
          )..init(),
        ),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, s, _) {
          final font = s.mapToThemeFontFamily(s.fontFamily);

          final lightTheme = ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.indigo,
              brightness: Brightness.light,
            ),
            fontFamily: font,
          );

          final darkTheme = ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.indigo,
              brightness: Brightness.dark,
            ),
            fontFamily: font,
          );

          return MaterialApp(
            navigatorKey: _navKey,
            debugShowCheckedModeBanner: false,
            title: "Motivation App",
            theme: lightTheme,
            darkTheme: darkTheme,
            themeMode: s.effectiveThemeMode,
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(s.textScale)),
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: const SplashGate(),
          );
        },
      ),
    );
  }
}

// final _navKey = GlobalKey<NavigatorState>();
//
//
//
//
// Future<void> main() async {
//   WidgetsFlutterBinding.ensureInitialized();
//
//   final prefs = await SharedPreferences.getInstance();
//
//   runApp(AppRoot(prefs: prefs));
// }
//
// class AppRoot extends StatelessWidget {
//   final SharedPreferences prefs;
//   const AppRoot({super.key, required this.prefs});
//
//   @override
//   Widget build(BuildContext context) {
//     return MultiProvider(
//       providers: [
//         // Core storage
//         Provider<AppStorage>(create: (_) => SharedPrefsStorage(prefs)),
//
//         // Notification service
//         Provider<NotificationService>(
//           create: (_) => NotificationService(navigatorKey: _navKey)..init(),
//         ),
//
//         // ---------- Motivation (باید قبل از NotificationsProvider ساخته بشه) ----------
//         Provider<MotivationLocalDataSource>(create: (_) => MotivationLocalDataSource()),
//         ProxyProvider<MotivationLocalDataSource, MotivationRepository>(
//           update: (_, local, __) => MotivationRepositoryImpl(local),
//         ),
//         ChangeNotifierProvider<MotivationProvider>(
//           create: (context) => MotivationProvider(
//             repo: context.read<MotivationRepository>(),
//           ),
//         ),
//
//         // ---------- Notifications DS + Provider ----------
//         ProxyProvider<AppStorage, NotificationsLocalDataSource>(
//           update: (_, storage, __) => NotificationsLocalDataSource(storage),
//         ),
//
//         ChangeNotifierProvider<NotificationsProvider>(
//           create: (context) => NotificationsProvider(
//             local: context.read<NotificationsLocalDataSource>(),
//             notif: context.read<NotificationService>(),
//           )
//             ..attachMotivation(context.read<MotivationProvider>())
//             ..init(),
//         ),
//
//         // App launch flags
//         ProxyProvider<AppStorage, AppLaunchLocalDataSource>(
//           update: (_, storage, __) => AppLaunchLocalDataSource(storage),
//         ),
//
//         // Settings DS + Provider
//         ProxyProvider<AppStorage, SettingsLocalDataSource>(
//           update: (_, storage, __) => SettingsLocalDataSource(storage),
//         ),
//         ChangeNotifierProvider<SettingsProvider>(
//           create: (context) => SettingsProvider(
//             local: context.read<SettingsLocalDataSource>(),
//           )..init(),
//         ),
//
//         // Favorites DS + Provider
//         ProxyProvider<AppStorage, FavoritesLocalDataSource>(
//           update: (_, storage, __) => FavoritesLocalDataSource(storage),
//         ),
//         ChangeNotifierProvider<FavoritesProvider>(
//           create: (context) => FavoritesProvider(
//             repo: context.read<MotivationRepository>(),
//             local: context.read<FavoritesLocalDataSource>(),
//           )..init(),
//         ),
//       ],
//       child: Consumer<SettingsProvider>(
//         builder: (context, s, _) {
//           final font = s.mapToThemeFontFamily(s.fontFamily);
//
//           final lightTheme = ThemeData(
//             useMaterial3: true,
//             colorScheme: ColorScheme.fromSeed(
//               seedColor: Colors.indigo,
//               brightness: Brightness.light,
//             ),
//             fontFamily: font,
//           );
//
//           final darkTheme = ThemeData(
//             useMaterial3: true,
//             colorScheme: ColorScheme.fromSeed(
//               seedColor: Colors.indigo,
//               brightness: Brightness.dark,
//             ),
//             fontFamily: font,
//           );
//
//           return MaterialApp(
//             navigatorKey: _navKey,
//             debugShowCheckedModeBanner: false,
//             title: "Motivation App",
//             theme: lightTheme,
//             darkTheme: darkTheme,
//             themeMode: s.effectiveThemeMode,
//             builder: (context, child) {
//               final mq = MediaQuery.of(context);
//               return MediaQuery(
//                 data: mq.copyWith(textScaler: TextScaler.linear(s.textScale)),
//                 child: child ?? const SizedBox.shrink(),
//               );
//             },
//             home: const SplashGate(),
//           );
//         },
//       ),
//     );
//   }
// }