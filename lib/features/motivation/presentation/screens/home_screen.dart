import "dart:async";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:mita_motivate/core/navigation/slow_material_page_route.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/permission_status_banner.dart";
import "package:mita_motivate/features/account/presentation/screens/account_screen.dart";
import "package:mita_motivate/features/auth/presentation/providers/auth_provider.dart";
import "package:mita_motivate/features/auth/presentation/screens/auth_screen.dart";
import "package:mita_motivate/features/motivation/data/models/category_model.dart";
import "package:mita_motivate/features/motivation/data/models/item_entity.dart";
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/motivation_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/user_activity_provider.dart";
import "package:mita_motivate/features/motivation/data/models/personalized_recommendation.dart";
import "package:mita_motivate/features/motivation/presentation/screens/favorites_screen.dart";
import "package:mita_motivate/features/motivation/presentation/providers/notifications_provider.dart";
import "package:mita_motivate/features/motivation/presentation/screens/notifications_settings_screen.dart";

import "package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart";
import "package:mita_motivate/features/motivation/presentation/screens/motivation_flow_screen.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/motion_entrance.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/screen_skeletons.dart";
import "package:provider/provider.dart";

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _recommendationRotationInterval = Duration(seconds: 30);

  bool _isExitSheetOpen = false;
  int _recommendationRotationIndex = 0;
  Timer? _recommendationRotationTimer;

  @override
  void initState() {
    super.initState();
    _recommendationRotationTimer = Timer.periodic(
      _recommendationRotationInterval,
      (_) {
        if (!mounted) return;
        setState(() => _recommendationRotationIndex++);
      },
    );
  }

  @override
  void dispose() {
    _recommendationRotationTimer?.cancel();
    super.dispose();
  }

  Future<void> _showFavoritesSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * .98,
        child: const FavoritesScreen(),
      ),
    );
  }

  Future<void> _openNotificationsSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * .90,
        child: const NotificationsSettingsScreen(embedded: true),
      ),
    );
  }

  Future<void> _showExitConfirmation() async {
    if (_isExitSheetOpen || !mounted) return;
    _isExitSheetOpen = true;

    try {
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: false,
        showDragHandle: true,
        isDismissible: true,
        enableDrag: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (sheetContext) {
          final theme = Theme.of(sheetContext);
          final colors = theme.colorScheme;

          return Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.logout_rounded,
                    size: 32,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    "می‌خوای خارج بشی؟",
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "از برنامه خارج می‌شی. مطمئنی؟",
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            foregroundColor: colors.onSurface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text("ادامه فعالیت"),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => SystemNavigator.pop(),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            backgroundColor: colors.error,
                            foregroundColor: colors.onError,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text("خروج"),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    } finally {
      _isExitSheetOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MotivationProvider>();
    final auth = context.watch<AuthProvider>();
    final theme = Theme.of(context);
    final categories = provider.categories;
    final favorites = context.watch<FavoritesProvider>();
    final activity = context.watch<UserActivityProvider>();
    final playbackViews = activity.playbackHistory.map((row) {
      final relation = row['content_items'];
      if (relation is! Map || relation['legacy_key'] == null) return null;
      return <String, dynamic>{
        'item_id': relation['legacy_key'].toString(),
        'last_viewed_at': row['last_played_at'],
      };
    }).whereType<Map<String, dynamic>>();
    final recommendationViews = <Map<String, dynamic>>[
      ...playbackViews,
    ];
    final recommendation = PersonalizedRecommendationEngine.recommend(
      items: provider.recommendationItems,
      favoriteIds: favorites.items.map((item) => item.id).toSet(),
      views: recommendationViews,
      now: DateTime.now(),
      userId: activity.currentUserId,
      rotationIndex: _recommendationRotationIndex,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _showExitConfirmation();
        },
        child: Scaffold(
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async {
              await provider.refreshHomeData();
              if (context.mounted) await context.read<UserActivityProvider>().load();
            },
            child: ListView(

              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
              children: [
                const SizedBox(height: 12),
                if (auth.isAuthenticated)
                  _HomeProfileCard(
                    displayName: auth.displayName,
                    email: auth.email,
                    onTap: () => Navigator.push(
                      context,
                      SlowMaterialPageRoute(builder: (_) => const AccountScreen()),
                    ),
                  )
                else
                  const _GuestWelcomeCard(),
                const SizedBox(height: 12),
                const PermissionStatusBanner(),
                const SizedBox(height: 12),
                _HomeNotificationsCard(
                  favoriteCount: favorites.items.length,
                  onFavoritesTap: _showFavoritesSheet,
                  onNotificationsTap: _openNotificationsSettings,
                ),
                const SizedBox(height: 16),
              if (recommendation != null) ...[
                const SizedBox(height: 8),
                _heading("لحظه‌ای برای خودت", "DAILY INSPIRATION"),
                const SizedBox(height: 10),
                MotionEntrance(
                  key: ValueKey(_recommendationRotationIndex),
                  delay: const Duration(milliseconds: 70),
                  child: _DailyQuoteCard(
                  item: recommendation.item,
                  sourceLabel: recommendation.reason,
                )),
              ],
              const SizedBox(height: 26),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: _heading("از کجا شروع کنیم؟", "EXPLORE")),
                Text("${categories.length} مجموعه", style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ]),
              const SizedBox(height: 12),
              if (provider.isLoading && categories.isEmpty)
                const HomeScreenSkeleton()
              else if (provider.error != null && categories.isEmpty)
                _HomeError(message: provider.error!, onRetry: provider.loadCategories)
              else
                ...categories.asMap().entries.map((entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: MotionEntrance(
                    delay: Duration(milliseconds: 55 * entry.key.clamp(0, 5).toInt()),
                    child: _CategoryCard(
                      category: entry.value,
                      onTap: () async {
                        final loaded = await context.read<MotivationProvider>().loadSubcategories(entry.value.id);
                        if (!context.mounted) return;
                        if (!loaded) {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(const SnackBar(
                              content: Text(
                                'برای مشاهده این بخش، لطفاً اینترنت دستگاه خود را روشن کنید و دوباره تلاش کنید.',
                                textAlign: TextAlign.right,
                              ),
                              behavior: SnackBarBehavior.floating,
                            ));
                          return;
                        }
                        await Navigator.push(context, SlowMaterialPageRoute(
                          builder: (_) => MotivationFlowScreen(category: entry.value),
                        ));
                      },
                    ),
                  ),
                )),
              const SizedBox(height: 20),              ],
            ),
          ),
        ),
        ),
      ),
    );
  }


  Widget _heading(String title, String eyebrow) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(eyebrow, style: Theme.of(context).textTheme.labelSmall?.copyWith(letterSpacing: 1.3, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.primary)),
    const SizedBox(height: 4),
    Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
  ]);

}


