import "package:flutter/foundation.dart";
import "package:mita_motivate/core/monitoring/mita_error_reporter.dart";
import "package:flutter/material.dart";
import "package:mita_motivate/core/notifications/notification_service.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";
import "package:mita_motivate/features/motivation/presentation/providers/notifications_provider.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:provider/provider.dart";

class PermissionStatusBanner extends StatefulWidget {
  const PermissionStatusBanner({super.key, this.showWhenGranted = false});

  final bool showWhenGranted;

  @override
  State<PermissionStatusBanner> createState() => _PermissionStatusBannerState();

  static Future<void> showPermissionManager(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const _PermissionManagerSheet(),
    );
  }
}

class _PermissionStatusBannerState extends State<PermissionStatusBanner>
    with WidgetsBindingObserver {
  bool? _notificationsGranted;
  bool? _exactAlarmGranted;
  bool? _batteryExempt;
  bool get _showAndroidPermissions => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final service = context.read<NotificationService>();
    try {
    final values = await Future.wait([
      service.isPermissionGranted(),
      if (_showAndroidPermissions) service.canScheduleExactAlarms(),
      if (_showAndroidPermissions) service.isBatteryOptimizationExempt(),
    ]);
    if (!mounted) return;
    setState(() {
      _notificationsGranted = values[0];
      _exactAlarmGranted = _showAndroidPermissions ? values[1] : true;
      _batteryExempt = _showAndroidPermissions ? values[2] : true;
    });
    } catch (error, stackTrace) {
      MitaErrorReporter.report('permission_status_banner_refresh', stackTrace);
      // Keep the last known permission state; a status-query failure is not
      // evidence that the operating-system permission was revoked.
    }
  }

  Future<void> _openManager() async {
    await PermissionStatusBanner.showPermissionManager(context);
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (_notificationsGranted == null ||
        (_showAndroidPermissions &&
            (_exactAlarmGranted == null || _batteryExempt == null))) {
      return const SizedBox.shrink();
    }
    final notificationsOn = _notificationsGranted!;
    final exactOn = _exactAlarmGranted ?? true;
    final batteryOn = _batteryExempt ?? true;
    if (!widget.showWhenGranted && notificationsOn && exactOn && batteryOn) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final accent = theme.extension<NeumorphicThemeData>()?.accent ?? theme.colorScheme.primary;
    final allEnabled = notificationsOn && exactOn && batteryOn;
    final title = allEnabled
        ? "مجوزهای یادآوری فعال‌اند"
        : !notificationsOn
            ? "اعلان‌ها غیرفعال‌اند"
            : !exactOn
                ? "زمان‌بندی دقیق فعال نیست"
                : "وضعیت باتری نیاز به بررسی دارد";
    final subtitle = allEnabled
        ? "وضعیت دسترسی‌های لازم برای یادآوری را از این بخش مدیریت کن."
        : !notificationsOn
            ? "برای دریافت یادآوری‌ها، دسترسی اعلان را فعال کن."
            : !exactOn
                ? "برای اجرای یادآورها نزدیک‌تر به ساعت انتخابی، دسترسی هشدار دقیق را فعال کن."
                : "برای کاهش احتمال تأخیر یادآوری‌ها، تنظیمات باتری را بررسی کن.";

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _openManager,
      child: NeumorphicSurface(
      radius: 14,
      depth: 3,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Icon(Icons.notifications_active_outlined, color: accent, size: 21),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 12,
                  runSpacing: 3,
                  children: [
                    _PermissionMiniStatus(label: "اعلان", enabled: notificationsOn),
                    if (_showAndroidPermissions) ...[
                      _PermissionMiniStatus(label: "هشدار دقیق", enabled: exactOn),
                      _PermissionMiniStatus(label: "باتری", enabled: batteryOn),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_left_rounded, color: theme.colorScheme.onSurfaceVariant),
        ],
      ),
      ),
    );
  }
}

class _PermissionMiniStatus extends StatelessWidget {
  const _PermissionMiniStatus({required this.label, required this.enabled});
  final String label;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(enabled ? Icons.check_circle : Icons.cancel_outlined, size: 13,
        color: enabled ? Colors.green : Theme.of(context).colorScheme.error),
      const SizedBox(width: 4),
      Text("$label: ${enabled ? "فعال" : "غیرفعال"}", style: Theme.of(context).textTheme.labelSmall),
    ],
  );
}

