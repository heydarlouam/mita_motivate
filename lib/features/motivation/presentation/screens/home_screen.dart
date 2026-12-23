import "package:flutter/material.dart";
import "package:mita_motivate/core/navigation/slow_material_page_route.dart";
import "package:mita_motivate/core/notifications/notification_service.dart";
import "package:mita_motivate/features/account/presentation/screens/account_screen.dart";
import "package:mita_motivate/features/auth/presentation/providers/auth_provider.dart";
import "package:mita_motivate/features/auth/presentation/screens/auth_screen.dart";
import "package:mita_motivate/features/motivation/data/models/activity_stats.dart";
import "package:mita_motivate/features/motivation/data/models/category_model.dart";
import "package:mita_motivate/features/motivation/data/models/item_entity.dart";
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/motivation_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/user_activity_provider.dart";
import "package:mita_motivate/features/motivation/data/models/personalized_recommendation.dart";
import "package:mita_motivate/features/motivation/presentation/screens/favorites_screen.dart";
import "package:mita_motivate/features/motivation/presentation/screens/notifications_settings_screen.dart";
import "package:mita_motivate/features/motivation/presentation/screens/growth_journey_screen.dart";
import "package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart";
import "package:mita_motivate/features/motivation/presentation/screens/motivation_flow_screen.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/activity_week_chart.dart";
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
      ...activity.contentViews,
      ...playbackViews,
    ];
    final recommendation = PersonalizedRecommendationEngine.recommend(
      items: provider.cachedItems,
      favoriteIds: favorites.items.map((item) => item.id).toSet(),
      views: recommendationViews,
      now: DateTime.now(),
      userId: activity.currentUserId,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async {
              await provider.refreshHomeData();
              if (context.mounted) await context.read<UserActivityProvider>().load();
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
              children: [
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
                const _NotificationPermissionBanner(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _HomeQuickAction(
                        icon: Icons.favorite_border_rounded,
                        label: "علاقه‌مندی‌ها",
                        onTap: () => Navigator.push(
                          context,
                          SlowMaterialPageRoute(builder: (_) => const FavoritesScreen()),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _HomeQuickAction(
                        icon: Icons.notifications_active_outlined,
                        label: "اعلان‌ها",
                        onTap: () => Navigator.push(
                          context,
                          SlowMaterialPageRoute(builder: (_) => const NotificationsSettingsScreen()),
                        ),
                      ),
                    ),
                  ],
                ),

              if (recommendation != null) ...[
                const SizedBox(height: 24),
                _heading("لحظه‌ای برای خودت", "DAILY INSPIRATION"),
                const SizedBox(height: 10),
                MotionEntrance(
                  delay: const Duration(milliseconds: 70),
                  child: _DailyQuoteCard(
                  item: recommendation.item,
                  sourceLabel: recommendation.reason,
                )),
              ],
              const SizedBox(height: 26),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: _heading("از کجا شروع کنیم؟", "EXPLORE")),
                Text(categories.length.toString() + " مجموعه", style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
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
                      onTap: () => Navigator.push(
                        context,
                        SlowMaterialPageRoute(
                          builder: (_) => MotivationFlowScreen(category: entry.value),
                        ),
                      ),
                    ),
                  ),
                )),
              const SizedBox(height: 12),
              const MotionEntrance(
                delay: Duration(milliseconds: 260),
                child: _JourneyCard(),
              ),
              ],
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

class _NotificationPermissionBanner extends StatefulWidget {
  const _NotificationPermissionBanner();

  @override
  State<_NotificationPermissionBanner> createState() =>
      _NotificationPermissionBannerState();
}