class _HomeNotificationsCard extends StatelessWidget {
  const _HomeNotificationsCard({required this.favoriteCount, required this.onFavoritesTap, required this.onNotificationsTap});
  final int favoriteCount;
  final VoidCallback onFavoritesTap;
  final VoidCallback onNotificationsTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final neumorphic = theme.extension<NeumorphicThemeData>();
    final notifications = context.watch<NotificationsProvider>();
    final activeRules = notifications.rules.where((rule) => rule.enabled).toList();
    final activeConfigs = notifications.configs.where((config) => config.enabled && activeRules.any((rule) => rule.configId == config.id)).toList();
    final config = activeConfigs.isEmpty ? null : activeConfigs.first;
    final reminderSummary = config == null ? "هنوز یادآوری فعالی نداری" : "${activeRules.where((rule) => rule.configId == config.id).length} مورد • ${config.hour.toString().padLeft(2, "0")}:${config.minute.toString().padLeft(2, "0")}";

    Widget tile(IconData icon, String title, String subtitle, Color accent, VoidCallback onTap) {
      final content = Padding(
        padding: const EdgeInsets.fromLTRB(11, 12, 11, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: neumorphic?.accent ?? accent, size: 20),
          const SizedBox(height: 9),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900, color: neumorphic?.text)),
          const SizedBox(height: 4),
          Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: neumorphic?.mutedText ?? colors.onSurfaceVariant)),
        ]),
      );

      return Expanded(
        child: neumorphic != null
            ? NeumorphicSurface(
                onTap: onTap,
                radius: 17,
                depth: 4,
                padding: EdgeInsets.zero,
                child: content,
              )
            : Material(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.58),
                borderRadius: BorderRadius.circular(17),
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(17),
                  child: content,
                ),
              ),
      );
    }

    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(Icons.notifications_active_outlined, color: neumorphic?.accent ?? colors.primary, size: 18),
        const SizedBox(width: 7),
        Text("اعلان‌ها", style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900, color: neumorphic?.text)),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        tile(Icons.favorite_border_rounded, "علاقه‌مندی‌ها", "$favoriteCount مورد • نگه‌داری برای خودت", colors.tertiary, onFavoritesTap),
        const SizedBox(width: 9),
        tile(Icons.schedule_rounded, "یادآوری‌ها", reminderSummary, colors.primary, onNotificationsTap),
      ]),
      const SizedBox(height: 10),
      SizedBox(
        height: 42,
        child: neumorphic != null
            ? NeumorphicActionButton(
                onPressed: onNotificationsTap,
                expand: true,
                radius: 13,
                depth: 4,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_rounded, size: 19),
                    SizedBox(width: 7),
                    Text("ثبت یادآور جدید"),
                  ],
                ),
              )
            : FilledButton.icon(
                onPressed: onNotificationsTap,
                icon: const Icon(Icons.add_rounded, size: 19),
                label: const Text("ثبت یادآور جدید"),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  textStyle: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
              ),
      ),
    ]);

    if (neumorphic != null) {
      return NeumorphicSurface(
        radius: 22,
        depth: 7,
        padding: const EdgeInsets.all(13),
        child: content,
      );
    }

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.65)),
        boxShadow: [BoxShadow(color: colors.shadow.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: content,
    );
  }
}

