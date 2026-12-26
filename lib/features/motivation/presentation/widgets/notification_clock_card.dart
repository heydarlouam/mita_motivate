import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mita_motivate/core/notifications/notification_models.dart';
import 'package:mita_motivate/core/theme/neumorphic_theme_data.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/notifications_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart';
import 'package:provider/provider.dart';

class NotificationClockCard extends StatefulWidget {
  const NotificationClockCard({super.key});

  @override
  State<NotificationClockCard> createState() => _NotificationClockCardState();
}

class _NotificationClockCardState extends State<NotificationClockCard> {
  static const _markerColors = <Color>[
    Color(0xFF9B67F5),
    Color(0xFFFFB52E),
    Color(0xFF42C96B),
    Color(0xFF36A1F4),
    Color(0xFFEF69A8),
    Color(0xFF19B6B0),
  ];

  late DateTime _now;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<NotificationsProvider>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final neumorphic = theme.extension<NeumorphicThemeData>();
    final schedules = provider.configs
        .where((config) =>
            config.enabled &&
            provider.rules.any((rule) =>
                rule.configId == config.id && rule.enabled))
        .toList()
      ..sort((a, b) {
        final aMinutes = a.hour * 60 + a.minute;
        final bMinutes = b.hour * 60 + b.minute;
        return aMinutes.compareTo(bMinutes);
      });

    final accent = neumorphic?.accent ?? colors.primary;
    final foreground = neumorphic?.text ?? colors.onSurface;
    final muted = neumorphic?.mutedText ?? colors.onSurfaceVariant;