class _NotificationPermissionBannerState
    extends State<_NotificationPermissionBanner> with WidgetsBindingObserver {
  bool? _granted;
  bool _working = false;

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
    final granted = await context.read<NotificationService>().isPermissionGranted();
    if (mounted) setState(() => _granted = granted);
  }

  Future<void> _enable() async {
    if (_working) return;
    setState(() => _working = true);
    final service = context.read<NotificationService>();
    var granted = false;
    try {
      granted = await service.requestPermission();
    } catch (_) {}
    if (!granted && mounted) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text("اعلان‌ها هنوز فعال نیستند"),
          content: const Text(
            "اگر قبلاً درخواست را رد کرده‌ای، از تنظیمات گوشی اجازه اعلان‌های Mita را فعال کن.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("بعداً"),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.pop(dialogContext);
                await service.openApplicationSettings();
              },
              child: const Text("تنظیمات برنامه"),
            ),
          ],
        ),
      );
    }
    if (mounted) {
      setState(() {
        _granted = granted;
        _working = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_granted != false) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.notifications_off_outlined, color: colors.error, size: 25),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "یادآوری‌های روزانه خاموش‌اند",
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                "تا وقتی اعلان‌ها فعال نباشند، Mita نمی‌تواند یادآوری‌های برنامه‌ریزی‌شده را به تو نشان بدهد.",
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: NeumorphicActionButton(
                  onPressed: _working ? null : _enable,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: _working
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text("فعال‌سازی اعلان‌ها"),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(
        radius: 18,
        depth: 5,
        padding: const EdgeInsets.all(14),
        child: content,
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(padding: const EdgeInsets.all(14), child: content),
    );
  }
}

