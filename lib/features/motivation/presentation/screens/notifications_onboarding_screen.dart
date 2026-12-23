
import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";

import "package:mita_motivate/core/navigation/slow_material_page_route.dart";
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import "package:provider/provider.dart";

import "../../../../core/notifications/notification_service.dart";
import "../../../../core/settings/app_launch_local_datasource.dart";
import "home_screen.dart";



class ConcentricPageView extends StatelessWidget {
  final List<Color> colors;
  final double radius;
  final double scaleFactor;
  final Widget Function(BuildContext context) nextButtonBuilder;
  final Widget Function(int index) itemBuilder;

  const ConcentricPageView({
    super.key,
    required this.colors,
    required this.radius,
    required this.scaleFactor,
    required this.nextButtonBuilder,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    // این یه پیاده‌سازی ساده‌ست، اگه پکیج خاصی استفاده می‌کنی جایگزین کن
    return PageView.builder(
      itemCount: colors.length,
      itemBuilder: (context, index) => itemBuilder(index),
    );
  }
}

final _pages = [
  const _PageData(
    icon: Icons.notifications_active_outlined,
    title: "برای یادآوری‌های روزانه، اعلان‌ها رو فعال کن",
    bgColor: Color(0xff3b1791),
    textColor: Colors.white,
  ),
  const _PageData(
    icon: Icons.self_improvement_outlined,
    title: "یادآوری مانترا و جملات انگیزشی",
    bgColor: Color(0xfffab800),
    textColor: Color(0xff3b1790),
  ),
  const _PageData(
    icon: Icons.nightlight_round,
    title: "حتی شب‌ها هم می‌تونیم آروم‌ یادت بندازیم",
    bgColor: Color(0xffffffff),
    textColor: Color(0xff3b1790),
  ),
];

class NotificationsOnboardingScreen extends StatelessWidget {
  const NotificationsOnboardingScreen({super.key});

  Future<void> _finish(BuildContext context) async {
    // فقط یک بار نمایش داده می‌شود، حتی اگر کاربر Permission نداد
    final appLaunchDS = AppLaunchLocalDataSource(locator.get<AppStorage>());
    await appLaunchDS.saveOnboardingSeen(true);

    if (context.mounted) {
      Navigator.of(context).pushReplacement(
        SlowMaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    }
  }

  Future<void> _requestPermission(BuildContext context) async {
    final notif = context.read<NotificationService>();
    await notif.requestPermission();
    await _finish(context);
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final neumorphic = Theme.of(context).extension<NeumorphicThemeData>();

    return Scaffold(
      body: Stack(
        children: [
          ConcentricPageView(
            colors: neumorphic == null
                ? _pages.map((p) => p.bgColor).toList()
                : List<Color>.filled(_pages.length, neumorphic.background),
            radius: screenWidth * 0.10,
            scaleFactor: 2,
            nextButtonBuilder: (context) => Padding(
              padding: const EdgeInsets.only(left: 3),
              child: Icon(Icons.navigate_next, size: screenWidth * 0.08),
            ),
            itemBuilder: (index) {
              final page = _pages[index % _pages.length];
              final isLast = (index % _pages.length) == _pages.length - 1;

              return SafeArea(
                child: _OnboardingPage(
                  page: page,
                  isLast: isLast,
                  onAllow: () => _requestPermission(context),
                  onSkip: () => _finish(context),
                ),
              );
            },
          ),

          // Skip بالا
          Positioned(
            top: 12,
            left: 12,
            child: TextButton(
              onPressed: () => _finish(context),
              child: const Text("رد کردن"),
            ),
          ),
        ],
      ),
    );
  }
}

class _PageData {
  final String title;
  final IconData icon;
  final Color bgColor;
  final Color textColor;

  const _PageData({
    required this.title,
    required this.icon,
    required this.bgColor,
    required this.textColor,
  });
}

class _OnboardingPage extends StatelessWidget {
  final _PageData page;
  final bool isLast;
  final VoidCallback onAllow;
  final VoidCallback onSkip;

  const _OnboardingPage({
    required this.page,
    required this.isLast,
    required this.onAllow,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final theme = Theme.of(context);
    final neumorphic = theme.extension<NeumorphicThemeData>();

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (neumorphic != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: NeumorphicSurface(
              shape: BoxShape.circle,
              width: screenHeight * 0.22,
              height: screenHeight * 0.22,
              radius: screenHeight * 0.11,
              depth: 10,
              padding: EdgeInsets.zero,
              child: Center(
                child: Icon(page.icon, size: screenHeight * 0.10, color: neumorphic.accent),
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(16.0),
            margin: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(shape: BoxShape.circle, color: page.textColor),
            child: Icon(page.icon, size: screenHeight * 0.10, color: page.bgColor),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Text(
            page.title,
            style: TextStyle(
              color: neumorphic?.text ?? page.textColor,
              fontSize: screenHeight * 0.032,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
        ),

        if (isLast) ...[
          const SizedBox(height: 26),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                Expanded(
                  child: NeumorphicActionButton(
                    onPressed: onAllow,
                    child: const Text("فعال‌سازی اعلان‌ها"),
                  ),
                ),
                const SizedBox(width: 12),
                TextButton(
                  onPressed: onSkip,
                  child: const Text("بعداً"),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}


