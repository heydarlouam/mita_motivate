import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/presentation/screens/notifications_onboarding_screen.dart";
import "package:provider/provider.dart";

import "../../../../core/notifications/notification_service.dart";
import "../../data/datasources/app_launch_local_datasource.dart";
import "home_screen.dart";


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
    final notif = context.read<NotificationService>();
    final launch = context.read<AppLaunchLocalDataSource>();

    await notif.init();
    _seenOnboarding = launch.loadOnboardingSeen();

    if (mounted) {
      setState(() => _ready = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const _SplashScreen();
    }

    // فقط اولین بار نصب/اجرا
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
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome, size: 54, color: scheme.primary),
            const SizedBox(height: 12),
            const Text("mita", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator()),
          ],
        ),
      ),
    );
  }
}