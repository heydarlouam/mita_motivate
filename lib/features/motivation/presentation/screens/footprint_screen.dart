import 'package:flutter/material.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/engagement_report_screen.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/my_items_screen.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/notifications_settings_screen.dart';

class FootprintScreen extends StatelessWidget {
  const FootprintScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 3,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('رد پای تو در میتا'),
            centerTitle: false,
            bottom: TabBar(
              isScrollable: false,
              indicatorSize: TabBarIndicatorSize.tab,
              labelStyle: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
              unselectedLabelStyle: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              tabs: const [
                Tab(
                  icon: Icon(Icons.notifications_active_outlined),
                  text: 'اعلان‌ها',
                ),
                Tab(
                  icon: Icon(Icons.route_rounded),
                  text: 'ردپای من',
                ),
                Tab(
                  icon: Icon(Icons.insights_rounded),
                  text: 'گزارش ردپا',
                ),
              ],
            ),
          ),
          body: const TabBarView(
            children: [
              NotificationsSettingsScreen(embedded: true),
              MyItemsScreen(embedded: true),
              EngagementReportScreen(embedded: true),
            ],
          ),
        ),
      ),
    );
  }
}
