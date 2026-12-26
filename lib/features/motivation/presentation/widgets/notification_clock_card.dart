import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mita_motivate/core/notifications/notification_models.dart';
import 'package:mita_motivate/core/theme/neumorphic_theme_data.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/notifications_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/notifications_settings_screen.dart';
import 'package:provider/provider.dart';

/// A standalone analog clock. Enabled reminder schedules appear only as dots.
class NotificationClockCard extends StatefulWidget {
  const NotificationClockCard({super.key});

  @override
  State<NotificationClockCard> createState() => _NotificationClockCardState();
}

class _NotificationClockCardState extends State<NotificationClockCard> {
  Color _markerColor(int index) {
    // Golden-angle hue spacing keeps reminder markers visually distinct.
    final hue = (index * 137.508) % 360;
    return HSLColor.fromAHSL(1, hue, .78, .58).toColor();
  }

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

  Future<void> _showNotificationsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * .88,
        child: const NotificationsSettingsScreen(embedded: true),
      ),
    );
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
      ..sort((a, b) =>
          (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));

    final diameter = math.min(
      MediaQuery.sizeOf(context).width - 52,
      300.0,
    ).toDouble();
    final radius = diameter * .405;
    final foreground = neumorphic?.text ?? colors.onSurface;
    final muted = neumorphic?.mutedText ?? colors.onSurfaceVariant;
    final accent = neumorphic?.accent ?? colors.primary;

    final isPersian = Localizations.localeOf(context).languageCode == 'fa';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: double.infinity,
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'TIME REMINDERS',
                      textAlign: TextAlign.right,
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 1.3,
                        fontWeight: FontWeight.w800,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'یادآوری زمان',
                      textAlign: TextAlign.right,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _showNotificationsSheet,
          child: Center(
            child: SizedBox(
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
                      dateTime: _now,
                    ),
                  ),
                  for (var index = 0; index < schedules.length; index++)
                    _buildMarker(
                      config: schedules[index],
                      diameter: diameter,
                      radius: radius,
                      color: _markerColor(index),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMarker({
    required NotificationConfig config,
    required double diameter,
    required double radius,
    required Color color,
  }) {
    // Map the reminder's 24-hour time onto the 12-hour clock face.
    final angle = ((config.hour % 12) + config.minute / 60) *
            (math.pi / 6) -
        math.pi / 2;
    final center = diameter / 2;
    final x = center + radius * math.cos(angle);
    final y = center + radius * math.sin(angle);

    return Positioned(
      left: x - 7,
      top: y - 7,
      child: Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: Border.all(
            color: Theme.of(context).colorScheme.surface,
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: .42),
              blurRadius: 9,
              spreadRadius: 1,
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
    required this.dateTime,
  });

  final Color background;
  final Color textColor;
  final Color mutedColor;
  final Color accentColor;
  final DateTime dateTime;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * .47;

    canvas.drawCircle(center, radius, Paint()..color = background);
    canvas.drawCircle(
      center,
      radius * .94,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = mutedColor.withValues(alpha: .24),
    );

    for (var tick = 0; tick < 60; tick++) {
      final angle = tick * math.pi / 30 - math.pi / 2;
      final major = tick % 5 == 0;
      final outer = radius * .88;
      final inner = radius * (major ? .81 : .845);
      canvas.drawLine(
        Offset(
          center.dx + outer * math.cos(angle),
          center.dy + outer * math.sin(angle),
        ),
        Offset(
          center.dx + inner * math.cos(angle),
          center.dy + inner * math.sin(angle),
        ),
        Paint()
          ..color = major
              ? textColor.withValues(alpha: .78)
              : mutedColor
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
      canvas, center, hourAngle, radius * .42, textColor, size.width * .027,
    );
    _drawHand(
      canvas, center, minuteAngle, radius * .61, accentColor, size.width * .016,
    );
    canvas.drawCircle(center, size.width * .035, Paint()..color = accentColor);
    canvas.drawCircle(center, size.width * .015, Paint()..color = background);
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
      oldDelegate.accentColor != accentColor;
}
