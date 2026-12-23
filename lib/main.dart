

import "package:flutter/material.dart";
import "core/theme/neumorphic_theme_data.dart";
import "package:flutter_neumorphism_ui/flutter_neumorphism_ui.dart";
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
          final bgColor = settingsProvider.sectionColor("background");
          final appBarColor = settingsProvider.sectionColor("appBar");
          final navColor = settingsProvider.sectionColor("navigation");
          final cardColor = settingsProvider.sectionColor("cards");
          final buttonColor = settingsProvider.sectionColor("buttons");
          final iconColor = settingsProvider.sectionColor("icons");
          final textColor = settingsProvider.sectionColor("text");
          final isNeumorphic = settingsProvider.isNeumorphicTheme;
          final isNeumorphicDark = settingsProvider.isNeumorphicDark;
          final neumorphicBg = isNeumorphicDark ? const Color(0xFF252A32) : const Color(0xFFE8EDF2);
          final neumorphicLightShadow = isNeumorphicDark ? const Color(0xFF343B47) : Colors.white;
          final neumorphicDarkShadow = isNeumorphicDark ? const Color(0xFF171B22) : const Color(0xFFB8C0CC);
          final keepOriginalTheme = settingsProvider.paletteId == "classic" && settingsProvider.sectionColors.isEmpty && !isNeumorphic;
          final lightBase = ColorScheme.fromSeed(seedColor: settingsProvider.paletteSeedColor, brightness: Brightness.light);
          final darkBase = ColorScheme.fromSeed(seedColor: settingsProvider.paletteSeedColor, brightness: Brightness.dark);
          ColorScheme buildScheme(ColorScheme base, {required bool dark}) => base.copyWith(
            primary: buttonColor,
            secondary: iconColor,
            tertiary: iconColor,
            surface: dark ? cardColor.withValues(alpha: 0.16) : cardColor,
            onSurface: dark ? Colors.white : textColor,
            onPrimary: Colors.white,
          );

          final lightTheme = ThemeData(
            extensions: isNeumorphic ? [(isNeumorphicDark ? NeumorphicThemeData.dark : NeumorphicThemeData.light)] : const <ThemeExtension<dynamic>>[],
            useMaterial3: true,
            colorScheme: keepOriginalTheme ? lightBase : buildScheme(lightBase, dark: false),
            scaffoldBackgroundColor: isNeumorphic ? neumorphicBg : (keepOriginalTheme ? null : bgColor),
            cardColor: isNeumorphic ? neumorphicBg : (keepOriginalTheme ? null : cardColor),
            iconTheme: keepOriginalTheme ? null : IconThemeData(color: iconColor),
            appBarTheme: isNeumorphic ? AppBarTheme(backgroundColor: neumorphicBg, foregroundColor: isNeumorphicDark ? NeumorphicThemeData.dark.text : NeumorphicThemeData.light.text, elevation: 0, surfaceTintColor: Colors.transparent) : (settingsProvider.paletteId == "classic" && !settingsProvider.sectionColors.containsKey("appBar") ? const AppBarTheme() : AppBarTheme(backgroundColor: appBarColor, foregroundColor: Colors.white, iconTheme: const IconThemeData(color: Colors.white))),
            navigationBarTheme: isNeumorphic ? NavigationBarThemeData(backgroundColor: neumorphicBg, elevation: 0, indicatorColor: (isNeumorphicDark ? NeumorphicThemeData.dark : NeumorphicThemeData.light).accent.withValues(alpha: 0.18)) : (settingsProvider.paletteId == "classic" && !settingsProvider.sectionColors.containsKey("navigation") ? const NavigationBarThemeData() : NavigationBarThemeData(backgroundColor: navColor, indicatorColor: buttonColor.withValues(alpha: 0.18), iconTheme: WidgetStatePropertyAll(IconThemeData(color: iconColor)))),
            elevatedButtonTheme: keepOriginalTheme ? const ElevatedButtonThemeData() : ElevatedButtonThemeData(style: ElevatedButton.styleFrom(backgroundColor: buttonColor, foregroundColor: Colors.white)),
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
            extensions: isNeumorphic ? [isNeumorphicDark ? NeumorphicThemeData.dark : NeumorphicThemeData.light] : const <ThemeExtension<dynamic>>[],
            useMaterial3: true,
            colorScheme: keepOriginalTheme ? darkBase : buildScheme(darkBase, dark: true),
            scaffoldBackgroundColor: isNeumorphic ? neumorphicBg : (keepOriginalTheme ? null : bgColor.withOpacity(0.18)),
            cardColor: isNeumorphic ? neumorphicBg : (keepOriginalTheme ? null : cardColor.withOpacity(0.16)),
            iconTheme: keepOriginalTheme ? null : IconThemeData(color: iconColor),
            appBarTheme: isNeumorphic ? AppBarTheme(backgroundColor: neumorphicBg, foregroundColor: NeumorphicThemeData.dark.text, elevation: 0, surfaceTintColor: Colors.transparent) : (settingsProvider.paletteId == "classic" && !settingsProvider.sectionColors.containsKey("appBar") ? const AppBarTheme() : AppBarTheme(backgroundColor: appBarColor, foregroundColor: Colors.white, iconTheme: const IconThemeData(color: Colors.white))),
            navigationBarTheme: isNeumorphic ? NavigationBarThemeData(backgroundColor: neumorphicBg, elevation: 0, indicatorColor: NeumorphicThemeData.dark.accent.withValues(alpha: 0.22)) : (settingsProvider.paletteId == "classic" && !settingsProvider.sectionColors.containsKey("navigation") ? const NavigationBarThemeData() : NavigationBarThemeData(backgroundColor: navColor, indicatorColor: buttonColor.withValues(alpha: 0.24), iconTheme: WidgetStatePropertyAll(IconThemeData(color: iconColor))));
            elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(backgroundColor: buttonColor, foregroundColor: Colors.white)),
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
