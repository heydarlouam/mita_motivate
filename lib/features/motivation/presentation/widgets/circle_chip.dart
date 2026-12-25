

import 'package:flutter/material.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart';
import 'package:mita_motivate/core/theme/neumorphic_theme_data.dart';

import 'dart:ui';


class CircleChip extends StatefulWidget {
  final String title;
  final VoidCallback onTap;
  final double size;
  final IconData? icon;

  const CircleChip({
    super.key,
    required this.title,
    required this.onTap,
    this.size = 92,
    this.icon,
  });

  @override
  State<CircleChip> createState() => _CircleChipState();
}

class _CircleChipState extends State<CircleChip> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final double s = widget.size;
    final double ring = s * 0.055; // ضخامت حلقه
    final double blurSigma = isDark ? 14 : 10;

    // لایه‌ی شیشه‌ای: در لایت روشن‌تر، در دارک تیره‌تر
    final Color glassTint = isDark
        ? cs.surface.withValues(alpha: 0.22)
        : Colors.white.withValues(alpha: 0.22);

    // رنگ براقِ رینگ
    final Color ringColor = isDark
        ? cs.primary.withValues(alpha: 0.70)
        : cs.primary.withValues(alpha: 0.55);

    // سایه‌ها: لایت نرم، دارک گلو + عمق
    final shadows = isDark
        ? <BoxShadow>[
      BoxShadow(
        color: cs.primary.withValues(alpha: 0.30),
        blurRadius: 26,
        offset: const Offset(0, 14),
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.45),
        blurRadius: 30,
        offset: const Offset(0, 16),
      ),
    ]
        : <BoxShadow>[
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.12),
        blurRadius: 20,
        offset: const Offset(0, 10),
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.05),
        blurRadius: 8,
        offset: const Offset(0, 3),
      ),
    ];

    final neumorphic = theme.extension<NeumorphicThemeData>();
    if (neumorphic != null) {
      return Semantics(
        button: true,
        label: widget.title,
        child: NeumorphicSurface(
          width: s,
          height: s,
          shape: BoxShape.circle,
          radius: s / 2,
          depth: 8,
          padding: EdgeInsets.all(s * 0.13),
          onTap: widget.onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: s * 0.30, color: neumorphic.accent),
                SizedBox(height: s * 0.05),
              ],
              Text(
                widget.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: neumorphic.text,
                  height: 1.08,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      button: true,
      label: widget.title,
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.onTap,
            onHighlightChanged: (v) => setState(() => _pressed = v),
            child: Container(
              width: s,
              height: s,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: shadows,
              ),
              child: ClipOval(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // 1) Blur واقعی از پشت (اگر پشتش رنگ/عکس/گرادینت باشه، معلوم می‌شه)
                    BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
                      child: const SizedBox.expand(),
                    ),

                    // 2) Tint شیشه
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: glassTint,
                      ),
                    ),

                    // 3) Depth gradient خیلی ملایم
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: isDark
                              ? [
                            cs.primary.withValues(alpha: 0.22),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.18),
                          ]
                              : [
                            Colors.white.withValues(alpha: 0.55),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.06),
                          ],
                          stops: const [0.0, 0.55, 1.0],
                        ),
                      ),
                    ),

                    // 4) Inner shadow + subtle rim via painter
                    CustomPaint(
                      painter: _GlassInnerPainter(
                        isDark: isDark,
                        ringColor: ringColor,
                        ringWidth: ring,
                      ),
                    ),

                    // 5) Highlight (دایره‌ی نور بالا-چپ)
                    Positioned(
                      top: s * 0.10,
                      left: s * 0.12,
                      child: Container(
                        width: s * 0.56,
                        height: s * 0.56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              Colors.white.withValues(alpha: isDark ? 0.22 : 0.55),
                              Colors.white.withValues(alpha: isDark ? 0.08 : 0.16),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.38, 1.0],
                          ),
                        ),
                      ),
                    ),

                    // 6) Sheen نواری (درخشش شیشه)
                    Positioned(
                      top: -s * 0.08,
                      left: -s * 0.15,
                      child: Transform.rotate(
                        angle: -0.45,
                        child: Container(
                          width: s * 1.2,
                          height: s * 0.30,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                Colors.white.withValues(alpha: isDark ? 0.10 : 0.22),
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.5, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // 7) Content
                    Center(
                      child: Padding(
                        padding: EdgeInsets.all(s * 0.13),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.icon != null) ...[
                              Icon(
                                widget.icon,
                                size: s * 0.30,
                                color: isDark ? cs.onSurface : cs.primary,
                              ),
                              SizedBox(height: s * 0.05),
                            ],
                            Text(
                              widget.title,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: cs.onSurface,
                                height: 1.08,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassInnerPainter extends CustomPainter {
  final bool isDark;
  final Color ringColor;
  final double ringWidth;

  _GlassInnerPainter({
    required this.isDark,
    required this.ringColor,
    required this.ringWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = size.shortestSide / 2;

    // Outer glossy ring
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringWidth
      ..shader = SweepGradient(
        colors: [
          Colors.white.withValues(alpha: isDark ? 0.12 : 0.35),
          ringColor.withValues(alpha: isDark ? 0.65 : 0.45),
          Colors.white.withValues(alpha: isDark ? 0.10 : 0.25),
          ringColor.withValues(alpha: isDark ? 0.55 : 0.35),
        ],
        stops: const [0.0, 0.35, 0.60, 1.0],
      ).createShader(rect);

    canvas.drawCircle(center, radius - ringWidth * 0.60, ringPaint);

    // Inner shadow (depth)
    final innerShadow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringWidth * 1.25
      ..color = Colors.black.withValues(alpha: isDark ? 0.22 : 0.10)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);

    canvas.drawCircle(center, radius - ringWidth * 1.8, innerShadow);
  }

  @override
  bool shouldRepaint(covariant _GlassInnerPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.ringColor != ringColor ||
        oldDelegate.ringWidth != ringWidth;
  }
}