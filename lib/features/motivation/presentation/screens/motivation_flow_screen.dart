import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/features/motivation/data/models/category_model.dart";
import "package:mita_motivate/features/motivation/data/models/mantra_item_model.dart";
import "package:mita_motivate/features/motivation/data/models/music_item_model.dart";
import "package:mita_motivate/features/motivation/data/models/quote_item_model.dart";
import "package:mita_motivate/features/motivation/data/models/subcategory_model.dart";
import "package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart";
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/motion_entrance.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/screen_skeletons.dart";
import "package:provider/provider.dart";

import "../providers/motivation_provider.dart";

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

enum _Step { subcategories, items, detail }

class MotivationFlowScreen extends StatefulWidget {
  final CategoryModel category;

  const MotivationFlowScreen({super.key, required this.category});

  @override
  State<MotivationFlowScreen> createState() => _MotivationFlowScreenState();
}

class _MotivationFlowScreenState extends State<MotivationFlowScreen> {
  _Step _step = _Step.subcategories;
  SubcategoryModel? _selectedSub;
  bool _loadedSubcategories = false;
  bool _isLoadingStep = true;

  String get _categoryDescription {
    switch (widget.category.id) {
      case "mantra":
        return "با تکرار جمله‌های کوتاه و مثبت، روزت رو با تمرکز و آرامش بیشتری شروع کن.";
      case "quotes":
        return "برای هر حال‌وهوا و هر هدف، جمله‌ای پیدا کن که بهت انگیزه حرکت بده.";
      case "music":
        return "چند دقیقه از شلوغی فاصله بگیر و با موسیقی، ذهنت رو آروم‌تر کن.";
      default:
        return "محتوای مورد علاقه‌ات رو انتخاب کن و از همین‌جا شروع کن.";
    }
  }

