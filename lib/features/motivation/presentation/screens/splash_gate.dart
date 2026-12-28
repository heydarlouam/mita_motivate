import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";

import "package:mita_motivate/core/storage/app_storage.dart";
import "package:mita_motivate/features/motivation/presentation/providers/motivation_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/settings_provider.dart";
import "package:mita_motivate/features/auth/presentation/providers/auth_provider.dart";
import "package:mita_motivate/features/auth/presentation/screens/auth_screen.dart";
import 'package:mita_motivate/features/motivation/presentation/providers/notifications_provider.dart';
import "package:mita_motivate/features/motivation/presentation/screens/notifications_onboarding_screen.dart";
import "package:provider/provider.dart";

import "../../../../core/notifications/notification_service.dart";
import "../../../../core/settings/app_launch_local_datasource.dart";
import "home_screen.dart";

import '../../../../core/services/service_locator.dart';
import 'package:mita_motivate/core/orders/orders_cache_service.dart';
import 'package:mita_motivate/core/sync/central_sync_service.dart';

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
    debugPrint('🚀 SPLASH GATE BOOT STARTED');

    final notif = context.read<NotificationService>();
    final appLaunchDS = AppLaunchLocalDataSource(locator<AppStorage>());

    final authProvider = context.read<AuthProvider>();
    var backendReachable = false;
    try {
      await authProvider.initialDeviceCheck;
      backendReachable = true;
    } catch (error) {
      // The initial Supabase request is our startup reachability probe.
      // Keep boot fully local after DNS/network/backend failure.
      debugPrint("[MITA_AUTH] initial device validation failed: $error");
      backendReachable = false;
    }
    debugPrint('[MITA_BOOT] backendReachable=$backendReachable');
    locator<CentralSyncService>().setBackendSyncAllowed(
      backendReachable && authProvider.user != null && !authProvider.deviceTransferRequired,
    );
    final userId = authProvider.user?.id;
    await locator<SettingsProvider>().setUserScope(userId);

    _seenOnboarding = appLaunchDS.loadOnboardingSeen();
    debugPrint('📱 Onboarding seen: $_seenOnboarding');

    await notif.ensureInitialized();

    final motivationProvider = locator<MotivationProvider>();
    debugPrint('📦 Loading categories from local cache...');
    await motivationProvider.loadCategories(allowNetwork: backendReachable);
    debugPrint('📦 Categories ready: ${motivationProvider.categories.length}');

    // Retry only pending favorites and reminder settings. This path does
    // not refresh purchases or claim/release the account installation.
    if (userId != null && backendReachable) {
      try {
        await locator<CentralSyncService>().syncPendingDomains();
      } catch (error, stackTrace) {
        debugPrint('[MITA_SYNC][SPLASH] pending sync skipped: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    // Fetch private purchase history only after the initial auth check.
    // Guests never query orders or purchase receipts.
    if (userId != null && backendReachable) {
      try {
        await locator<OrdersCacheService>().refreshAndMerge();
      } catch (error, stackTrace) {
        debugPrint('[MITA_ORDERS_CACHE] startup refresh failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    await motivationProvider.loadRecommendationItems(allowNetwork: backendReachable);

    if (mounted) setState(() => _ready = true);

    if (await notif.isPermissionGranted()) {
      debugPrint('🔔 Rescheduling notifications...');
      final notificationsProvider = locator<NotificationsProvider>();
      await notificationsProvider.reschedule();
    }

    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) notif.openPendingNotification();
      });
    }

    debugPrint('🚀 SPLASH GATE BOOT FINISHED');
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const _SplashScreen();

    if (context.watch<AuthProvider>().deviceTransferRequired) return const AuthScreen();

    if (!_seenOnboarding) return const NotificationsOnboardingScreen();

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
