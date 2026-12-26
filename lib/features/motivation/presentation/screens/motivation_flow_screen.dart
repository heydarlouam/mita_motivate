import "package:flutter/material.dart";
import "package:mita_motivate/core/services/service_locator.dart";
import "package:mita_motivate/core/payments/myket_purchase_service.dart";
import "package:mita_motivate/core/orders/orders_cache_service.dart";
import "package:mita_motivate/features/auth/presentation/providers/auth_provider.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";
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

enum _PurchaseSheetStatus { purchased, cancelled, closed, failed }

class _PurchaseSheetResult {
  final _PurchaseSheetStatus status;
  final Object? error;
  final StackTrace? stackTrace;

  const _PurchaseSheetResult(
    this.status, {
    this.error,
    this.stackTrace,
  });
}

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
  Set<String> _verifiedSubcategoryIds = <String>{};

  String get _categoryDescription {
    final catalogDescription = widget.category.description?.trim();
    if (catalogDescription != null && catalogDescription.isNotEmpty) {
      return catalogDescription;
    }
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
    if (mounted) {
      setState(() {
        _step = _Step.subcategories;
        _selectedSub = null;
        _isLoadingStep = true;
      });
    }
    final loaded = await context.read<MotivationProvider>().loadSubcategories(widget.category.id);
    if (!mounted) return;

    // Read all verified Myket ownership from SQLite once; no per-card requests.
    try {
      final authenticated = context.read<AuthProvider>().isAuthenticated;
      final verifiedIds = authenticated
          ? await locator<OrdersCacheService>().readVerifiedSubcategoryIds()
          : <String>{};
      if (!mounted) return;
      _verifiedSubcategoryIds = verifiedIds;
      debugPrint('[MITA_PURCHASE_TRACE][LOCAL_CACHE] verified subcategories loaded; count=${verifiedIds.length}');
    } catch (error, stackTrace) {
      debugPrint('[MITA_PURCHASE_TRACE][LOCAL_CACHE] read failed; treating cached ownership as empty: $error');
      debugPrintStack(stackTrace: stackTrace);
      _verifiedSubcategoryIds = <String>{};
    }

    if (!mounted) return;
    setState(() => _isLoadingStep = false);
    if (!loaded) _showOfflineRequiredMessage();
  }

  Future<void> _loadItems(SubcategoryModel tappedSubcategory) async {
    if (_isLoadingStep) return;
    final trace = Stopwatch()..start();
    debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] tap; category=${widget.category.id}; subcategory=${tappedSubcategory.id}; access=${tappedSubcategory.accessLevel}; databaseId=${tappedSubcategory.databaseId}');
    // Do not replace the subcategory page with a skeleton while checking
    // local ownership or while the access bottom sheet is visible.
    final provider = context.read<MotivationProvider>();
    try {
      // Resolve against the catalog already loaded for this screen. No refresh
      // is performed when the user taps an individual subcategory.
      SubcategoryModel? activeSubcategory;
      for (final candidate in provider.subcategories) {
        if (candidate.categoryId == widget.category.id &&
            candidate.id == tappedSubcategory.id &&
            candidate.isPublished) {
          activeSubcategory = candidate;
          break;
        }
      }
      if (activeSubcategory == null) {
        debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] STOP; reason=subcategory_missing_or_unpublished');
        setState(() => _isLoadingStep = false);
        _showOfflineRequiredMessage();
        return;
      }

      debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] authoritative catalog item; slug=${activeSubcategory.id}; access=${activeSubcategory.accessLevel}; databaseId=${activeSubcategory.databaseId}; sku=${activeSubcategory.sku}');
      if (activeSubcategory.isPaid) {
        final authenticated = context.read<AuthProvider>().isAuthenticated;
        debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] paid item; authenticated=$authenticated');
        if (!authenticated) {
          setState(() => _isLoadingStep = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('برای خرید این بخش ابتدا وارد حساب کاربری شوید.')),
          );
          return;
        }

        final databaseId = activeSubcategory.databaseId;
        if (databaseId == null || databaseId.isEmpty) {
          setState(() => _isLoadingStep = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('شناسه پایگاه‌داده این بخش دریافت نشده است.')),
          );
          return;
        }

        final owned = _verifiedSubcategoryIds.contains(databaseId);
        debugPrint('[MITA_PURCHASE_TRACE][LOCAL_CACHE] ownership resolved from SQLite; owned=$owned; databaseId=$databaseId');

        if (!owned) {
          debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] PURCHASE CONFIRMATION SHEET OPEN');
          debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] CHECKOUT START; confirmation sheet remains visible');
          final purchaseResult = await _showPurchaseConfirmationSheet(
            activeSubcategory,
            onPurchase: () async {
              final checkoutWatch = Stopwatch()..start();
              debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] purchaseSubcategory CALL');
              final receipt = await locator<MyketPurchaseService>().purchaseSubcategory(databaseId);
              debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] purchaseSubcategory RETURN; elapsedMs=${checkoutWatch.elapsedMilliseconds}; receiptSubcategory=${receipt.subcategoryId}; expected=$databaseId; purchaseIdPresent=${receipt.purchaseId?.isNotEmpty == true}');
              if (receipt.subcategoryId != databaseId ||
                  receipt.purchaseId == null ||
                  receipt.purchaseId!.isEmpty) {
                throw StateError('رسید خرید با زیر‌دسته انتخاب‌شده مطابقت ندارد.');
              }
              // The service returns only after server verification.
              _verifiedSubcategoryIds.add(databaseId);
            },
          );
          if (!mounted) return;

          if (purchaseResult.status == _PurchaseSheetStatus.closed) return;
          if (purchaseResult.status == _PurchaseSheetStatus.cancelled) {
            debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] CHECKOUT CANCELLED BY USER');
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('خرید لغو شد. هر زمان خواستی می‌تونی دوباره تلاش کنی.')),
            );
            return;
          }
          if (purchaseResult.status == _PurchaseSheetStatus.failed) {
            debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] CHECKOUT ERROR: ${purchaseResult.error}');
            if (purchaseResult.stackTrace != null) {
              debugPrintStack(stackTrace: purchaseResult.stackTrace);
            }
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('خرید تکمیل نشد. لطفاً اتصال و وضعیت مایکت را بررسی و دوباره تلاش کن.')),
            );
            return;
          }
          setState(() {});
        } else {
          debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] already owned; checkout skipped');
        }
      } else {
        debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] free item; checkout skipped');
      }

      // Only after free access or a verified Myket receipt do we ask the provider for content.
      // Keep the already-rendered subcategory page stable until this point.
      if (mounted) setState(() => _isLoadingStep = true);
      debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] content load START; paid=${activeSubcategory.isPaid}');
      final loaded = await provider.loadItems(widget.category.id, activeSubcategory.id);
      debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] content load RESULT; loaded=$loaded; itemCount=${provider.items.length}; elapsedMs=${trace.elapsedMilliseconds}');
      if (!mounted) return;
      setState(() {
        _isLoadingStep = false;
        if (loaded) {
          _selectedSub = activeSubcategory;
          _step = _Step.items;
        }
      });
      if (!loaded) _showOfflineRequiredMessage();
    } catch (error, stackTrace) {
      debugPrint('[MITA_PURCHASE_TRACE][LEGACY_FLOW] FLOW ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() => _isLoadingStep = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('باز کردن این بخش انجام نشد: $error')),
      );
    }
  }

  Future<_PurchaseSheetResult> _showPurchaseConfirmationSheet(
    SubcategoryModel subcategory, {
    required Future<void> Function() onPurchase,
  }) async {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    var isProcessing = false;

    final result = await showModalBottomSheet<_PurchaseSheetResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            return PopScope(
              canPop: !isProcessing,
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    14,
                    24,
                    24 + MediaQuery.of(sheetContext).viewInsets.bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: colors.outlineVariant,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Icon(Icons.lock_open_rounded, size: 42, color: colors.primary),
                      const SizedBox(height: 14),
                      Text(
                        'دسترسی به محتوای ویژه',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'برای مشاهده «${subcategory.title}» ابتدا باید این مجموعه را خریداری کنی.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.7,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (subcategory.priceDisplay?.trim().isNotEmpty == true) ...[
                        const SizedBox(height: 14),
                        Text(
                          subcategory.priceDisplay!,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: colors.primary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: isProcessing
                            ? null
                            : () async {
                                setSheetState(() => isProcessing = true);
                                try {
                                  await onPurchase();
                                  if (sheetContext.mounted) {
                                    Navigator.of(sheetContext).pop(
                                      const _PurchaseSheetResult(_PurchaseSheetStatus.purchased),
                                    );
                                  }
                                } on MyketPurchaseCancelled {
                                  if (sheetContext.mounted) {
                                    Navigator.of(sheetContext).pop(
                                      const _PurchaseSheetResult(_PurchaseSheetStatus.cancelled),
                                    );
                                  }
                                } catch (error, stackTrace) {
                                  if (sheetContext.mounted) {
                                    Navigator.of(sheetContext).pop(
                                      _PurchaseSheetResult(
                                        _PurchaseSheetStatus.failed,
                                        error: error,
                                        stackTrace: stackTrace,
                                      ),
                                    );
                                  }
                                }
                              },
                        icon: isProcessing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.shopping_bag_outlined),
                        label: Text(isProcessing ? 'در حال اتصال به مایکت...' : 'خرید'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 15),
                        ),
                      ),
                      if (!isProcessing) ...[
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: () => Navigator.of(sheetContext).pop(
                            const _PurchaseSheetResult(_PurchaseSheetStatus.closed),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: const Text('بستن'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    return result ??
        const _PurchaseSheetResult(_PurchaseSheetStatus.closed);
  }

  void _showOfflineRequiredMessage() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text(
          'برای مشاهده این بخش، لطفاً اینترنت دستگاه خود را روشن کنید و دوباره تلاش کنید.',
          textAlign: TextAlign.right,
        ),
        behavior: SnackBarBehavior.floating,
      ));
  }


  @override
  Widget build(BuildContext context) {
    final p = context.watch<MotivationProvider>();
    return PopScope(
      canPop: _step == _Step.subcategories,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_step == _Step.detail) {
          setState(() => _step = _Step.items);
        } else if (_step == _Step.items) {
          setState(() => _step = _Step.subcategories);
        }
      },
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
    final visibleSubcategories = p.subcategories
        .where((sub) => sub.isPublished)
        .toList()
      ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    if (visibleSubcategories.isEmpty) {
      return const Center(child: Text("هنوز محتوایی در این دسته ثبت نشده."));
    }
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 28),
      children: [
        Material(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.58),
          borderRadius: BorderRadius.circular(26),
          child: InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.55)),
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
        ...List.generate(visibleSubcategories.length, (index) {
          final sub = visibleSubcategories[index];
          final fallbackDetails = _subcategoryDetails(sub.id);
          final catalogDescription = sub.description?.trim();
          final description = catalogDescription != null && catalogDescription.isNotEmpty
              ? catalogDescription
              : fallbackDetails.$1;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: MotionEntrance(
              key: ValueKey("subcategory-${sub.id}"),
              delay: Duration(milliseconds: 90 * index.clamp(0, 7).toInt()),
              duration: const Duration(milliseconds: 520),
              offset: Offset(index.isEven ? -0.12 : 0.12, 0.015),
              child: _SubcategoryTile(
                title: sub.title,
                description: description,
                icon: _catalogIconData(sub.iconKey, fallbackDetails.$2),
                accessLabel: sub.isPaid ? "ویژه" : "رایگان",
                priceLabel: sub.priceDisplay,
                isPaid: sub.isPaid,
                isPurchased: sub.isPaid &&
                    sub.databaseId != null &&
                    _verifiedSubcategoryIds.contains(sub.databaseId),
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
    final fallbackDetails = selected == null
        ? ("محتوای منتخب این مجموعه", Icons.auto_awesome_rounded)
        : _subcategoryDetails(selected.id);
    final selectedDescription = selected?.description?.trim();
    final details = (
      selectedDescription != null && selectedDescription.isNotEmpty
          ? selectedDescription
          : fallbackDetails.$1,
      fallbackDetails.$2,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 30),
      children: [
        // Return one level up: items -> selected subcategory list.
        Material(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.62),
          borderRadius: BorderRadius.circular(26),
          child: InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: () => setState(() {
              _step = _Step.subcategories;
            }),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.arrow_forward_rounded,
                          size: 18, color: cs.primary),
                      const SizedBox(width: 7),
                      Text(
                        "بازگشت به موضوع‌ها",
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
                  preview: item.description?.trim().isNotEmpty == true
                      ? item.description!
                      : item.content,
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
  final String accessLabel;
  final String? priceLabel;
  final bool isPaid;
  final bool isPurchased;
  final VoidCallback onTap;

  const _SubcategoryTile({
    required this.title,
    required this.description,
    required this.icon,
    required this.accessLabel,
    required this.priceLabel,
    required this.isPaid,
    required this.isPurchased,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final content = Row(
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
              Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 5),
              Text(description, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.45, color: cs.onSurfaceVariant)),
              const SizedBox(height: 7),
              Wrap(
                spacing: 7,
                runSpacing: 5,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: (isPaid ? cs.tertiary : cs.primary).withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      accessLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isPaid ? cs.tertiary : cs.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (isPaid && priceLabel?.trim().isNotEmpty == true)
                    Text(
                      priceLabel!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  if (isPaid && isPurchased)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        "خریداری شده",
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (isPaid)
          Icon(
            isPurchased ? Icons.lock_open_rounded : Icons.lock_rounded,
            size: 19,
            color: isPurchased ? cs.primary : cs.onSurfaceVariant,
          )
        else
          Icon(Icons.arrow_outward_rounded, size: 18, color: cs.onSurfaceVariant),
      ],
    );

    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(
        onTap: onTap,
        radius: 22,
        depth: 7,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 66),
          child: content,
        ),
      );
    }

    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 66),
            child: content,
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
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            number.toString().padLeft(2, "0"),
            style: theme.textTheme.labelLarge?.copyWith(
              color: cs.primary,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                    ),
                  ),
                  if (icon != null) ...[
                    const SizedBox(width: 8),
                    Icon(icon, size: 17, color: cs.onSurfaceVariant),
                  ],
                ],
              ),
              if (preview.trim().isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(preview, maxLines: 3, overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.55, color: cs.onSurfaceVariant)),
              ],
              const SizedBox(height: 12),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("مشاهده", style: theme.textTheme.labelMedium?.copyWith(color: cs.primary, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 5),
                  Icon(Icons.arrow_back_rounded, size: 15, color: cs.primary),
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
            decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.10), shape: BoxShape.circle),
            alignment: Alignment.center,
            child: const Icon(Icons.favorite_rounded, color: Colors.redAccent, size: 19),
          ),
        ],
      ],
    );
    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(
        onTap: onTap,
        radius: 20,
        depth: 7,
        padding: const EdgeInsets.all(16),
        child: content,
      );
    }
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
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.7)),
          ),
          child: content,
        ),
      ),
    );
  }
}
