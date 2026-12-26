import "package:flutter/material.dart";
import "neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";

class ItemCard extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String? indexLabel;
  final VoidCallback onTap;
  final Widget? trailing;
  final EdgeInsetsGeometry contentPadding;

  const ItemCard({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.indexLabel,
    this.trailing,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
  });

  @override
  State<ItemCard> createState() => _ItemCardState();
}

class _ItemCardState extends State<ItemCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = isDark
        ? Color.alphaBlend(cs.primary.withValues(alpha: 0.055), cs.surface)
        : cs.surface;
    final hasSubtitle = widget.subtitle?.trim().isNotEmpty == true;

    if (theme.extension<NeumorphicThemeData>() != null) {
      return AnimatedScale(
        scale: _pressed ? 0.985 : 1,
        duration: const Duration(milliseconds: 130),
        child: NeumorphicSurface(
          onTap: widget.onTap,
          radius: 21,
          depth: _pressed ? 3 : 8,
          pressed: _pressed,
          padding: widget.contentPadding,
          child: Row(
            children: [
              if (widget.indexLabel != null) ...[
                Container(
                  width: 39,
                  height: 39,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Text(
                    widget.indexLabel!,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: cs.primary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(widget.title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                    if (hasSubtitle) ...[
                      const SizedBox(height: 6),
                      Text(widget.subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              widget.trailing ?? Icon(Icons.arrow_forward_ios_rounded, size: 16, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      );
    }

    return AnimatedScale(
      scale: _pressed ? 0.985 : 1,
      duration: const Duration(milliseconds: 130),
      curve: Curves.easeOut,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(21),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.045),
              blurRadius: 15,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: bgColor,
          borderRadius: BorderRadius.circular(21),
          child: InkWell(
            borderRadius: BorderRadius.circular(21),
            onHighlightChanged: (value) => setState(() => _pressed = value),
            onTap: widget.onTap,
            child: Container(
              padding: widget.contentPadding,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(21),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.65)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (widget.indexLabel != null) ...[
                    Container(
                      width: 39,
                      height: 39,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        color: cs.surfaceContainerHighest,
                      ),
                      child: Text(
                        widget.indexLabel!,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: cs.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 13),
                  ] else ...[
                    Container(
                      width: 4,
                      height: hasSubtitle ? 48 : 38,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        gradient: LinearGradient(
                          colors: [cs.primary, cs.primary.withValues(alpha: 0.45)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                    const SizedBox(width: 13),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        if (hasSubtitle) ...[
                          const SizedBox(height: 6),
                          Text(
                            widget.subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              height: 1.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  widget.trailing ??
                      Icon(Icons.arrow_forward_ios_rounded, size: 16, color: cs.onSurfaceVariant),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
