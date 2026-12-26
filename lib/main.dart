import "dart:async";
import "dart:convert";
import "dart:math";

import "package:codeskop_tracker/codeskop_tracker.dart";

import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "core/theme/neumorphic_theme_data.dart";
import "core/sync/central_sync_service.dart";
import "core/engagement/engagement_repository.dart";
import "core/navigation/slow_material_page_route.dart";
import "package:supabase_flutter/supabase_flutter.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:flutter_secure_storage/flutter_secure_storage.dart";
import "package:uuid/uuid.dart";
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
import 'core/orders/orders_cache_service.dart';
import 'core/notifications/notification_service.dart';

void main() {
  Codeskop.runGuarded(() async {
    await Codeskop.init(
      apiKey: const String.fromEnvironment(
        "CODESKOP_API_KEY",
        defaultValue: kReleaseMode
            ? "cs_live_pk_TuxPCLBmFQdXYe2"
            : "cs_test_pk_qcTMGUVacL63v1Tb",
      ),
      endpoint: "https://api.codeskop.com",
    );

    final preferences = await SharedPreferences.getInstance();
    const installationKey = 'mita_installation_id_v1';
    var installationId = preferences.getString(installationKey);
    if (installationId == null || installationId.length < 16) {
      installationId = const Uuid().v4();
      await preferences.setString(installationKey, installationId);
    }

    const secureStorage = FlutterSecureStorage();
    const deviceTokenKey = 'mita_device_token_v1';
    var deviceToken = await secureStorage.read(key: deviceTokenKey);
    if (deviceToken == null || deviceToken.length < 32) {
      final random = Random.secure();
      deviceToken = base64UrlEncode(List<int>.generate(48, (_) => random.nextInt(256))).replaceAll('=', '');
      await secureStorage.write(key: deviceTokenKey, value: deviceToken);
    }

    await Supabase.initialize(
      headers: {
        'x-mita-installation-id': installationId,
        'x-mita-device-token': deviceToken,
      },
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
  });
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
            onUserChanged: (userId) async {
              await Future.wait([
                locator<SettingsProvider>().setUserScope(userId),
                locator<NotificationsProvider>().setUserScope(userId),
              ]);
              if (userId != null) {
                await locator<EngagementRepository>().migrateGuestEventsToUser(userId);
                try {
                  await locator<OrdersCacheService>().refreshAndMerge();
                } catch (error, stackTrace) {
                  debugPrint('[MITA_ORDERS_CACHE] account-change refresh failed: $error');
                  debugPrintStack(stackTrace: stackTrace);
                }
              }
            },
          ),
        ),
        Provider<NotificationService>.value(value: locator<NotificationService>()),
        ChangeNotifierProvider.value(value: locator<CentralSyncService>()),
        ChangeNotifierProvider.value(value: locator<SettingsProvider>()),
        ChangeNotifierProvider.value(value: locator<MotivationProvider>()),
        ChangeNotifierProvider.value(value: locator<FavoritesProvider>()),
        ChangeNotifierProvider.value(value: locator<NotificationsProvider>()),
        ChangeNotifierProvider.value(value: locator<UserActivityProvider>()),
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
          final neumorphicColors = isNeumorphicDark ? NeumorphicThemeData.dark : NeumorphicThemeData.light;
          final neumorphicBg = neumorphicColors.background;
          final neumorphicDarkShadow = neumorphicColors.darkShadow;
          final neumorphicLightShadow = neumorphicColors.lightShadow;
          final keepOriginalTheme = settingsProvider.paletteId == "classic" && settingsProvider.sectionColors.isEmpty && !isNeumorphic;
          final neumorphicShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));
          final neumorphicInputBorder = OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          );
          final lightBase = ColorScheme.fromSeed(seedColor: settingsProvider.paletteSeedColor, brightness: Brightness.light);
          final darkBase = ColorScheme.fromSeed(seedColor: settingsProvider.paletteSeedColor, brightness: Brightness.dark);
          ColorScheme buildScheme(ColorScheme base, {required bool dark}) {
            if (isNeumorphic) {
              return base.copyWith(
                primary: neumorphicColors.accent,
                secondary: neumorphicColors.accent,
                tertiary: neumorphicColors.accent,
                surface: neumorphicBg,
                onSurface: neumorphicColors.text,
                onSurfaceVariant: neumorphicColors.mutedText,
                onPrimary: neumorphicBg,
                onSecondary: neumorphicBg,
                onTertiary: neumorphicBg,
                outline: neumorphicDarkShadow,
                outlineVariant: neumorphicDarkShadow,
              );
            }
            return base.copyWith(
              primary: buttonColor,
              secondary: iconColor,
              tertiary: iconColor,
              surface: dark ? cardColor.withValues(alpha: 0.16) : cardColor,
              onSurface: dark ? Colors.white : textColor,
              onPrimary: Colors.white,
            );
          }

          final lightTheme = ThemeData(
            extensions: isNeumorphic ? [(isNeumorphicDark ? NeumorphicThemeData.dark : NeumorphicThemeData.light)] : const <ThemeExtension<dynamic>>[],
            useMaterial3: true,
            colorScheme: keepOriginalTheme ? lightBase : buildScheme(lightBase, dark: false),
            scaffoldBackgroundColor: isNeumorphic ? neumorphicBg : (keepOriginalTheme ? null : bgColor),
            cardColor: isNeumorphic ? neumorphicBg : (keepOriginalTheme ? null : cardColor),
            iconTheme: isNeumorphic ? IconThemeData(color: neumorphicColors.mutedText) : (keepOriginalTheme ? null : IconThemeData(color: iconColor)),
            appBarTheme: isNeumorphic ? AppBarTheme(backgroundColor: neumorphicBg, foregroundColor: isNeumorphicDark ? NeumorphicThemeData.dark.text : NeumorphicThemeData.light.text, elevation: 0, surfaceTintColor: Colors.transparent) : (settingsProvider.paletteId == "classic" && !settingsProvider.sectionColors.containsKey("appBar") ? const AppBarTheme() : AppBarTheme(backgroundColor: appBarColor, foregroundColor: Colors.white, iconTheme: const IconThemeData(color: Colors.white))),
            navigationBarTheme: isNeumorphic ? NavigationBarThemeData(backgroundColor: neumorphicBg, elevation: 0, indicatorColor: neumorphicColors.accent.withValues(alpha: 0.18)) : (settingsProvider.paletteId == "classic" && !settingsProvider.sectionColors.containsKey("navigation") ? const NavigationBarThemeData() : NavigationBarThemeData(backgroundColor: navColor, indicatorColor: buttonColor.withValues(alpha: 0.18), iconTheme: WidgetStatePropertyAll(IconThemeData(color: iconColor)))),
            elevatedButtonTheme: isNeumorphic
                ? ElevatedButtonThemeData(style: ElevatedButton.styleFrom(
                    backgroundColor: neumorphicBg,
                    foregroundColor: neumorphicColors.accent,
                    shape: neumorphicShape,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    elevation: 5,
                    shadowColor: neumorphicDarkShadow,
                  ))
                : (keepOriginalTheme
                    ? const ElevatedButtonThemeData()
                    : ElevatedButtonThemeData(style: ElevatedButton.styleFrom(backgroundColor: buttonColor, foregroundColor: Colors.white))),
            cardTheme: isNeumorphic ? CardThemeData(
              color: neumorphicBg,
              elevation: 0,
              margin: EdgeInsets.zero,
              shape: neumorphicShape,
              surfaceTintColor: Colors.transparent,
            ) : null,
            inputDecorationTheme: isNeumorphic ? InputDecorationTheme(
              filled: true,
              fillColor: Colors.transparent,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              border: neumorphicInputBorder,
              enabledBorder: neumorphicInputBorder,
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: neumorphicColors.accent, width: 1.5),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: isNeumorphicDark ? const Color(0xFFFF8A80) : Colors.redAccent),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: isNeumorphicDark ? const Color(0xFFFF8A80) : Colors.redAccent, width: 1.5),
              ),
            ) : null,
            outlinedButtonTheme: isNeumorphic ? OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                backgroundColor: neumorphicBg,
                foregroundColor: neumorphicColors.text,
                side: BorderSide.none,
                shape: neumorphicShape,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                elevation: 3,
                shadowColor: neumorphicDarkShadow,
              ),
            ) : null,
            filledButtonTheme: isNeumorphic ? FilledButtonThemeData(
              style: FilledButton.styleFrom(
                backgroundColor: neumorphicBg,
                foregroundColor: neumorphicColors.accent,
                shape: neumorphicShape,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                elevation: 5,
                shadowColor: neumorphicDarkShadow,
              ),
            ) : null,
            textButtonTheme: isNeumorphic ? TextButtonThemeData(
              style: TextButton.styleFrom(
                foregroundColor: neumorphicColors.accent,
                shape: neumorphicShape,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ) : null,
            dialogTheme: isNeumorphic ? DialogThemeData(
              backgroundColor: neumorphicBg,
              surfaceTintColor: Colors.transparent,
              elevation: 8,
              shadowColor: neumorphicDarkShadow,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
            ) : null,
            bottomSheetTheme: isNeumorphic ? BottomSheetThemeData(
              backgroundColor: neumorphicBg,
              modalBackgroundColor: neumorphicBg,
              surfaceTintColor: Colors.transparent,
              elevation: 8,
              modalElevation: 8,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              ),
              showDragHandle: true,
              dragHandleColor: neumorphicColors.mutedText,
            ) : null,
            popupMenuTheme: isNeumorphic ? PopupMenuThemeData(
              color: neumorphicBg,
              surfaceTintColor: Colors.transparent,
              elevation: 8,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              textStyle: TextStyle(color: neumorphicColors.text),
            ) : null,
            iconButtonTheme: isNeumorphic ? IconButtonThemeData(
              style: IconButton.styleFrom(
                foregroundColor: neumorphicColors.mutedText,
                backgroundColor: neumorphicBg,
                shape: const CircleBorder(),
                padding: const EdgeInsets.all(10),
              ),
            ) : null,
            listTileTheme: isNeumorphic ? ListTileThemeData(
              iconColor: neumorphicColors.mutedText,
              textColor: neumorphicColors.text,
              shape: neumorphicShape,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            ) : null,
            chipTheme: isNeumorphic ? ChipThemeData(
              backgroundColor: neumorphicBg,
              selectedColor: neumorphicColors.accent.withValues(alpha: 0.16),
              side: BorderSide.none,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              labelStyle: TextStyle(color: neumorphicColors.text, fontWeight: FontWeight.w600),
              secondaryLabelStyle: TextStyle(color: neumorphicColors.accent),
              elevation: 3,
              pressElevation: 1,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            ) : null,
            switchTheme: isNeumorphic ? SwitchThemeData(
              thumbColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? neumorphicColors.accent : neumorphicColors.mutedText),
              trackColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected)
                    ? neumorphicColors.accent.withValues(alpha: 0.28)
                    : neumorphicDarkShadow.withValues(alpha: 0.55)),
              trackOutlineColor: WidgetStatePropertyAll(neumorphicDarkShadow.withValues(alpha: 0.35)),
            ) : null,
            checkboxTheme: isNeumorphic ? CheckboxThemeData(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
              fillColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? neumorphicColors.accent : neumorphicBg),
              checkColor: WidgetStatePropertyAll(neumorphicBg),
              side: BorderSide(color: neumorphicColors.mutedText),
            ) : null,
            radioTheme: isNeumorphic ? RadioThemeData(
              fillColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? neumorphicColors.accent : neumorphicColors.mutedText),
            ) : null,
            dividerTheme: isNeumorphic ? DividerThemeData(
              color: Color.lerp(neumorphicLightShadow, neumorphicDarkShadow, 0.45)!,
              thickness: 1,
              space: 1,
            ) : null,
            sliderTheme: isNeumorphic ? SliderThemeData(
              activeTrackColor: neumorphicColors.accent,
              inactiveTrackColor: neumorphicDarkShadow.withValues(alpha: 0.65),
              thumbColor: neumorphicColors.accent,
              overlayColor: neumorphicColors.accent.withValues(alpha: 0.12),
              trackHeight: 4,
            ) : null,
            progressIndicatorTheme: isNeumorphic ? ProgressIndicatorThemeData(
              color: neumorphicColors.accent,
              linearTrackColor: Color.lerp(neumorphicBg, neumorphicDarkShadow, 0.65),
            ) : null,
            floatingActionButtonTheme: isNeumorphic ? FloatingActionButtonThemeData(
              backgroundColor: neumorphicBg,
              foregroundColor: neumorphicColors.accent,
              elevation: 6,
              focusElevation: 7,
              hoverElevation: 7,
              shape: const CircleBorder(),
            ) : null,
            snackBarTheme: isNeumorphic ? SnackBarThemeData(
              backgroundColor: neumorphicBg,
              contentTextStyle: TextStyle(color: neumorphicColors.text),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 8,
            ) : null,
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
            scaffoldBackgroundColor: isNeumorphic ? neumorphicBg : (keepOriginalTheme ? null : bgColor.withValues(alpha: 0.18)),
            cardColor: isNeumorphic ? neumorphicBg : (keepOriginalTheme ? null : cardColor.withValues(alpha: 0.16)),
            iconTheme: isNeumorphic ? IconThemeData(color: neumorphicColors.mutedText) : (keepOriginalTheme ? null : IconThemeData(color: iconColor)),
            appBarTheme: isNeumorphic ? AppBarTheme(backgroundColor: neumorphicBg, foregroundColor: NeumorphicThemeData.dark.text, elevation: 0, surfaceTintColor: Colors.transparent) : (settingsProvider.paletteId == "classic" && !settingsProvider.sectionColors.containsKey("appBar") ? const AppBarTheme() : AppBarTheme(backgroundColor: appBarColor, foregroundColor: Colors.white, iconTheme: const IconThemeData(color: Colors.white))),
            navigationBarTheme: isNeumorphic ? NavigationBarThemeData(backgroundColor: neumorphicBg, elevation: 0, indicatorColor: neumorphicColors.accent.withValues(alpha: 0.22)) : (settingsProvider.paletteId == "classic" && !settingsProvider.sectionColors.containsKey("navigation") ? const NavigationBarThemeData() : NavigationBarThemeData(backgroundColor: navColor, indicatorColor: buttonColor.withValues(alpha: 0.24), iconTheme: WidgetStatePropertyAll(IconThemeData(color: iconColor)))),
            elevatedButtonTheme: isNeumorphic
                ? ElevatedButtonThemeData(style: ElevatedButton.styleFrom(
                    backgroundColor: neumorphicBg,
                    foregroundColor: neumorphicColors.accent,
                    shape: neumorphicShape,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    elevation: 5,
                    shadowColor: neumorphicDarkShadow,
                  ))
                : ElevatedButtonThemeData(style: ElevatedButton.styleFrom(backgroundColor: buttonColor, foregroundColor: Colors.white)),
            cardTheme: isNeumorphic ? CardThemeData(
              color: neumorphicBg,
              elevation: 0,
              margin: EdgeInsets.zero,
              shape: neumorphicShape,
              surfaceTintColor: Colors.transparent,
            ) : null,
            inputDecorationTheme: isNeumorphic ? InputDecorationTheme(
              filled: true,
              fillColor: Colors.transparent,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              border: neumorphicInputBorder,
              enabledBorder: neumorphicInputBorder,
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: neumorphicColors.accent, width: 1.5),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: isNeumorphicDark ? const Color(0xFFFF8A80) : Colors.redAccent),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: isNeumorphicDark ? const Color(0xFFFF8A80) : Colors.redAccent, width: 1.5),
              ),
            ) : null,
            outlinedButtonTheme: isNeumorphic ? OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                backgroundColor: neumorphicBg,
                foregroundColor: neumorphicColors.text,
                side: BorderSide.none,
                shape: neumorphicShape,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                elevation: 3,
                shadowColor: neumorphicDarkShadow,
              ),
            ) : null,
            filledButtonTheme: isNeumorphic ? FilledButtonThemeData(
              style: FilledButton.styleFrom(
                backgroundColor: neumorphicBg,
                foregroundColor: neumorphicColors.accent,
                shape: neumorphicShape,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                elevation: 5,
                shadowColor: neumorphicDarkShadow,
              ),
            ) : null,
            textButtonTheme: isNeumorphic ? TextButtonThemeData(
              style: TextButton.styleFrom(
                foregroundColor: neumorphicColors.accent,
                shape: neumorphicShape,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ) : null,
            dialogTheme: isNeumorphic ? DialogThemeData(
              backgroundColor: neumorphicBg,
              surfaceTintColor: Colors.transparent,
              elevation: 8,
              shadowColor: neumorphicDarkShadow,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
            ) : null,
            bottomSheetTheme: isNeumorphic ? BottomSheetThemeData(
              backgroundColor: neumorphicBg,
              modalBackgroundColor: neumorphicBg,
              surfaceTintColor: Colors.transparent,
              elevation: 8,
              modalElevation: 8,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              ),
              showDragHandle: true,
              dragHandleColor: neumorphicColors.mutedText,
            ) : null,
            popupMenuTheme: isNeumorphic ? PopupMenuThemeData(
              color: neumorphicBg,
              surfaceTintColor: Colors.transparent,
              elevation: 8,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              textStyle: TextStyle(color: neumorphicColors.text),
            ) : null,
            iconButtonTheme: isNeumorphic ? IconButtonThemeData(
              style: IconButton.styleFrom(
                foregroundColor: neumorphicColors.mutedText,
                backgroundColor: neumorphicBg,
                shape: const CircleBorder(),
                padding: const EdgeInsets.all(10),
              ),
            ) : null,
            chipTheme: isNeumorphic ? ChipThemeData(
              backgroundColor: neumorphicBg,
              selectedColor: neumorphicColors.accent.withValues(alpha: 0.20),
              side: BorderSide.none,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              labelStyle: TextStyle(color: neumorphicColors.text, fontWeight: FontWeight.w600),
              secondaryLabelStyle: TextStyle(color: neumorphicColors.accent),
              elevation: 3,
              pressElevation: 1,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            ) : null,
            switchTheme: isNeumorphic ? SwitchThemeData(
              thumbColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? neumorphicColors.accent : neumorphicColors.mutedText),
              trackColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected)
                    ? neumorphicColors.accent.withValues(alpha: 0.32)
                    : neumorphicDarkShadow.withValues(alpha: 0.72)),
              trackOutlineColor: WidgetStatePropertyAll(neumorphicDarkShadow.withValues(alpha: 0.45)),
            ) : null,
            checkboxTheme: isNeumorphic ? CheckboxThemeData(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
              fillColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? neumorphicColors.accent : neumorphicBg),
              checkColor: WidgetStatePropertyAll(neumorphicBg),
              side: BorderSide(color: neumorphicColors.mutedText),
            ) : null,
            radioTheme: isNeumorphic ? RadioThemeData(
              fillColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? neumorphicColors.accent : neumorphicColors.mutedText),
            ) : null,
            listTileTheme: isNeumorphic ? ListTileThemeData(
              iconColor: neumorphicColors.mutedText,
              textColor: neumorphicColors.text,
              shape: neumorphicShape,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            ) : null,
            dividerTheme: isNeumorphic ? DividerThemeData(
              color: neumorphicDarkShadow.withValues(alpha: isNeumorphicDark ? 0.55 : 0.45),
              thickness: 1,
              space: 1,
            ) : null,
            sliderTheme: isNeumorphic ? SliderThemeData(
              activeTrackColor: neumorphicColors.accent,
              inactiveTrackColor: neumorphicDarkShadow.withValues(alpha: 0.65),
              thumbColor: neumorphicColors.accent,
              overlayColor: neumorphicColors.accent.withValues(alpha: 0.12),
              trackHeight: 4,
            ) : null,
            progressIndicatorTheme: isNeumorphic ? ProgressIndicatorThemeData(
              color: neumorphicColors.accent,
              linearTrackColor: neumorphicDarkShadow.withValues(alpha: 0.5),
            ) : null,
            floatingActionButtonTheme: isNeumorphic ? FloatingActionButtonThemeData(
              backgroundColor: neumorphicBg,
              foregroundColor: neumorphicColors.accent,
              elevation: 6,
              focusElevation: 7,
              hoverElevation: 7,
              shape: const CircleBorder(),
            ) : null,
            snackBarTheme: isNeumorphic ? SnackBarThemeData(
              backgroundColor: neumorphicBg,
              contentTextStyle: TextStyle(color: neumorphicColors.text),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 8,
            ) : null,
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
