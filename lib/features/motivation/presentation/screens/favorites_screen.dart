import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";
import "package:mita_motivate/features/motivation/data/models/item_entity.dart";
import "package:mita_motivate/features/motivation/data/models/mantra_item_model.dart";
import "package:mita_motivate/features/motivation/data/models/music_item_model.dart";
import "package:mita_motivate/features/motivation/data/models/quote_item_model.dart";
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/motion_entrance.dart";
import "package:provider/provider.dart";

import "../providers/motivation_provider.dart";
import "../widgets/item_card.dart";




enum FavoriteFilter { all, quotes, music, mantra }

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  FavoriteFilter _filter = FavoriteFilter.all;

  @override
  Widget build(BuildContext context) {
    final fav = context.watch<FavoritesProvider>();
    final motivation = context.watch<MotivationProvider>();

    // Reuse catalog items already loaded in memory; never trigger a repository
    // lookup from the Favorites screen.
    final itemsById = <String, ItemEntity>{
      for (final item in fav.items) item.id: item,
    };
    for (final item in motivation.cachedItems) {
      if (fav.isFavorite(item.id)) {
        itemsById.putIfAbsent(item.id, () => item);
      }
    }
    final all = itemsById.values.toList(growable: false);
    final filtered = _applyFilter(all);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text("علاقه‌مندی‌ها"), actions: [Padding(padding: const EdgeInsetsDirectional.only(end: 16), child: Center(child: Text("${all.length} مورد", style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))))]),
        body: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              NeumorphicSurface(
                radius: 20,
                depth: 5,
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Icon(Icons.favorite_rounded, color: Theme.of(context).colorScheme.error, size: 22),
                  const SizedBox(width: 10),
                  Expanded(child: Text("محتواهایی که برای خودت نگه داشته‌ای",
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800))),
                ]),
              ),
              const SizedBox(height: 14),
              _filterBar(all),
              const SizedBox(height: 12),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                  child: Text(
                    _emptyTextForFilter(),
                    textAlign: TextAlign.center,
                  ),
                )
                    : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final it = filtered[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: MotionEntrance(
                        delay: Duration(milliseconds: 45 * index.clamp(0, 6).toInt()),
                        child: ItemCard(
                      title: it.title,
                      subtitle: it.description?.trim().isNotEmpty == true ? it.description!.trim() : '',
                      trailing: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.10),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          fav.isFavorite(it.id)
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: fav.isFavorite(it.id)
                              ? Colors.redAccent
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                          size: 21,
                        ),
                      ),
                      onTap: () async {
                        await ItemDetailSheet.show(
                          context,
                          itemId: it.id,
                        );
                        if (context.mounted) {
                          context
                              .read<MotivationProvider>()
                              .clearSelectedItem();
                        }
                      },
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filterBar(List<ItemEntity> all) {
    final counts = _countByType(all);

    Widget chip(String label, FavoriteFilter f, int count) {
      final selected = _filter == f;
      if (Theme.of(context).extension<NeumorphicThemeData>() != null) {
        return NeumorphicSurface(
          onTap: () => setState(() => _filter = f),
          pressed: selected,
          radius: 14,
          depth: selected ? 3 : 6,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text("$label ($count)", style: TextStyle(
            color: selected ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          )),
        );
      }
      return FilterChip(
        selected: selected,
        label: Text("$label ($count)"),
        onSelected: (_) => setState(() => _filter = f),
      );
    }

    return Align(
      alignment: Alignment.centerRight,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          chip("همه", FavoriteFilter.all, counts.all),
          chip("انگیزشی", FavoriteFilter.quotes, counts.quotes),
          chip("موزیک", FavoriteFilter.music, counts.music),
          chip("مانترا", FavoriteFilter.mantra, counts.mantra),
        ],
      ),
    );
  }

  List<ItemEntity> _applyFilter(List<ItemEntity> all) {
    bool match(ItemEntity it) {
      return switch (_filter) {
        FavoriteFilter.all => true,
        FavoriteFilter.quotes => it is QuoteItemModel,
        FavoriteFilter.music => it is MusicItemModel,
        FavoriteFilter.mantra => it is MantraItemModel,
      };
    }

    final out = all.where(match).toList();

    // مرتب‌سازی: اول Quotes، بعد Music، بعد Mantra
    int rank(ItemEntity it) => switch (it) {
      QuoteItemModel _ => 0,
      MusicItemModel _ => 1,
      MantraItemModel _ => 2,
      _ => 3,
    };

    out.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      if (r != 0) return r;
      return a.title.compareTo(b.title);
    });

    return out;
  }

  String _emptyTextForFilter() {
    return switch (_filter) {
      FavoriteFilter.all => "هنوز چیزی به علاقه‌مندی‌ها اضافه نشده.",
      FavoriteFilter.quotes => "هنوز جمله‌ای به علاقه‌مندی‌ها اضافه نشده.",
      FavoriteFilter.music => "هنوز موزیکی به علاقه‌مندی‌ها اضافه نشده.",
      FavoriteFilter.mantra => "هنوز مانترایی به علاقه‌مندی‌ها اضافه نشده.",
    };
  }

  _Counts _countByType(List<ItemEntity> all) {
    var quotes = 0;
    var music = 0;
    var mantra = 0;

    for (final it in all) {
      if (it is QuoteItemModel) {
        quotes++;
      } else if (it is MusicItemModel) {
        music++;
      } else if (it is MantraItemModel) {
        mantra++;
      }
    }

    return _Counts(
      all: all.length,
      quotes: quotes,
      music: music,
      mantra: mantra,
    );
  }
}

class _Counts {
  final int all;
  final int quotes;
  final int music;
  final int mantra;

  const _Counts({
    required this.all,
    required this.quotes,
    required this.music,
    required this.mantra,
  });
}

