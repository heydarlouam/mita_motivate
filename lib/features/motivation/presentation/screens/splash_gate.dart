import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:firebase_crashlytics/firebase_crashlytics.dart";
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

    final userId = context.read<AuthProvider>().user?.id;
    await locator<SettingsProvider>().setUserScope(userId);

    _seenOnboarding = appLaunchDS.loadOnboardingSeen();
    print('📱 Onboarding seen: $_seenOnboarding');

    await notif.ensureInitialized();

    final motivationProvider = locator<MotivationProvider>();
    print('📦 Loading categories from local cache...');
    await motivationProvider.loadCategories();
    print('📦 Categories ready: ${motivationProvider.categories.length}');

    await motivationProvider.loadRecommendationItems();

    if (mounted) setState(() => _ready = true);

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
    if (!_ready) return const _SplashScreen();

    if (!_seenOnboarding) return const NotificationsOnboardingScreen();

    return Stack(
      children: [
        const HomeScreen(),
        if (kDebugMode)
          Positioned(
            right: 16,
            bottom: 92,
            child: SafeArea(
              child: FloatingActionButton.small(
                heroTag: "crashlytics_debug_test",
                tooltip: "Crashlytics test",
                backgroundColor: Colors.deepOrange,
                foregroundColor: Colors.white,
                onPressed: _showCrashlyticsTestDialog,
                child: const Icon(Icons.bug_report),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _showCrashlyticsTestDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Crashlytics test"),
        content: const Text(
          "این ابزار فقط در نسخه Debug نمایش داده می‌شود. "
          "ابتدا خطای غیرکشنده را ثبت کن. تست Crash واقعی برنامه را می‌بندد.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("لغو"),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              await FirebaseCrashlytics.instance.recordError(
                StateError("MITA_CRASHLYTICS_NON_FATAL_TEST"),
                StackTrace.current,
                reason: "Manual non-fatal Crashlytics verification",
                fatal: false,
              );
              await FirebaseCrashlytics.instance.sendUnsentReports();
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("گزارش آزمایشی ثبت و برای ارسال صف‌بندی شد."),
                ),
              );
            },
            child: const Text("ثبت خطای آزمایشی"),
          ),
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              foregroundColor: Colors.red,
            ),
            onPressed: () async {
              Navigator.pop(dialogContext);
              await FirebaseCrashlytics.instance.setCustomKey(
                "mita_crashlytics_test",
                true,
              );
              FirebaseCrashlytics.instance.crash();
            },
            child: const Text("Crash واقعی (بستن برنامه)"),
          ),
        ],
      ),
    );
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