  IconData get _categoryIcon {
    switch (widget.category.id) {
      case "mantra":
        return Icons.self_improvement_rounded;
      case "quotes":
        return Icons.format_quote_rounded;
      case "music":
        return Icons.headphones_rounded;
      default:
        return Icons.auto_awesome_rounded;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loadedSubcategories) return;
      _loadedSubcategories = true;
      _loadSubcategories();
    });
  }

  Future<void> _loadSubcategories() async {
    if (mounted) setState(() => _isLoadingStep = true);
    await context.read<MotivationProvider>().loadSubcategories(widget.category.id);
    if (!mounted) return;
    setState(() {
      _step = _Step.subcategories;
      _selectedSub = null;
      _isLoadingStep = false;
    });
  }

  Future<void> _loadItems(SubcategoryModel sub) async {
    setState(() => _isLoadingStep = true);
    await context.read<MotivationProvider>().loadItems(widget.category.id, sub.id);
    if (!mounted) return;
    setState(() {
      _selectedSub = sub;
      _step = _Step.items;
      _isLoadingStep = false;
    });
  }

  Future<bool> _onWillPop() async {
    if (_step == _Step.detail) {
      setState(() => _step = _Step.items);
      return false;
    }
    if (_step == _Step.items) {
      setState(() {
        _step = _Step.subcategories;
      });
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<MotivationProvider>();
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SafeArea(
            top: true,
            bottom: false,
            child: _body(p),
          ),
        ),
      ),
    );
  }

  Widget _body(MotivationProvider p) {
    if (_isLoadingStep) {
      return _step == _Step.items
          ? const ContentListSkeleton()
          : const CategoryListSkeleton();
    }

    if (p.error != null &&
        ((_step == _Step.subcategories && p.subcategories.isEmpty) ||
            (_step == _Step.items && p.items.isEmpty))) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 38),
              const SizedBox(height: 12),
              Text(p.error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _step == _Step.subcategories
                    ? _loadSubcategories
                    : () => _selectedSub == null ? null : _loadItems(_selectedSub!),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text("تلاش دوباره"),
              ),
            ],
          ),
        ),
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      reverseDuration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.025, 0),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey(_step),
        child: switch (_step) {
          _Step.subcategories => _subcategoriesView(p),
          _Step.items => _itemsView(p),
          _Step.detail => _detailView(p),
        },
      ),
    );
  }

  Widget _subcategoriesView(MotivationProvider p) {
    if (p.subcategories.isEmpty) {
      return const Center(child: Text("هنوز محتوایی در این دسته ثبت نشده."));
    }
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        Material(
          color: cs.surfaceContainerHighest.withOpacity(0.58),
          borderRadius: BorderRadius.circular(26),
          child: InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: cs.outlineVariant.withOpacity(0.55)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Icon(_catalogIconData(widget.category.icon, _categoryIcon), size: 29, color: cs.primary),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.category.title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          _categoryDescription,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.65,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.home_rounded, size: 17, color: cs.primary),
                            const SizedBox(width: 6),
                            Text(
                              "بازگشت به صفحه اصلی",
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: cs.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 26),
        Text("از کجا شروع کنیم؟",
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 5),
        Text("موضوعی رو انتخاب کن تا محتواهای مرتبط رو ببینی.",
            style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 14),
        ...List.generate(p.subcategories.length, (index) {
          final sub = p.subcategories[index];
          final details = _subcategoryDetails(sub.id);
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: MotionEntrance(
              key: ValueKey("subcategory-${sub.id}"),
              delay: Duration(milliseconds: 90 * index.clamp(0, 7).toInt()),
              duration: const Duration(milliseconds: 520),
              offset: Offset(index.isEven ? -0.12 : 0.12, 0.015),
              child: _SubcategoryTile(
                title: sub.title,
                description: details.$1,
                icon: _catalogIconData(sub.iconKey, details.$2),
                onTap: () => _loadItems(sub),
              ),
            ),
          );
        }),
      ],
    );
  }

  (String, IconData) _subcategoryDetails(String id) {
    switch (id) {
      case "morning":
        return ("شروعی پرانرژی برای روزت", Icons.wb_sunny_outlined);
      case "calm":
        return ("آرام کردن ذهن و رها شدن از تنش", Icons.spa_outlined);
      case "law_of_attraction":
        return ("تمرکز روی باورها و خواسته‌ها", Icons.auto_awesome_outlined);
      case "wealth":
        return ("ذهنیت رشد و فراوانی", Icons.trending_up_rounded);
      case "love":
        return ("عشق، پذیرش و ارزشمندی", Icons.favorite_border_rounded);
      case "nature":
        return ("آرامش با صدای طبیعت", Icons.nature_outlined);
      case "study":
        return ("همراهی برای تمرکز و مطالعه", Icons.menu_book_outlined);
      default:
        return ("محتوای منتخب این موضوع", Icons.arrow_forward_rounded);
    }
  }

  Widget _itemsView(MotivationProvider p) {
    final favorites = context.watch<FavoritesProvider>();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final selected = _selectedSub;
    final details = selected == null
        ? ("محتوای منتخب این مجموعه", Icons.auto_awesome_rounded)
        : _subcategoryDetails(selected.id);

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 30),
      children: [
        // A distinct collection header and an obvious route back to topics.
        Material(
          color: cs.surfaceContainerHighest.withOpacity(0.62),
          borderRadius: BorderRadius.circular(26),
          child: InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: () => Navigator.of(context).pop(),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.home_rounded,
                          size: 18, color: cs.primary),
                      const SizedBox(width: 7),
                      Text(
                        "بازگشت به صفحه اصلی",
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: cs.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      Icon(details.$2, size: 25, color: cs.primary),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    selected?.title ?? widget.category.title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    details.$1,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.55,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        "${p.items.length} مورد برای انتخاب",
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          "انتخاب کن و ادامه بده",
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          "یکی از موارد زیر را باز کن.",
          style: theme.textTheme.bodySmall?.copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        if (p.items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 42),
            child: Column(
              children: [
                Icon(Icons.inbox_outlined,
                    size: 46, color: cs.onSurfaceVariant),
                const SizedBox(height: 12),
                const Text("هنوز آیتمی در این بخش وجود نداره."),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => setState(() {
                    _step = _Step.subcategories;
                  }),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text("بازگشت به موضوع‌ها"),
                ),
              ],
            ),
          )
        else
          ...List.generate(p.items.length, (index) {
            final item = p.items[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: MotionEntrance(
                key: ValueKey("collection-item-${item.id}"),
                delay: Duration(milliseconds: 75 * index.clamp(0, 8).toInt()),
                duration: const Duration(milliseconds: 480),
                offset: Offset(index.isEven ? -0.10 : 0.10, 0.01),
                child: _CollectionItemTile(
                  number: index + 1,
                  title: item.title,
                  icon: item.iconKey == null || item.iconKey!.isEmpty ? null : _catalogIconData(item.iconKey, Icons.article_outlined),
                  preview: item.content,
                  isFavorite: favorites.isFavorite(item.id),
                  onTap: () => ItemDetailSheet.show(context, itemId: item.id),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _detailView(MotivationProvider p) {
    final item = p.selectedItem;
    if (item == null) return const Center(child: Text("جزئیات یافت نشد."));

    final header = switch (item) {
      QuoteItemModel _ => "جمله انگیزشی",
      MusicItemModel _ => "موزیک",
      MantraItemModel _ => "مانترا",
      _ => "جزئیات",
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(header, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          NeumorphicCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(item.content, style: const TextStyle(fontSize: 18, height: 1.7)),
            ),
          ),
          if (item is MusicItemModel) ...[
            const SizedBox(height: 12),
            Text("مدت: ${item.durationSec ?? "-"} ثانیه"),
            const SizedBox(height: 4),
            Text("منبع: ${item.source ?? "-"}"),
          ],
        ],
      ),
    );
  }
}

class _SubcategoryTile extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final VoidCallback onTap;

  const _SubcategoryTile({
    required this.title,
    required this.description,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 94),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: cs.outlineVariant.withOpacity(0.7)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(theme.brightness == Brightness.dark ? 0.12 : 0.035),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: cs.surfaceContainerHighest,
                ),
                child: Icon(icon, color: cs.primary, size: 23),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.45,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.arrow_outward_rounded, size: 18, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
 
class _CollectionItemTile extends StatelessWidget {
  final int number;
  final String title;
  final IconData? icon;
  final String preview;
  final bool isFavorite;
  final VoidCallback onTap;

  const _CollectionItemTile({
    required this.number,
    required this.title,
    this.icon,
    required this.preview,
    required this.isFavorite,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: cs.outlineVariant.withOpacity(0.7)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: cs.primary.withOpacity(0.09),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: icon == null
                    ? Text(number.toString().padLeft(2, "0"), style: theme.textTheme.labelLarge?.copyWith(color: cs.primary, fontWeight: FontWeight.w900))
                    : Icon(icon, color: cs.primary, size: 22),
              ),
              const SizedBox(width: 13),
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
                    if (preview.trim().isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Text(
                        preview,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          height: 1.55,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          "مشاهده",
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: cs.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Icon(Icons.arrow_back_rounded,
                            size: 15, color: cs.primary),
                      ],
                    ),
                  ],
                ),
              ),
              if (isFavorite) ...[
                const SizedBox(width: 10),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.favorite_rounded,
                    color: Colors.redAccent,
                    size: 19,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