    return NeumorphicSurface(
      radius: 24,
      depth: 7,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.notifications_active_rounded, color: accent, size: 21),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ساعت یادآوری‌های تو',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Text(
                '${schedules.length} فعال',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final diameter = math.min(constraints.maxWidth, 290.0);
              final radius = diameter * .405;
              return SizedBox(
                width: diameter,
                height: diameter,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: Size.square(diameter),
                      painter: _MitaClockPainter(
                        background: neumorphic?.background ?? colors.surface,
                        textColor: foreground,
                        mutedColor: muted,
                        accentColor: accent,
                        lightShadow: neumorphic?.lightShadow,
                        darkShadow: neumorphic?.darkShadow,
                        dateTime: _now,
                      ),
                    ),
                    for (var index = 0; index < schedules.length; index++)
                      _buildMarker(
                        context: context,
                        config: schedules[index],
                        index: index,
                        count: provider.rules.where((rule) =>
                            rule.configId == schedules[index].id &&
                            rule.enabled).length,
                        diameter: diameter,
                        radius: radius,
                        color: _markerColors[index % _markerColors.length],
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          if (schedules.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                provider.isReady
                    ? 'هنوز یادآوری فعالی نداری'
                    : 'در حال بارگذاری یادآوری‌ها…',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
                textAlign: TextAlign.center,
              ),
            )
          else
            SizedBox(
              height: 66,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: schedules.length,
                separatorBuilder: (_, __) => const SizedBox(width: 9),
                itemBuilder: (context, index) {
                  final config = schedules[index];
                  final color = _markerColors[index % _markerColors.length];
                  final count = provider.rules.where((rule) =>
                      rule.configId == config.id && rule.enabled).length;
                  return _ScheduleChip(
                    config: config,
                    count: count,
                    color: color,
                    onTap: () => _showScheduleDetails(context, config, count, color),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMarker({
    required BuildContext context,
    required NotificationConfig config,
    required int index,
    required int count,
    required double diameter,
    required double radius,
    required Color color,
  }) {
    final angle = ((config.hour % 12) + config.minute / 60) *
            (math.pi / 6) -
        math.pi / 2;
    final center = diameter / 2;
    final x = center + radius * math.cos(angle);
    final y = center + radius * math.sin(angle);

    return Positioned(
      left: x - 10,
      top: y - 10,
      child: Tooltip(
        message: '${_formatTime(config)} • ${config.name}',
        child: GestureDetector(
          onTap: () => _showScheduleDetails(context, config, count, color),
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              border: Border.all(
                color: Theme.of(context).colorScheme.surface,
                width: 3,
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: .48),
                  blurRadius: 12,
                  spreadRadius: 2,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showScheduleDetails(
    BuildContext context,
    NotificationConfig config,
    int count,
    Color color,
  ) {
    final theme = Theme.of(context);
    final neumorphic = theme.extension<NeumorphicThemeData>();
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: neumorphic?.background ?? theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        final sheetTheme = Theme.of(sheetContext);
        final textColor = neumorphic?.text ?? sheetTheme.colorScheme.onSurface;
        final mutedColor =
            neumorphic?.mutedText ?? sheetTheme.colorScheme.onSurfaceVariant;
        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      config.name,
                      style: sheetTheme.textTheme.titleLarge?.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(
                    _formatTime(config),
                    textDirection: TextDirection.ltr,
                    style: sheetTheme.textTheme.titleLarge?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                config.repeat == NotifyRepeat.daily
                    ? 'تکرار روزانه'
                    : 'تکرار هفتگی',
                style: sheetTheme.textTheme.bodyMedium?.copyWith(
                  color: mutedColor,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$count آیتم به این زمان یادآوری متصل است.',
                style: sheetTheme.textTheme.bodyMedium?.copyWith(
                  color: textColor,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _formatTime(NotificationConfig config) =>
      '${config.hour.toString().padLeft(2, '0')}:${config.minute.toString().padLeft(2, '0')}';
}

class _ScheduleChip extends StatelessWidget {
  const _ScheduleChip({
    required this.config,
    required this.count,
    required this.color,
    required this.onTap,
  });

  final NotificationConfig config;
  final int count;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final neumorphic = theme.extension<NeumorphicThemeData>();
    final textColor = neumorphic?.text ?? theme.colorScheme.onSurface;
    final muted = neumorphic?.mutedText ?? theme.colorScheme.onSurfaceVariant;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 88),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: neumorphic?.background ?? theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: .28)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${config.hour.toString().padLeft(2, '0')}:${config.minute.toString().padLeft(2, '0')}',
              textDirection: TextDirection.ltr,
              style: theme.textTheme.titleSmall?.copyWith(
                color: textColor,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '$count آیتم',
              style: theme.textTheme.labelSmall?.copyWith(color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _MitaClockPainter extends CustomPainter {
  const _MitaClockPainter({
    required this.background,
    required this.textColor,
    required this.mutedColor,
    required this.accentColor,
    required this.lightShadow,
    required this.darkShadow,
    required this.dateTime,
  });

  final Color background;
  final Color textColor;
  final Color mutedColor;
  final Color accentColor;
  final Color? lightShadow;
  final Color? darkShadow;
  final DateTime dateTime;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * .47;
    final facePaint = Paint()..color = background;
    canvas.drawCircle(center, radius, facePaint);

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = mutedColor.withValues(alpha: .24);
    canvas.drawCircle(center, radius * .94, ringPaint);

    for (var tick = 0; tick < 60; tick++) {
      final angle = tick * math.pi / 30 - math.pi / 2;
      final major = tick % 5 == 0;
      final outer = radius * .88;
      final inner = radius * (major ? .81 : .845);
      final start = Offset(
        center.dx + outer * math.cos(angle),
        center.dy + outer * math.sin(angle),
      );
      final end = Offset(
        center.dx + inner * math.cos(angle),
        center.dy + inner * math.sin(angle),
      );
      canvas.drawLine(
        start,
        end,
        Paint()
          ..color = major ? textColor.withValues(alpha: .78) : mutedColor
          ..strokeWidth = major ? 2.6 : 1.2
          ..strokeCap = StrokeCap.round,
      );
    }

    const labels = <int, String>{0: '12', 3: '3', 6: '6', 9: '9'};
    final labelStyle = TextStyle(
      color: textColor,
      fontSize: size.width * .075,
      fontWeight: FontWeight.w800,
    );
    for (final entry in labels.entries) {
      final angle = entry.key * math.pi / 6 - math.pi / 2;
      final point = Offset(
        center.dx + radius * .69 * math.cos(angle),
        center.dy + radius * .69 * math.sin(angle),
      );
      final painter = TextPainter(
        text: TextSpan(text: entry.value, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        point - Offset(painter.width / 2, painter.height / 2),
      );
    }

    final minuteAngle =
        (dateTime.minute + dateTime.second / 60) * math.pi / 30 -
            math.pi / 2;
    final hourAngle =
        ((dateTime.hour % 12) + dateTime.minute / 60) * math.pi / 6 -
            math.pi / 2;
    _drawHand(
      canvas,
      center,
      hourAngle,
      radius * .42,
      textColor,
      size.width * .027,
    );
    _drawHand(
      canvas,
      center,
      minuteAngle,
      radius * .61,
      accentColor,
      size.width * .016,
    );
    canvas.drawCircle(
      center,
      size.width * .035,
      Paint()..color = accentColor,
    );
    canvas.drawCircle(
      center,
      size.width * .015,
      Paint()..color = background,
    );
  }

  void _drawHand(
    Canvas canvas,
    Offset center,
    double angle,
    double length,
    Color color,
    double width,
  ) {
    final end = Offset(
      center.dx + length * math.cos(angle),
      center.dy + length * math.sin(angle),
    );
    canvas.drawLine(
      center,
      end,
      Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _MitaClockPainter oldDelegate) =>
      oldDelegate.dateTime != dateTime ||
      oldDelegate.background != background ||
      oldDelegate.textColor != textColor ||
      oldDelegate.mutedColor != mutedColor ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.lightShadow != lightShadow ||
      oldDelegate.darkShadow != darkShadow;
}