class _HomeQuickAction extends StatelessWidget {
  const _HomeQuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (Theme.of(context).extension<NeumorphicThemeData>() != null) {
      final colors = Theme.of(context).extension<NeumorphicThemeData>()!;
      return NeumorphicSurface(
        onTap: onTap,
        radius: 16,
        depth: 6,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: colors.accent, size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(label, style: TextStyle(color: colors.text, fontWeight: FontWeight.w700))),
          ],
        ),
      );
    }
    return NeumorphicIconActionButton(outlined: true, 
      onPressed: onTap,
      icon: Icon(icon),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        alignment: Alignment.center,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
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

    if (theme.extension<NeumorphicThemeData>() != null) {
      final neumorphic = theme.extension<NeumorphicThemeData>()!;
      return NeumorphicSurface(
        onTap: onTap,
        radius: 20,
        depth: 7,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 23,
              backgroundColor: neumorphic.accent.withValues(alpha: 0.14),
              child: Icon(Icons.person_rounded, color: neumorphic.accent, size: 27),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(displayName, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900, color: neumorphic.text)),
                  const SizedBox(height: 3),
                  Text(email, maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr,
                    style: theme.textTheme.bodySmall?.copyWith(color: neumorphic.mutedText)),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_left_rounded, color: neumorphic.mutedText),
          ],
        ),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 23,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  Icons.person_rounded,
                  color: colors.onPrimaryContainer,
                  size: 27,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_left_rounded, color: colors.onSurfaceVariant),
            ],
          ),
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
      color: cs.surfaceContainerHighest.withOpacity(0.72),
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
            Text(data.$2, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: neumorphic.mutedText)),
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
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: cs.outlineVariant.withOpacity(0.8))),
          child: Row(children: [
            Container(width: 52, height: 52, decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(17)),
              child: Icon(_catalogIconData(category.icon, data.$1), color: cs.onPrimaryContainer, size: 27)),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(data.$3, style: theme.textTheme.labelSmall?.copyWith(color: cs.primary, letterSpacing: 1.1, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(category.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              Text(data.$2, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ])),
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward_ios_rounded, size: 16, color: cs.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}

class _JourneyCard extends StatelessWidget {
  const _JourneyCard();

  void _showJourneyGuide(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final items = const [
          ("فعالیت امروز", "فعالیت‌هایی که امروز در Mita انجام داده‌ای."),
          ("هدف روزانه", "یک هدف واقع‌بینانه انتخاب کن و هر روز قدم کوچکی بردار."),
          ("روزهای پیاپی", "تعداد روزهایی که استمرار فعالیتت را حفظ کرده‌ای."),
          ("امتیاز XP", "با فعالیت‌های معنادار امتیاز تجربه و سطح رشد می‌گیری."),
          ("مسیر رشد", "تقویم، چالش‌ها و نشان‌های افتخار را در صفحه مسیر رشد ببین."),
        ];
        return Directionality(
          textDirection: TextDirection.rtl,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetContext).size.height * 0.85),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Text("راهنمای مسیر تو در Mita", style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                const SizedBox(height: 14),
                for (final item in items)
                  _GuideSection(
                    icon: Icons.auto_awesome_rounded,
                    title: item.$1,
                    description: item.$2,
                  ),
                const SizedBox(height: 12),
                NeumorphicActionButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text("متوجه شدم"),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _chooseDailyGoal(
    BuildContext context,
    UserActivityProvider activity,
  ) async {
    const choices = [1, 2, 3, 5, 7, 10, 15, 20];
    final selected = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text("هدف روزانه‌ات رو انتخاب کن",
                style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text("تعداد محتواهایی که دوست داری هر روز باز کنی.",
                style: Theme.of(sheetContext).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                )),
              const SizedBox(height: 18),
              Wrap(
                spacing: 9,
                runSpacing: 9,
                children: [
                  for (final value in choices)
                    ChoiceChip(
                      label: Text("$value فعالیت"),
                      selected: activity.dailyGoal == value,
                      onSelected: (_) => Navigator.pop(sheetContext, value),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || !context.mounted) return;
    final saved = await activity.updateDailyGoal(selected);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(
        saved ? "هدف روزانه روی $selected فعالیت تنظیم شد." : "ذخیره هدف انجام نشد. دوباره تلاش کن.",
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activity = context.watch<UserActivityProvider>();
    final favorites = context.watch<FavoritesProvider>();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final stats = ActivityStats.fromRows(
      activity.dailyProgress,
      dailyGoal: activity.dailyGoal,
    );
    final streakLabel = stats.currentStreak >= 90 ? "90+" : stats.currentStreak.toString();

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text("مسیر تو در Mita",
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
            ),
            IconButton(
              tooltip: "راهنمای مسیر تو در Mita",
              visualDensity: VisualDensity.compact,
              onPressed: () => _showJourneyGuide(context),
              icon: const Icon(Icons.help_outline_rounded),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(child: _Metric(
              value: activity.isSignedIn ? stats.todayCount.toString() : "—",
              label: "فعالیت امروز",
            )),
            Container(width: 1, height: 38, color: cs.outlineVariant),
            Expanded(child: _Metric(
              value: favorites.items.length.toString(),
              label: "علاقه‌مندی‌ها",
            )),
          ],
        ),
        if (activity.isSignedIn) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              Text("هدف روزانه", style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
              IconButton(
                tooltip: "تنظیم هدف روزانه",
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.edit_rounded, size: 18),
                onPressed: () => _chooseDailyGoal(context, activity),
              ),
              const Spacer(),
              Text("${stats.todayCount} از ${stats.dailyGoal}",
                style: theme.textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: stats.goalProgress,
              minHeight: 9,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            stats.goalReached
                ? "آفرین! هدف امروزت رو کامل کردی."
                : "${stats.dailyGoal - stats.todayCount} فعالیت دیگه تا رسیدن به هدف امروز.",
            style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: _Metric(value: streakLabel, label: "روز پیاپی")),
              Container(width: 1, height: 38, color: cs.outlineVariant),
              Expanded(child: _Metric(value: stats.activeDaysLast7.toString(), label: "روز فعال در ۷ روز")),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(child: _Metric(value: activity.xpTotal.toString(), label: "امتیاز رشد XP")),
              const SizedBox(width: 8),
              Expanded(
                child: NeumorphicIconActionButton(tonal: true, 
                  onPressed: () => Navigator.push(
                    context,
                    SlowMaterialPageRoute(builder: (_) => const GrowthJourneyScreen()),
                  ),
                  icon: const Icon(Icons.explore_rounded, size: 18),
                  label: const Text("مسیر رشد من"),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          ActivityWeekChart(rows: activity.dailyProgress),
        ] else ...[
          const SizedBox(height: 12),
          Text(
            "برای ذخیره فعالیت‌ها، مشاهده روزهای پیاپی و دنبال‌کردن هدفت، وارد حساب کاربری شو.",
            style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.5),
          ),
        ],
      ],
    );

    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(
        radius: 22,
        depth: 8,
        padding: const EdgeInsets.all(18),
        child: content,
      );
    }
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: content,
    );
  }
}

class _GuideSection extends StatelessWidget {
  const _GuideSection({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: colors.secondaryContainer,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: colors.onSecondaryContainer, size: 21),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(description, style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant, height: 1.7,
              )),
            ],
          ),
        ),
      ],
    );

    if (theme.extension<NeumorphicThemeData>() != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: NeumorphicSurface(
          radius: 16,
          depth: 5,
          padding: const EdgeInsets.all(12),
          child: content,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 17),
      child: content,
    );
  }
}

class _Metric extends StatelessWidget {
  final String value;
  final String label;
  const _Metric({required this.value, required this.label});
  @override
  Widget build(BuildContext context) => Column(children: [
    Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
    const SizedBox(height: 3),
    Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
  ]);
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