class _GuestWelcomeCard extends StatelessWidget {
  const _GuestWelcomeCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: colors.primary, size: 25),
            const SizedBox(width: 9),
            Text(
              "به Mita خوش اومدی",
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          "فعلاً به‌عنوان مهمان از محتواها استفاده می‌کنی. با ورود یا ساخت حساب، تجربه و تنظیمات شخصی خودت را همراه داشته باش.",
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
            height: 1.7,
          ),
        ),
        const SizedBox(height: 12),
        NeumorphicActionButton(
          expand: true,
          onPressed: () => Navigator.push(
            context,
            SlowMaterialPageRoute(builder: (_) => const AuthScreen()),
          ),
          child: const Text("ورود یا ساخت حساب"),
        ),
      ],
    );
    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(
        radius: 22,
        depth: 7,
        padding: const EdgeInsets.all(17),
        child: content,
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(padding: const EdgeInsets.all(17), child: content),
    );
  }
}

class _HomeProfileCard extends StatelessWidget {
  const _HomeProfileCard({
    required this.displayName,
    required this.email,
    required this.onTap,
  });

  final String displayName;
  final String email;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final profileInfo = Row(
      children: [
        CircleAvatar(
          radius: 23,
          backgroundColor: theme.extension<NeumorphicThemeData>()?.accent.withValues(alpha: 0.14) ?? colors.primaryContainer,
          child: Icon(
            Icons.person_rounded,
            color: theme.extension<NeumorphicThemeData>()?.accent ?? colors.onPrimaryContainer,
            size: 27,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(displayName, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              Text(email, maxLines: 1, overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.ltr,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Icon(Icons.chevron_left_rounded, color: colors.onSurfaceVariant),
      ],
    );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        profileInfo,
      ],
    );

    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(
        onTap: onTap,
        radius: 20,
        depth: 7,
        padding: const EdgeInsets.all(14),
        child: content,
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: content,
        ),
      ),
    );
  }
}

class _DailyQuoteCard extends StatelessWidget {
  final ItemEntity item;
  final String sourceLabel;
  const _DailyQuoteCard({required this.item, required this.sourceLabel});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final previewText = item.categoryType == CategoryType.music
        ? item.title
        : item.content;
    if (theme.extension<NeumorphicThemeData>() != null) {
      final neumorphic = theme.extension<NeumorphicThemeData>()!;
      return NeumorphicSurface(
        onTap: () => ItemDetailSheet.show(context, itemId: item.id),
        radius: 24,
        depth: 8,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(
                switch (item.categoryType) {
                  CategoryType.quotes => Icons.format_quote_rounded,
                  CategoryType.mantra => Icons.self_improvement_rounded,
                  CategoryType.music => Icons.headphones_rounded,
                },
                color: neumorphic.accent,
                size: 25,
              ),
              const SizedBox(width: 7),
              Expanded(child: Text(sourceLabel, style: theme.textTheme.labelLarge?.copyWith(color: neumorphic.accent, fontWeight: FontWeight.w800))),
              Icon(Icons.open_in_new_rounded, size: 17, color: neumorphic.mutedText),
            ]),
            const SizedBox(height: 14),
            Text(previewText, style: theme.textTheme.titleMedium?.copyWith(height: 1.8, fontWeight: FontWeight.w800, color: neumorphic.text)),
            const SizedBox(height: 12),
            Text(
              switch (item.categoryType) {
                CategoryType.quotes => "جمله انگیزشی • برای خواندن بیشتر لمس کن",
                CategoryType.mantra => "مانترا • برای تجربه این لحظه لمس کن",
                CategoryType.music => "صدای آرامش • برای شنیدن لمس کن",
              },
              style: theme.textTheme.labelSmall?.copyWith(color: neumorphic.mutedText),
            ),
          ],
        ),
      );
    }
    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => ItemDetailSheet.show(context, itemId: item.id),
        child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(
              switch (item.categoryType) {
                CategoryType.quotes => Icons.format_quote_rounded,
                CategoryType.mantra => Icons.self_improvement_rounded,
                CategoryType.music => Icons.headphones_rounded,
              },
              color: cs.primary,
              size: 25,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                sourceLabel,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: cs.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Icon(Icons.open_in_new_rounded, size: 17, color: cs.onSurfaceVariant),
          ]),
          const SizedBox(height: 14),
          Text(previewText, style: theme.textTheme.titleMedium?.copyWith(height: 1.8, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Text(
            switch (item.categoryType) {
              CategoryType.quotes => "جمله انگیزشی • برای خواندن بیشتر لمس کن",
              CategoryType.mantra => "مانترا • برای تجربه این لحظه لمس کن",
              CategoryType.music => "صدای آرامش • برای شنیدن لمس کن",
            },
            style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ])),
      ),
    );
  }
}


