

import "package:flutter/material.dart";

import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/notifications_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/settings_provider.dart";
import "package:provider/provider.dart";

import "features/motivation/presentation/providers/motivation_provider.dart";

import "features/motivation/presentation/screens/splash_gate.dart";


import 'core/services/service_locator.dart';

import 'core/notifications/notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // راه‌اندازی دیپندنسی اینجکشن
  await setupLocator();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // اضافه کردن NotificationService به Providerها
        Provider<NotificationService>.value(value: locator<NotificationService>()),

        // Providers از GetIt
        ChangeNotifierProvider.value(value: locator<SettingsProvider>()),
        ChangeNotifierProvider.value(value: locator<MotivationProvider>()),
        ChangeNotifierProvider.value(value: locator<FavoritesProvider>()),
        ChangeNotifierProvider.value(value: locator<NotificationsProvider>()),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, settingsProvider, _) {
          final font = settingsProvider.mapToThemeFontFamily(settingsProvider.fontFamily);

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
            navigatorKey: locator<GlobalKey<NavigatorState>>(),
            debugShowCheckedModeBanner: false,
            title: "Motivation App",
            theme: lightTheme,
            darkTheme: darkTheme,
            themeMode: settingsProvider.effectiveThemeMode,
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(settingsProvider.textScale)),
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
