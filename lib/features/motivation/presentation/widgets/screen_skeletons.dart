import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";

class ShimmerBlock extends StatelessWidget {
  const ShimmerBlock({super.key, required this.width, required this.height, this.radius = 14});
  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final neumorphic = theme.extension<NeumorphicThemeData>();
    final placeholder = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: neumorphic == null
            ? Colors.white
            : Color.lerp(neumorphic.background, neumorphic.lightShadow, 0.35),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    if (neumorphic != null) {
      return NeumorphicSurface(
        width: width,
        height: height,
        radius: radius,
        depth: 3,
        pressed: true,
        padding: EdgeInsets.zero,
        child: _ShimmerSurface(child: placeholder),
      );
    }
    return _ShimmerSurface(child: placeholder);
  }
}

class _ShimmerSurface extends StatefulWidget {
  const _ShimmerSurface({required this.child});
  final Widget child;
  @override
  State<_ShimmerSurface> createState() => _ShimmerSurfaceState();
}

class _ShimmerSurfaceState extends State<_ShimmerSurface> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1350),
  )..repeat();

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final shift = -1.5 + _controller.value * 3;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(shift - 1, 0),
            end: Alignment(shift + 1, 0),
            colors: [
              colors.surfaceContainerHighest.withValues(alpha: 0.72),
              colors.surface.withValues(alpha: 0.96),
              colors.surfaceContainerHighest.withValues(alpha: 0.72),
            ],
          ).createShader(bounds),
          child: child,
        );
      },
    );
  }
}

class HomeScreenSkeleton extends StatelessWidget {
  const HomeScreenSkeleton({super.key});
  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(height: 12),
      ShimmerBlock(width: 145, height: 23, radius: 7),
      SizedBox(height: 10),
      _SkeletonCard(height: 112),
      SizedBox(height: 26),
      ShimmerBlock(width: 170, height: 23, radius: 7),
      SizedBox(height: 14),
      _SkeletonCategoryCard(),
      SizedBox(height: 12),
      _SkeletonCategoryCard(),
      SizedBox(height: 12),
      _SkeletonCategoryCard(),
      SizedBox(height: 26),
      _SkeletonCard(height: 150),
    ],
  );
}

class CategoryListSkeleton extends StatelessWidget {
  const CategoryListSkeleton({super.key});
  @override
  Widget build(BuildContext context) =>  ListView(
    padding: EdgeInsets.fromLTRB(18, 12, 18, 28),
    children: [
      _SkeletonCard(height: 128),
      SizedBox(height: 26),
      ShimmerBlock(width: 150, height: 22, radius: 7),
      SizedBox(height: 8),
      ShimmerBlock(width: 220, height: 14, radius: 6),
      SizedBox(height: 18),
      _SkeletonCategoryCard(),
      SizedBox(height: 12),
      _SkeletonCategoryCard(),
      SizedBox(height: 12),
      _SkeletonCategoryCard(),
      SizedBox(height: 12),
      _SkeletonCategoryCard(),
    ],
  );
}

class ContentListSkeleton extends StatelessWidget {
  const ContentListSkeleton({super.key});
  @override
  Widget build(BuildContext context) =>  ListView(
    padding: EdgeInsets.fromLTRB(18, 12, 18, 30),
    children: [
      _SkeletonCard(height: 142),
      SizedBox(height: 22),
      _SkeletonContentRow(),
      SizedBox(height: 12),
      _SkeletonContentRow(),
      SizedBox(height: 12),
      _SkeletonContentRow(),
      SizedBox(height: 12),
      _SkeletonContentRow(),
      SizedBox(height: 12),
      _SkeletonContentRow(),
    ],
  );
}

class _SkeletonCategoryCard extends StatelessWidget {
  const _SkeletonCategoryCard();
  @override
  Widget build(BuildContext context) => const _SkeletonCard(
    height: 88,
    child: Row(children: [
      ShimmerBlock(width: 52, height: 52, radius: 16),
      SizedBox(width: 14),
      Expanded(child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerBlock(width: 105, height: 13, radius: 5),
          SizedBox(height: 9),
          ShimmerBlock(width: 180, height: 11, radius: 5),
        ],
      )),
      ShimmerBlock(width: 14, height: 14, radius: 5),
    ]),
  );
}

class _SkeletonContentRow extends StatelessWidget {
  const _SkeletonContentRow();
  @override
  Widget build(BuildContext context) => const _SkeletonCard(
    height: 82,
    child: Row(children: [
      ShimmerBlock(width: 42, height: 42, radius: 13),
      SizedBox(width: 13),
      Expanded(child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerBlock(width: 190, height: 13, radius: 5),
          SizedBox(height: 9),
          ShimmerBlock(width: 120, height: 10, radius: 5),
        ],
      )),
      ShimmerBlock(width: 18, height: 18, radius: 6),
    ]),
  );
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard({this.height = 100, this.child});
  final double height;
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.all(16),
      child: child ?? const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ShimmerBlock(width: 155, height: 15, radius: 5),
          SizedBox(height: 12),
          ShimmerBlock(width: 230, height: 11, radius: 5),
          SizedBox(height: 9),
          ShimmerBlock(width: 180, height: 11, radius: 5),
        ],
      ),
    );
    if (Theme.of(context).extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(
        height: height,
        radius: 22,
        depth: 6,
        padding: EdgeInsets.zero,
        child: content,
      );
    }
    return Container(
      height: height,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
      ),
      child: content.child,
    );
  }
}
