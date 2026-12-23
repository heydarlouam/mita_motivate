import "package:flutter/material.dart";
import "package:flutter_neumorphism_ui/flutter_neumorphism_ui.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";

class NeumorphicSurface extends StatelessWidget {
  const NeumorphicSurface({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.radius = 20,
    this.depth = 7,
    this.pressed = false,
    this.shape = BoxShape.rectangle,
    this.width,
    this.height,
    this.clipBehavior = Clip.none,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final double depth;
  final bool pressed;
  final BoxShape shape;
  final double? width;
  final double? height;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final neumorphic = Theme.of(context).extension<NeumorphicThemeData>();
    if (neumorphic == null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: width,
          height: height,
          margin: margin,
          padding: padding,
          clipBehavior: clipBehavior,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: shape == BoxShape.circle ? null : BorderRadius.circular(radius),
            shape: shape,
          ),
          child: child,
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: margin ?? EdgeInsets.zero,
        child: FlutterNeumorphism(
          width: width,
          height: height,
          padding: padding,
          style: NeumorphismStyle(
          color: neumorphic.background,
          borderRadius: radius,
          depth: depth,
          type: pressed ? NeumorphismType.pressed : NeumorphismType.flat,
          shape: shape,
          lightShadow: neumorphic.lightShadow,
          darkShadow: neumorphic.darkShadow,
        ),
          child: ClipRRect(
            borderRadius: shape == BoxShape.circle ? BorderRadius.circular(999) : BorderRadius.circular(radius),
            child: child,
          ),
        ),
      ),
    );
  }
}

class NeumorphicIconButton extends StatelessWidget {
  const NeumorphicIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 48,
    this.iconSize = 21,
    this.tooltip,
    this.color,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final String? tooltip;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final neumorphic = Theme.of(context).extension<NeumorphicThemeData>();
    final button = NeumorphicSurface(
      width: size,
      height: size,
      padding: EdgeInsets.zero,
      radius: size / 2,
      depth: 5,
      onTap: onTap,
      child: Center(
        child: Icon(icon, size: iconSize, color: color ?? neumorphic?.accent ?? Theme.of(context).colorScheme.primary),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}


/// A Card-compatible surface that adopts the active Neumorphic theme while
/// preserving the regular Material Card when another theme is selected.
class NeumorphicCard extends StatelessWidget {
  const NeumorphicCard({
    super.key,
    required this.child,
    this.margin,
    this.clipBehavior = Clip.none,
    this.radius = 20,
    this.depth = 7,
  });

  final Widget child;
  final EdgeInsetsGeometry? margin;
  final Clip clipBehavior;
  final double radius;
  final double depth;

  @override
  Widget build(BuildContext context) {
    if (Theme.of(context).extension<NeumorphicThemeData>() == null) {
      return Card(
        margin: margin,
        clipBehavior: clipBehavior,
        child: child,
      );
    }

    return Padding(
      padding: margin ?? const EdgeInsets.all(4),
      child: NeumorphicSurface(
        radius: radius,
        depth: depth,
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          clipBehavior: clipBehavior == Clip.none ? Clip.hardEdge : clipBehavior,
          child: child,
        ),
      ),
    );
  }
}


/// Leaves the original layout untouched outside Neumorphic themes.
class AdaptiveNeumorphicPanel extends StatelessWidget {
  const AdaptiveNeumorphicPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin = EdgeInsets.zero,
    this.radius = 22,
    this.depth = 7,
    this.pressed = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double radius;
  final double depth;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    if (Theme.of(context).extension<NeumorphicThemeData>() == null) {
      return child;
    }
    return NeumorphicSurface(
      padding: EdgeInsets.zero,
      margin: margin,
      radius: radius,
      depth: depth,
      pressed: pressed,
      child: Padding(padding: padding, child: child),
    );
  }
}


/// A filled action button that uses the package's dual-shadow surface when
/// the active theme is Neumorphic, and falls back to Material otherwise.
class NeumorphicActionButton extends StatelessWidget {
  const NeumorphicActionButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    this.radius = 16,
    this.depth = 7,
    this.expand = false,
    this.outlined = false,
    this.foregroundColor,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final double depth;
  final bool expand;
  final bool outlined;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final neumorphic = Theme.of(context).extension<NeumorphicThemeData>();
    if (neumorphic == null) {
      return outlined
          ? OutlinedButton(onPressed: onPressed, child: child)
          : FilledButton(onPressed: onPressed, child: child);
    }
    final foreground = foregroundColor ?? (outlined ? neumorphic.text : neumorphic.accent);

    final button = Opacity(
      opacity: onPressed == null ? 0.52 : 1,
      child: NeumorphicSurface(
        onTap: onPressed,
        radius: radius,
        depth: onPressed == null ? 2 : depth,
        padding: padding,
        child: DefaultTextStyle.merge(
          style: TextStyle(
            color: foreground,
            fontWeight: FontWeight.w700,
          ),
          child: IconTheme.merge(
            data: IconThemeData(color: foreground),
            child: Center(child: child),
          ),
        ),
      ),
    );

    if (!expand) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}


class NeumorphicIconActionButton extends StatelessWidget {
  const NeumorphicIconActionButton({
    super.key,
    required this.onPressed,
    required this.icon,
    required this.label,
    this.tonal = false,
    this.outlined = false,
    this.foregroundColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    this.radius = 16,
    this.depth = 7,
    this.style,
  });

  final VoidCallback? onPressed;
  final Widget icon;
  final Widget label;
  final bool tonal;
  final bool outlined;
  final Color? foregroundColor;
  final ButtonStyle? style;
  final EdgeInsets padding;
  final double radius;
  final double depth;

  @override
  Widget build(BuildContext context) {
    final neumorphic = Theme.of(context).extension<NeumorphicThemeData>();
    if (neumorphic == null) {
      if (outlined) {
        return OutlinedButton.icon(onPressed: onPressed, icon: icon, label: label, style: style);
      }
      return tonal
          ? FilledButton.tonalIcon(onPressed: onPressed, icon: icon, label: label, style: style)
          : FilledButton.icon(onPressed: onPressed, icon: icon, label: label, style: style);
    }
    final foreground = foregroundColor ?? (outlined ? neumorphic.text : neumorphic.accent);

    return Opacity(
      opacity: onPressed == null ? 0.52 : 1,
      child: NeumorphicSurface(
        onTap: onPressed,
        radius: radius,
        depth: onPressed == null ? 2 : depth,
        padding: padding,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground, fontWeight: FontWeight.w700),
          child: IconTheme.merge(
            data: IconThemeData(color: foreground),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                icon,
                const SizedBox(width: 8),
                label,
              ],
            ),
          ),
        ),
      ),
    );
  }
}


/// Inset Neumorphic field shell. The input itself stays a normal Flutter
/// TextField/TextFormField, so validation, focus, selection and controllers
/// continue to work without a custom text-editing implementation.
class NeumorphicInputSurface extends StatelessWidget {
  const NeumorphicInputSurface({
    super.key,
    required this.child,
    this.radius = 16,
  });

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (Theme.of(context).extension<NeumorphicThemeData>() == null) {
      return child;
    }
    return NeumorphicSurface(
      radius: radius,
      depth: 4,
      pressed: true,
      padding: EdgeInsets.zero,
      child: child,
    );
  }
}
