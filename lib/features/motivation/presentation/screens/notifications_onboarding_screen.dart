import "package:flutter/material.dart";
import "package:flutter/foundation.dart";
import "package:mita_motivate/core/monitoring/mita_error_reporter.dart";
import "package:mita_motivate/core/notifications/notification_service.dart";
import "package:mita_motivate/core/services/service_locator.dart";
import "package:mita_motivate/core/settings/app_launch_local_datasource.dart";
import "package:mita_motivate/core/storage/app_storage.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";
import "package:mita_motivate/features/motivation/presentation/providers/notifications_provider.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:provider/provider.dart";

import "home_screen.dart";

class NotificationsOnboardingScreen extends StatefulWidget {
  const NotificationsOnboardingScreen({super.key});

  @override
  State<NotificationsOnboardingScreen> createState() =>
      _NotificationsOnboardingScreenState();
}

class _NotificationsOnboardingScreenState
    extends State<NotificationsOnboardingScreen> with WidgetsBindingObserver {
  late final PageController _controller;
  int _index = 0;
  bool _busy = false;
  bool _finishing = false;
  bool? _exactAlarmGranted;
  bool _waitingForExactAlarmSettings = false;
  bool get _hasAndroidPermissionSteps => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _hasExactAlarmStep => _hasAndroidPermissionSteps;
  bool get _hasBatteryStep => _hasAndroidPermissionSteps;
  int get _pageCount => _hasAndroidPermissionSteps ? 4 : 2;
  bool get _isLast => _index == _pageCount - 1;

  @override
  void initState() {
    super.initState();
    _controller = PageController();
    WidgetsBinding.instance.addObserver(this);
    if (_hasExactAlarmStep) _refreshExactAlarmStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshExactAlarmStatus(advanceWhenGranted: true);
    }
  }

  Future<void> _refreshExactAlarmStatus({bool advanceWhenGranted = false}) async {
    final granted = await context.read<NotificationService>().canScheduleExactAlarms();
    if (!mounted) return;
    final shouldAdvance = advanceWhenGranted &&
        _waitingForExactAlarmSettings &&
        granted &&
        _index == 2;
    setState(() {
      _exactAlarmGranted = granted;
      if (shouldAdvance) _waitingForExactAlarmSettings = false;
    });
    if (shouldAdvance) await _goNext();
  }

  Future<void> _goNext() async {
    if (_isLast) {
      await _finish();
      return;
    }
    await _controller.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _requestNotifications() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final service = context.read<NotificationService>();
      final granted = await service.requestPermission();
      if (granted && mounted) {
        await context.read<NotificationsProvider>().reschedule();
      }
    } catch (error, stackTrace) {
      MitaErrorReporter.report('onboarding_notification_permission', stackTrace);
      // Permission is optional. Continue even if the platform request fails.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (_hasExactAlarmStep) {
      await _goNext();
    } else {
      await _finish();
    }
  }

  Future<void> _requestExactAlarmAccess() async {
    if (_busy) return;
    if (_exactAlarmGranted == true) {
      await _goNext();
      return;
    }
    setState(() {
      _busy = true;
      _waitingForExactAlarmSettings = true;
    });
    try {
      await context.read<NotificationService>().requestExactAlarmPermission();
      if (!mounted) return;
      // If access was already granted (or the platform does not require it),
      // continue immediately. Otherwise wait for the Settings return callback.
      final granted = await context.read<NotificationService>().canScheduleExactAlarms();
      if (!mounted) return;
      if (granted) {
        setState(() {
          _exactAlarmGranted = true;
          _waitingForExactAlarmSettings = false;
        });
        await _goNext();
      } else {
        setState(() => _exactAlarmGranted = false);
      }
    } catch (error, stackTrace) {
      MitaErrorReporter.report('onboarding_exact_alarm_permission', stackTrace);
      _waitingForExactAlarmSettings = false;
      // Exact scheduling is optional; inexact reminders remain available.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _skipExactAlarmStep() async {
    if (_busy) return;
    await _goNext();
  }

  Future<void> _requestBatteryAccess() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await context
          .read<NotificationService>()
          .requestBatteryOptimizationExemption();
    } catch (error, stackTrace) {
      MitaErrorReporter.report('onboarding_battery_optimization', stackTrace);
      // This is optional and must never block the user from entering the app.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _finish();
  }

  Future<void> _finish() async {
    if (_finishing) return;
    _finishing = true;
    final appLaunchDS = AppLaunchLocalDataSource(locator<AppStorage>());
    await appLaunchDS.saveOnboardingSeen(true);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final neumorphic = theme.extension<NeumorphicThemeData>();
    final textColor = neumorphic?.text ?? theme.colorScheme.onSurface;
    final mutedColor = neumorphic?.mutedText ?? theme.colorScheme.onSurfaceVariant;
    final accent = neumorphic?.accent ?? theme.colorScheme.primary;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: List.generate(_pageCount, (index) {
                          final active = index == _index;
                          return Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              height: 4,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              decoration: BoxDecoration(
                                color: active
                                    ? accent
                                    : mutedColor.withValues(alpha: 0.28),
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                    const SizedBox(width: 12),
                    TextButton(
                      onPressed: _busy ? null : _finish,
                      child: const Text("رد کردن"),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _controller,
                  physics: const NeverScrollableScrollPhysics(),
                  onPageChanged: (value) => setState(() => _index = value),
                  children: [
                    _OnboardingStep(
                      icon: Icons.notifications_active_rounded,
                      title: "یادآوری‌ها، درست سر وقت",
                      description:
                          "Mita می‌تواند در زمان‌هایی که خودت انتخاب می‌کنی، جملات انگیزشی و یادآوری‌های روزانه را به تو نشان دهد.",
                      accent: accent,
                      textColor: textColor,
                      mutedColor: mutedColor,
                    ),
                    _OnboardingStep(
                      icon: Icons.notifications_outlined,
                      title: "اجازه نمایش اعلان‌ها",
                      description:
                          "برای دیدن یادآوری‌ها حتی وقتی برنامه بسته است، اجازه اعلان‌ها را فعال کن. این دسترسی اختیاری است و هر زمان خواستی می‌توانی آن را تغییر بدهی.",
                      accent: accent,
                      textColor: textColor,
                      mutedColor: mutedColor,
                    ),
                    if (_hasExactAlarmStep)
                      _OnboardingStep(
                        icon: Icons.alarm_on_rounded,
                        title: "زمان‌بندی دقیق یادآوری‌ها",
                        description:
                            _exactAlarmGranted == true
                                ? "دسترسی زمان‌بندی دقیق فعال است. یادآوری‌های Mita می‌توانند با دقت بیشتری در زمان انتخابی ثبت شوند."
                                : "برای اینکه اندروید یادآوری‌ها را تا حد امکان نزدیک به ساعت انتخابی اجرا کند، دسترسی «هشدارها و یادآورهای دقیق» را فعال کن. با رد کردن این مرحله، یادآورها همچنان با زمان‌بندی تقریبی کار می‌کنند.",
                        accent: accent,
                        textColor: textColor,
                        mutedColor: mutedColor,
                      ),
                    if (_hasBatteryStep)
                      _OnboardingStep(
                        icon: Icons.battery_saver_rounded,
                        title: "تحویل مطمئن‌تر یادآوری‌ها",
                        description:
                            "حالت ذخیره باتری و محدودیت فعالیت پس‌زمینه ممکن است بعضی یادآوری‌ها را به تأخیر بیندازد. در صورت تمایل، اجازه بده Mita از محدودیت بهینه‌سازی باتری مستثنا شود. این گزینه اجباری نیست.",
                        accent: accent,
                        textColor: textColor,
                        mutedColor: mutedColor,
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_index == 0)
                      NeumorphicActionButton(
                        onPressed: _busy ? null : _goNext,
                        child: const Text("ادامه"),
                      )
                    else if (_index == 1) ...[
                      NeumorphicActionButton(
                        onPressed: _busy ? null : _requestNotifications,
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text("فعال‌سازی اعلان‌ها"),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => _hasBatteryStep ? _goNext() : _finish(),
                        child: const Text("فعلاً نه"),
                      ),
                    ] else if (_hasExactAlarmStep && _index == 2) ...[
                      NeumorphicActionButton(
                        onPressed: _busy
                            ? null
                            : (_exactAlarmGranted == true
                                ? _goNext
                                : _requestExactAlarmAccess),
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(_exactAlarmGranted == true
                                ? "ادامه"
                                : "فعال‌سازی زمان‌بندی دقیق"),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _busy ? null : _skipExactAlarmStep,
                        child: const Text("ادامه با زمان‌بندی تقریبی"),
                      ),
                    ] else ...[
                      NeumorphicActionButton(
                        onPressed: _busy ? null : _requestBatteryAccess,
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text("بررسی تنظیمات باتری"),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _busy ? null : _finish,
                        child: const Text("ادامه بدون این دسترسی"),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingStep extends StatelessWidget {
  const _OnboardingStep({
    required this.icon,
    required this.title,
    required this.description,
    required this.accent,
    required this.textColor,
    required this.mutedColor,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color accent;
  final Color textColor;
  final Color mutedColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.of(context).size;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NeumorphicSurface(
              shape: BoxShape.circle,
              width: size.height * 0.22,
              height: size.height * 0.22,
              radius: size.height * 0.11,
              depth: 10,
              padding: EdgeInsets.zero,
              child: Center(
                child: Icon(icon, size: size.height * 0.10, color: accent),
              ),
            ),
            const SizedBox(height: 34),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: textColor,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              description,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: mutedColor,
                height: 1.9,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