class _PermissionManagerSheet extends StatefulWidget {
  const _PermissionManagerSheet();

  @override
  State<_PermissionManagerSheet> createState() => _PermissionManagerSheetState();
}

class _PermissionManagerSheetState extends State<_PermissionManagerSheet>
    with WidgetsBindingObserver {
  bool? _notificationsGranted;
  bool? _exactAlarmGranted;
  bool? _batteryExempt;
  bool _workingNotifications = false;
  bool _workingExactAlarm = false;
  bool _workingBattery = false;
  bool get _showAndroidPermissions => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh().then((_) async {
        if (!mounted) return;
        if (_notificationsGranted == true) {
          await context.read<NotificationsProvider>().reschedule();
        }
      });
    }
  }

  Future<void> _refresh() async {
    final service = context.read<NotificationService>();
    try {
      final values = await Future.wait([
        service.isPermissionGranted(),
        if (_showAndroidPermissions) service.canScheduleExactAlarms(),
        if (_showAndroidPermissions) service.isBatteryOptimizationExempt(),
      ]);
      if (!mounted) return;
      setState(() {
        _notificationsGranted = values[0];
        _exactAlarmGranted = _showAndroidPermissions ? values[1] : true;
        _batteryExempt = _showAndroidPermissions ? values[2] : true;
      });
    } catch (error, stackTrace) {
      MitaErrorReporter.report('permission_manager_refresh', stackTrace);
      if (mounted) {
        setState(() {
          _notificationsGranted = false;
          _exactAlarmGranted = _showAndroidPermissions ? false : true;
          _batteryExempt = _showAndroidPermissions ? false : true;
        });
      }
    }
  }

  Future<void> _enableNotifications() async {
    if (_workingNotifications) return;
    setState(() => _workingNotifications = true);
    final service = context.read<NotificationService>();
    try {
      await service.requestPermission();
      // Trust the OS status after the request, not only the request method's
      // return value (older Android versions have no runtime permission
      // prompt and app-level notifications may still be disabled in Settings).
      final granted = await service.isPermissionGranted();
      if (mounted) {
        setState(() {
          _notificationsGranted = granted;
        });
      }
      if (granted && mounted) {
        await context.read<NotificationsProvider>().reschedule();
      }
    } catch (error, stackTrace) {
      MitaErrorReporter.report('permission_enable_notifications', stackTrace);
    } finally {
      if (mounted) {
        setState(() => _workingNotifications = false);
        await _refresh();
      }
    }
  }

  Future<void> _enableExactAlarm() async {
    if (_workingExactAlarm) return;
    setState(() => _workingExactAlarm = true);
    try {
      await context.read<NotificationService>().requestExactAlarmPermission();
      // Android opens Settings and returns before the user makes a choice.
      // didChangeAppLifecycleState refreshes the authoritative OS status.
      await _refresh();
    } catch (error, stackTrace) {
      MitaErrorReporter.report('permission_enable_exact_alarm', stackTrace);
    } finally {
      if (mounted) {
        setState(() => _workingExactAlarm = false);
        await _refresh();
      }
    }
  }

  Future<void> _enableBattery() async {
    if (_workingBattery) return;
    setState(() => _workingBattery = true);
    try {
      await context.read<NotificationService>().requestBatteryOptimizationExemption();
    } catch (error, stackTrace) {
      MitaErrorReporter.report('permission_enable_battery_optimization', stackTrace);
    } finally {
      if (mounted) {
        setState(() => _workingBattery = false);
        await _refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final notificationsOn = _notificationsGranted ?? false;
    final exactOn = _exactAlarmGranted ?? false;
    final batteryOn = _batteryExempt ?? false;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .82),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("وضعیت دسترسی‌های یادآوری",
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text("هر دسترسی را همین‌جا فعال کن. وضعیت‌ها بعد از پاسخ سیستم به‌روزرسانی می‌شوند.",
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.6)),
              const SizedBox(height: 16),
              _PermissionRow(
                icon: Icons.notifications_active_outlined,
                title: "اعلان‌ها",
                description: notificationsOn
                    ? "اجازه نمایش اعلان‌ها فعال است."
                    : "برای دریافت یادآوری‌های روزانه باید اجازه نمایش اعلان‌ها را بدهی.",
                enabled: notificationsOn,
                busy: _workingNotifications || _notificationsGranted == null,
                actionLabel: "فعال‌سازی اعلان‌ها",
                onPressed: _enableNotifications,
                // Keep a direct Settings fallback visible whenever access is
                // still denied; the activation button remains retryable too.
                showSettingsAction: !notificationsOn,
                settingsLabel: "باز کردن تنظیمات اعلان‌ها",
                onSettingsPressed: () async {
                  await context.read<NotificationService>().openNotificationSettings();
                },
              ),
              if (_showAndroidPermissions) ...[
                const SizedBox(height: 12),
                _PermissionRow(
                  icon: Icons.alarm_on_outlined,
                  title: "هشدارها و یادآورهای دقیق",
                  description: exactOn
                      ? "دسترسی زمان‌بندی دقیق فعال است؛ یادآورها با حالت دقیق ثبت می‌شوند."
                      : "این دسترسی به Mita اجازه می‌دهد یادآورها را نزدیک‌تر به زمان انتخابی اجرا کند. بدون آن، یادآورها با زمان‌بندی تقریبی ادامه پیدا می‌کنند.",
                  enabled: exactOn,
                  busy: _workingExactAlarm || _exactAlarmGranted == null,
                  actionLabel: "فعال‌سازی زمان‌بندی دقیق",
                  onPressed: _enableExactAlarm,
                  showSettingsAction: !exactOn,
                  settingsLabel: "باز کردن تنظیمات هشدار دقیق",
                  onSettingsPressed: () async {
                    await context.read<NotificationService>().requestExactAlarmPermission();
                  },
                ),
                const SizedBox(height: 12),
                _PermissionRow(
                  icon: Icons.battery_saver_outlined,
                  title: "بهینه‌سازی باتری",
                  description: batteryOn
                      ? "Mita از محدودیت بهینه‌سازی باتری مستثنا شده است."
                      : "این دسترسی اختیاری است و می‌تواند احتمال تأخیر یادآوری‌ها در پس‌زمینه را کمتر کند.",
                  enabled: batteryOn,
                  busy: _workingBattery || _batteryExempt == null,
                  actionLabel: "درخواست دسترسی باتری",
                  onPressed: _enableBattery,
                  showSettingsAction: !batteryOn,
                  settingsLabel: "باز کردن تنظیمات باتری",
                  onSettingsPressed: () async {
                    await context.read<NotificationService>().openAppBatterySettings();
                    if (mounted) await _refresh();
                  },
                ),
              ],
              const SizedBox(height: 14),
              if (notificationsOn && exactOn)
                const Text("اعلان‌ها و زمان‌بندی دقیق فعال‌اند. دسترسی باتری همچنان اختیاری است.", textAlign: TextAlign.center),
              TextButton(onPressed: () => Navigator.pop(context), child: const Text("بستن")),
            ],
          ),
        ),
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.title,
    required this.description,
    required this.enabled,
    required this.busy,
    required this.actionLabel,
    required this.onPressed,
    this.showSettingsAction = false,
    this.settingsLabel = "باز کردن تنظیمات برنامه",
    this.onSettingsPressed,
  });
  final IconData icon;
  final String title;
  final String description;
  final bool enabled;
  final bool busy;
  final String actionLabel;
  final VoidCallback onPressed;
  final bool showSettingsAction;
  final String settingsLabel;
  final VoidCallback? onSettingsPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return NeumorphicSurface(
      radius: 16,
      depth: 4,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: enabled ? Colors.green : theme.colorScheme.error),
              const SizedBox(width: 9),
              Expanded(child: Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
              Icon(enabled ? Icons.check_circle : Icons.cancel_outlined,
                color: enabled ? Colors.green : theme.colorScheme.error),
              const SizedBox(width: 5),
              Text(enabled ? "فعال" : "غیرفعال",
                style: theme.textTheme.labelMedium?.copyWith(
                  color: enabled ? Colors.green : theme.colorScheme.error,
                  fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 7),
          Text(description, style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant, height: 1.6)),
          if (!enabled) ...[
            const SizedBox(height: 10),
            NeumorphicActionButton(
              expand: true,
              onPressed: busy ? null : onPressed,
              child: busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(actionLabel),
            ),
            if (showSettingsAction && onSettingsPressed != null) ...[
              const SizedBox(height: 6),
              TextButton(
                onPressed: onSettingsPressed,
                child: Text(settingsLabel),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