IconData _catalogIconData(String? key, IconData fallback) {
  switch (key) {
    case 'self_improvement': return Icons.self_improvement;
    case 'spa': return Icons.spa;
    case 'favorite': return Icons.favorite;
    case 'favorite_border': return Icons.favorite_border;
    case 'psychology': return Icons.psychology;
    case 'lightbulb': return Icons.lightbulb;
    case 'wb_sunny': return Icons.wb_sunny;
    case 'nightlight': return Icons.nightlight;
    case 'dark_mode': return Icons.dark_mode;
    case 'bolt': return Icons.bolt;
    case 'auto_awesome': return Icons.auto_awesome;
    case 'stars': return Icons.stars;
    case 'flag': return Icons.flag;
    case 'emoji_events': return Icons.emoji_events;
    case 'fitness_center': return Icons.fitness_center;
    case 'menu_book': return Icons.menu_book;
    case 'headphones': return Icons.headphones;
    case 'music_note': return Icons.music_note;
    case 'graphic_eq': return Icons.graphic_eq;
    case 'volunteer_activism': return Icons.volunteer_activism;
    case 'groups': return Icons.groups;
    case 'person': return Icons.person;
    case 'school': return Icons.school;
    case 'work': return Icons.work;
    case 'self_care': return Icons.health_and_safety;
    case 'water_drop': return Icons.water_drop;
    case 'local_florist': return Icons.local_florist;
    case 'air': return Icons.air;
    case 'check_circle': return Icons.check_circle;
    case 'schedule': return Icons.schedule;
    default: return fallback;
  }
}

class _CategoryCard extends StatelessWidget {
  final CategoryModel category;
  final VoidCallback onTap;
  const _CategoryCard({required this.category, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final data = switch (category.type) {
      CategoryType.mantra => (Icons.self_improvement_rounded, "جمله‌های مثبت برای ساختن حال بهتر", "MANTRA"),
      CategoryType.quotes => (Icons.format_quote_rounded, "کلماتی برای الهام گرفتن و ادامه دادن", "INSPIRATION"),
      CategoryType.music => (Icons.headphones_rounded, "لحظه‌ای فاصله از شلوغی روز", "MUSIC"),
    };
    if (theme.extension<NeumorphicThemeData>() != null) {
      final neumorphic = theme.extension<NeumorphicThemeData>()!;
      return NeumorphicSurface(
        onTap: onTap,
        radius: 22,
        depth: 7,
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Container(
            width: 52, height: 52,
            decoration: BoxDecoration(
              color: neumorphic.accent.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(17),
            ),
            child: Icon(_catalogIconData(category.icon, data.$1), color: neumorphic.accent, size: 27),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(data.$3, style: theme.textTheme.labelSmall?.copyWith(color: neumorphic.accent, letterSpacing: 1.1, fontWeight: FontWeight.w800)),
            const SizedBox(height: 3),
            Text(category.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900, color: neumorphic.text)),
            const SizedBox(height: 3),
            Text(category.description?.trim().isNotEmpty == true ? category.description! : data.$2, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: neumorphic.mutedText)),
          ])),
          const SizedBox(width: 8),
          Icon(Icons.arrow_forward_ios_rounded, size: 16, color: neumorphic.mutedText),
        ]),
      );
    }
    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap, borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.8))),
          child: Row(children: [
            Container(width: 52, height: 52, decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(17)),
              child: Icon(_catalogIconData(category.icon, data.$1), color: cs.onPrimaryContainer, size: 27)),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(data.$3, style: theme.textTheme.labelSmall?.copyWith(color: cs.primary, letterSpacing: 1.1, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(category.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              Text(category.description?.trim().isNotEmpty == true ? category.description! : data.$2, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ])),
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward_ios_rounded, size: 16, color: cs.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}

class _HomeError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _HomeError({required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(child: Padding(
    padding: const EdgeInsets.all(24),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.cloud_off_rounded, size: 38),
      const SizedBox(height: 10),
      Text(message, textAlign: TextAlign.center),
      const SizedBox(height: 12),
      NeumorphicIconActionButton(outlined: true, onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text("تلاش دوباره")),
    ]),
  ));
}
