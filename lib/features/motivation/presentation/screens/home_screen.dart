import "package:flutter/material.dart";
import "package:mita_motivate/core/notifications/notification_service.dart";
import "package:mita_motivate/features/account/presentation/screens/account_screen.dart";
import "package:mita_motivate/features/motivation/data/models/activity_stats.dart";
import "package:mita_motivate/features/motivation/data/models/category_model.dart";
import "package:mita_motivate/features/motivation/data/models/item_entity.dart";
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/motivation_provider.dart";
import "package:mita_motivate/features/motivation/presentation/providers/user_activity_provider.dart";
import "package:mita_motivate/features/motivation/data/models/personalized_recommendation.dart";
import "package:mita_motivate/features/motivation/presentation/screens/favorites_screen.dart";
import "package:mita_motivate/features/motivation/presentation/screens/growth_journey_screen.dart";
import "package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart";
import "package:mita_motivate/features/motivation/presentation/screens/motivation_flow_screen.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/activity_week_chart.dart";
import "package:mita_motivate/features/motivation/presentation/screens/personalization_screen.dart";
import "package:provider/provider.dart";

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _askedPermission = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_askedPermission) return;
    _askedPermission = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final notifications = context.read<NotificationService>();
      if (await notifications.isPermissionGranted() || !mounted) return;
      final enable = await showModalBottomSheet<bool>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text("یادآوری‌های روزانه", style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              const Text("برای دریافت یادآوری‌های انگیزشی، اعلان‌ها را فعال کن."),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("فعلاً نه"))),
                const SizedBox(width: 10),
                Expanded(child: FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("فعال کن"))),
              ]),
            ]),
          ),
        ),
      );
      if (enable == true) await notifications.requestPermission();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MotivationProvider>();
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
        appBar: AppBar(
          title: const Text("mita", style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.4)),
          actions: [
            IconButton(tooltip: "علاقه‌مندی‌ها", icon: const Icon(Icons.favorite_border_rounded),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FavoritesScreen()))),
            IconButton(tooltip: "حساب کاربری", icon: const Icon(Icons.account_circle_outlined),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountScreen()))),
          ],
        ),
        drawer: _drawer(context, provider),
        body: RefreshIndicator(
          onRefresh: () async {
            await provider.loadAllData();
            if (context.mounted) await context.read<UserActivityProvider>().load();
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
            children: [
              _welcome(theme),
              if (recommendation != null) ...[
                const SizedBox(height: 24),
                _heading("لحظه‌ای برای خودت", "DAILY INSPIRATION"),
                const SizedBox(height: 10),
                _DailyQuoteCard(
                  item: recommendation.item,
                  sourceLabel: recommendation.reason,
                ),
              ],
              const SizedBox(height: 26),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: _heading("از کجا شروع کنیم؟", "EXPLORE")),
                Text(categories.length.toString() + " مجموعه", style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ]),
              const SizedBox(height: 12),
              if (provider.isLoading && categories.isEmpty)
                const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()))
              else if (provider.error != null && categories.isEmpty)
                _HomeError(message: provider.error!, onRetry: provider.loadCategories)
              else
                ...categories.map((category) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _CategoryCard(category: category, onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => MotivationFlowScreen(category: category)))),
                )),
              const SizedBox(height: 12),
              const _JourneyCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _welcome(ThemeData theme) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? "صبح بخیر" : hour < 17 ? "روز بخیر" : "عصر بخیر";
    final message = hour < 12 ? "امروز را با یک فکر خوب شروع کن."
        : hour < 17 ? "چند لحظه مکث کن و به خودت فرصت بده."
        : "امروز هر طور که گذشت، برای آرامش وقت هست.";
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft,
          colors: [cs.primaryContainer, cs.secondaryContainer.withOpacity(0.75)]),
      ),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text("یک مکث برای خودت", style: theme.textTheme.labelLarge?.copyWith(color: cs.onPrimaryContainer.withOpacity(0.8), fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(greeting + " ✨", style: theme.textTheme.headlineSmall?.copyWith(color: cs.onPrimaryContainer, fontWeight: FontWeight.w900)),
          const SizedBox(height: 7),
          Text(message, style: theme.textTheme.bodyMedium?.copyWith(color: cs.onPrimaryContainer, height: 1.55)),
        ])),
        const SizedBox(width: 12),
        Container(width: 58, height: 58, decoration: BoxDecoration(color: cs.surface.withOpacity(0.55), shape: BoxShape.circle),
          child: Icon(Icons.spa_rounded, size: 31, color: cs.onPrimaryContainer)),
      ]),
    );
  }

  Widget _heading(String title, String eyebrow) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(eyebrow, style: Theme.of(context).textTheme.labelSmall?.copyWith(letterSpacing: 1.3, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.primary)),
    const SizedBox(height: 4),
    Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
  ]);

  Widget _drawer(BuildContext context, MotivationProvider provider) => Drawer(
    child: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Padding(padding: EdgeInsets.all(18), child: Text("mita", style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900))),
      const Divider(height: 1),
      Expanded(child: ListView(children: [
        for (final category in provider.categories)
          ListTile(leading: Icon(_iconFor(category.type)), title: Text(category.title), onTap: () {
            Navigator.pop(context);
            Navigator.push(context, MaterialPageRoute(builder: (_) => MotivationFlowScreen(category: category)));
          }),
        const Divider(),
        ListTile(leading: const Icon(Icons.favorite_border_rounded), title: const Text("علاقه‌مندی‌ها"), onTap: () {
          Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const FavoritesScreen()));
        }),
        ListTile(leading: const Icon(Icons.tune_rounded), title: const Text("شخصی‌سازی"), onTap: () {
          Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const PersonalizationScreen()));
        }),
        ListTile(leading: const Icon(Icons.account_circle_outlined), title: const Text("حساب کاربری"), onTap: () {
          Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountScreen()));
        }),
      ])),
    ])),
  );

  IconData _iconFor(CategoryType type) => switch (type) {
    CategoryType.quotes => Icons.format_quote_rounded,
    CategoryType.music => Icons.headphones_rounded,
    CategoryType.mantra => Icons.self_improvement_rounded,
  };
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
              child: Icon(data.$1, color: cs.onPrimaryContainer, size: 27)),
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
        final colors = theme.colorScheme;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.82,
            minChildSize: 0.55,
            maxChildSize: 0.95,
            builder: (context, scrollController) => ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(22, 4, 22, 30),
              children: [
                Text(
                  "راهنمای مسیر تو در Mita",
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "اینجا می‌تونی روند رشدت رو ببینی، برای خودت هدف بذاری و قدم‌های کوچکت رو به عادت‌های ماندگار تبدیل کنی.",
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 20),
                _GuideSection(
                  icon: Icons.today_rounded,
                  title: "فعالیت امروز",
                  description: "تعداد دفعاتی که امروز محتواهای Mita رو باز کرده‌ای. با مرور مانتراها، جمله‌های انگیزشی و محتوای صوتی، این عدد بیشتر می‌شه.",
                ),
                _GuideSection(
                  icon: Icons.favorite_rounded,
                  title: "علاقه‌مندی‌ها",
                  description: "تعداد محتواهایی که به علاقه‌مندی‌ها اضافه کرده‌ای؛ این عدد جدا از فعالیت روزانه است.",
                ),
                _GuideSection(
                  icon: Icons.flag_rounded,
                  title: "هدف روزانه",
                  description: "برای خودت یک هدف قابل انجام انتخاب کن. نوار پیشرفت نشان می‌ده چقدر به هدفت نزدیک شدی. با دکمه ویرایش می‌تونی هدف رو تغییر بدی.",
                ),
                _GuideSection(
                  icon: Icons.local_fire_department_rounded,
                  title: "روزهای پیاپی و روزهای فعال",
                  description: "روز پیاپی یعنی چند روز متوالی فعالیت ثبت کرده‌ای. اگر امروز هنوز فعالیتی نداشته باشی، استمرار تا دیروز هم حفظ می‌شه. روزهای فعال در ۷ روز، تعداد روزهایی رو نشون می‌ده که در هفته اخیر حداقل یک فعالیت داشتی.",
                ),
                _GuideSection(
                  icon: Icons.stars_rounded,
                  title: "امتیاز XP و سطح رشد",
                  description: "با ثبت فعالیت امتیاز تجربه می‌گیری. برای هر نوع فعالیت در هر روز، ۱۰ XP فقط یک بار حساب می‌شه؛ باز و بسته‌کردن تکراری همان نوع محتوا در همان روز امتیاز اضافه نمی‌کنه. با جمع‌کردن XP از Beginner به Explorer، Achiever و Master می‌رسی.",
                ),
                _GuideSection(
                  icon: Icons.calendar_month_rounded,
                  title: "تقویم رشد",
                  description: "در صفحه مسیر رشد من، تقویم شمسی رو می‌بینی. رنگ پررنگ‌تر یعنی فعالیت بیشتری در آن روز ثبت شده. روی هر روز بزن تا تعداد فعالیت‌های همان روز نمایش داده بشه و با فلش‌ها ماه‌ها رو جابه‌جا کن.",
                ),
                _GuideSection(
                  icon: Icons.military_tech_rounded,
                  title: "نشان‌های افتخار",
                  description: "نشان‌ها با رسیدن به نقطه‌های مشخص باز می‌شن؛ مثل اولین فعالیت، ۷ روز استمرار، ۵۰ یا ۱۰۰ فعالیت و رسیدن به سطح Explorer.",
                ),
                _GuideSection(
                  icon: Icons.rocket_launch_rounded,
                  title: "چالش‌های روزانه و هفتگی",
                  description: "چالش‌ها قدم‌های کوچکی برای همراه‌ماندن با برنامه‌اند؛ مثل مرور سه محتوا، تجربه دو نوع محتوا، کامل‌کردن یک فایل صوتی یا فعال‌بودن در چهار روز از هفته. نوار هر چالش میزان پیشرفتت رو نشان می‌ده.",
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withOpacity(0.65),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.tips_and_updates_rounded, color: colors.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "پیشنهاد Mita: لازم نیست از روز اول همه هدف‌ها رو کامل کنی. با یک هدف کوچک و واقع‌بینانه شروع کن؛ استمرار از تعداد زیاد فعالیت مهم‌تره.",
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.7,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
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
              Text(
                "هدف روزانه‌ات رو انتخاب کن",
                style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "تعداد محتواهایی که دوست داری هر روز باز کنی.",
                style: Theme.of(sheetContext).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                ),
              ),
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
      SnackBar(
        content: Text(
          saved
              ? "هدف روزانه روی $selected فعالیت تنظیم شد."
              : "ذخیره هدف انجام نشد. دوباره تلاش کن.",
        ),
      ),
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
    final streakLabel = stats.currentStreak >= 90
        ? "90+"
        : stats.currentStreak.toString();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "مسیر تو در Mita",
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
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
              Expanded(
                child: _Metric(
                  value: activity.isSignedIn ? stats.todayCount.toString() : "—",
                  label: "فعالیت امروز",
                ),
              ),
              Container(width: 1, height: 38, color: cs.outlineVariant),
              Expanded(
                child: _Metric(
                  value: favorites.items.length.toString(),
                  label: "علاقه‌مندی‌ها",
                ),
              ),
            ],
          ),
          if (activity.isSignedIn) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                Text(
                  "هدف روزانه",
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                IconButton(
                  tooltip: "تنظیم هدف روزانه",
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  onPressed: () => _chooseDailyGoal(context, activity),
                ),
                const Spacer(),
                Text(
                  "${stats.todayCount} از ${stats.dailyGoal}",
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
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
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _Metric(
                    value: streakLabel,
                    label: "روز پیاپی",
                  ),
                ),
                Container(width: 1, height: 38, color: cs.outlineVariant),
                Expanded(
                  child: _Metric(
                    value: stats.activeDaysLast7.toString(),
                    label: "روز فعال در ۷ روز",
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: _Metric(
                    value: activity.xpTotal.toString(),
                    label: "امتیاز رشد XP",
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const GrowthJourneyScreen(),
                      ),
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
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 17),
      child: Row(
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
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.7,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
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
      OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text("تلاش دوباره")),
    ]),
  ));
}
