

import "package:flutter/material.dart";
import "core/navigation/slow_material_page_route.dart";
import "package:media_kit/media_kit.dart";
import "package:supabase_flutter/supabase_flutter.dart";
import "features/auth/presentation/providers/auth_provider.dart";
import "features/auth/presentation/screens/password_recovery_screen.dart";

import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/notifications_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/settings_provider.dart";
import "package:provider/provider.dart";

import "features/motivation/presentation/providers/motivation_provider.dart";
import "features/motivation/presentation/providers/user_activity_provider.dart";

import "features/motivation/presentation/screens/splash_gate.dart";


import 'core/services/service_locator.dart';

import 'core/notifications/notification_service.dart';


void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await Supabase.initialize(
    url: const String.fromEnvironment(
      "SUPABASE_URL",
      defaultValue: "https://uayydykiiwydqecussvf.supabase.co",
    ),
    publishableKey: const String.fromEnvironment(
      "SUPABASE_PUBLISHABLE_KEY",
      defaultValue: "sb_publishable_aAQiHiSCvCNXB17TVTPQZQ_od8IR39b",
    ),
  );
  await setupLocator();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(
          lazy: false,
          create: (_) => AuthProvider(
            onPasswordRecovery: () {
              locator<GlobalKey<NavigatorState>>().currentState?.push(
                SlowMaterialPageRoute(builder: (_) => const PasswordRecoveryScreen()),
              );
            },
          ),
        ),
        Provider<NotificationService>.value(value: locator<NotificationService>()),
        ChangeNotifierProvider.value(value: locator<SettingsProvider>()),
        ChangeNotifierProvider.value(value: locator<MotivationProvider>()),
        ChangeNotifierProvider.value(value: locator<FavoritesProvider>()),
        ChangeNotifierProvider.value(value: locator<NotificationsProvider>()),
        ChangeNotifierProvider<UserActivityProvider>(create: (_) => UserActivityProvider()),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, settingsProvider, _) {
          final font = settingsProvider.mapToThemeFontFamily(settingsProvider.fontFamily);
          final seed = settingsProvider.paletteSeedColor;
          final isCustom = settingsProvider.paletteId == "custom";
          final target = settingsProvider.customPaletteTarget;
          final lightScheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light);
          final darkScheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark);
          ColorScheme applyTarget(ColorScheme scheme) {
            if (!isCustom || (target != "accent" && target != "all")) return scheme;
            return scheme.copyWith(primary: seed, secondary: seed, tertiary: seed);
          }

          final lightTheme = ThemeData(
            useMaterial3: true,
            colorScheme: applyTarget(lightScheme),
            scaffoldBackgroundColor: isCustom && (target == "background" || target == "all") ? seed.withOpacity(0.055) : null,
            cardColor: isCustom && (target == "surfaces" || target == "all") ? seed.withOpacity(0.10) : null,
            pageTransitionsTheme: const PageTransitionsTheme(
              builders: {
                TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
                TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
                TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
                TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
                TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
                TargetPlatform.fuchsia: FadeUpwardsPageTransitionsBuilder(),
              },
            ),
            fontFamily: font,
          );

          final darkTheme = ThemeData(
            useMaterial3: true,
            colorScheme: applyTarget(darkScheme),
            scaffoldBackgroundColor: isCustom && (target == "background" || target == "all") ? seed.withOpacity(0.12) : null,
            cardColor: isCustom && (target == "surfaces" || target == "all") ? seed.withOpacity(0.18) : null,
            pageTransitionsTheme: const PageTransitionsTheme(
              builders: {
                TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
                TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
                TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
                TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
                TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
                TargetPlatform.fuchsia: FadeUpwardsPageTransitionsBuilder(),
              },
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
