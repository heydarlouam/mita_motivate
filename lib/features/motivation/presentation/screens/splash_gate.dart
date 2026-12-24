import "dart:async";

import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";

import "package:mita_motivate/core/storage/app_storage.dart";
import "package:mita_motivate/features/motivation/presentation/providers/motivation_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/settings_provider.dart";
import "package:mita_motivate/features/auth/presentation/providers/auth_provider.dart";
import 'package:mita_motivate/features/motivation/presentation/providers/notifications_provider.dart';
import "package:mita_motivate/features/motivation/presentation/screens/notifications_onboarding_screen.dart";
import "package:provider/provider.dart";

import "../../../../core/notifications/notification_service.dart";
import "../../../../core/settings/app_launch_local_datasource.dart";
import "home_screen.dart";


import '../../../../core/services/service_locator.dart';




class SplashGate extends StatefulWidget {
  const SplashGate({super.key});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _ready = false;
  bool _seenOnboarding = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    print('🚀 SPLASH GATE BOOT STARTED');

    final notif = context.read<NotificationService>();
    final appLaunchDS = AppLaunchLocalDataSource(locator<AppStorage>());

    // Apply local settings and resolve the onboarding flag before revealing
    // the first real screen. Notification plugin initialization is deferred
    // until after this frame so native startup work cannot hold the splash.
    final userId = context.read<AuthProvider>().user?.id;
    await locator<SettingsProvider>().setUserScope(userId);

    _seenOnboarding = appLaunchDS.loadOnboardingSeen();
    print('📱 Onboarding seen: $_seenOnboarding');

    if (mounted) setState(() => _ready = true);

    await notif.ensureInitialized();

    // Keep navigation lazy, but warm the separate lightweight recommendation
    // catalog in the background so the home feature works on a cold launch.
    final motivationProvider = locator<MotivationProvider>();
    // Recommendation data is warmed without blocking the first screen. Once it
    // is available locally, retry OS scheduling so legacy reminder rules can
    // resolve their text without a cloud fallback.
    final recommendationLoad = motivationProvider.loadRecommendationItems();
    unawaited(recommendationLoad.then((_) async {
      if (!mounted || !await notif.isPermissionGranted()) return;
      debugPrint('[MITA_REMINDER][BOOT] retrying local schedule after catalog cache warmup');
      try {
        await locator<NotificationsProvider>().reschedule();
      } catch (error, stackTrace) {
        debugPrint('[MITA_REMINDER][BOOT] local reschedule retry failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }));

    print('📦 Loading categories...');
    await motivationProvider.loadCategories();
    print('📦 Categories loaded: ${motivationProvider.categories.length}');

    // Only schedule reminders when the OS currently allows notifications.
    if (await notif.isPermissionGranted()) {
      print('🔔 Rescheduling notifications...');
      final notificationsProvider = locator<NotificationsProvider>();
      await notificationsProvider.reschedule();
    }

    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) notif.openPendingNotification();
      });
    }

    print('🚀 SPLASH GATE BOOT FINISHED');
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const _SplashScreen();
    }

    if (!_seenOnboarding) {
      return const NotificationsOnboardingScreen();
    }

    return const HomeScreen();
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final neumorphic = theme.extension<NeumorphicThemeData>();

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.auto_awesome, size: 54, color: neumorphic?.accent ?? scheme.primary),
        const SizedBox(height: 12),
        Text(
          "mita",
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: neumorphic?.text ?? scheme.onSurface,
          ),
        ),
        const SizedBox(height: 20),
        const SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(),
        ),
      ],
    );

    return Scaffold(
      body: Center(
        child: neumorphic == null
            ? content
            : NeumorphicSurface(
                radius: 28,
                depth: 9,
                padding: const EdgeInsets.symmetric(horizontal: 42, vertical: 36),
                child: content,
              ),
      ),
    );
  }
}

