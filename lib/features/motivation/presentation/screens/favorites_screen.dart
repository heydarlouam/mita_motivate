import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/data/models/motivation_models.dart";
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart";
import "package:provider/provider.dart";

import "../providers/motivation_provider.dart";
import "../widgets/item_card.dart";

import "../../domain/entities/motivation_entities.dart";

import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart";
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
    final all = fav.items;
    final filtered = _applyFilter(all);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text("علاقه‌مندی‌ها")),
        body: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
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
                    return ItemCard(
                      title: it.title,
                      trailing: Icon(
                        fav.isFavorite(it.id)
                            ? Icons.favorite
                            : Icons.favorite_border,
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
        FavoriteFilter.quotes => it is QuoteItemEntity,
        FavoriteFilter.music => it is MusicItemEntity,
        FavoriteFilter.mantra => it is MantraItemEntity,
      };
    }

    final out = all.where(match).toList();

    // مرتب‌سازی اختیاری: اول Quotes، بعد Music، بعد Mantra
    int rank(ItemEntity it) => switch (it) {
      QuoteItemEntity _ => 0,
      MusicItemEntity _ => 1,
      MantraItemEntity _ => 2,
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
      if (it is QuoteItemEntity) quotes++;
      else if (it is MusicItemEntity) music++;
      else if (it is MantraItemEntity) mantra++;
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


// enum FavoriteFilter { all, quotes, music, mantra }
//
// class FavoritesScreen extends StatefulWidget {
//   const FavoritesScreen({super.key});
//
//   @override
//   State<FavoritesScreen> createState() => _FavoritesScreenState();
// }
//
// class _FavoritesScreenState extends State<FavoritesScreen> {
//   FavoriteFilter _filter = FavoriteFilter.all;
//
//   @override
//   Widget build(BuildContext context) {
//     // final p = context.watch<MotivationProvider>();
//     // final all = p.favoriteItems;
//     final fav = context.watch<FavoritesProvider>();
//     final all = fav.items;
//     final filtered = _applyFilter(all);
//
//     return Directionality(
//       textDirection: TextDirection.rtl,
//       child: Scaffold(
//         appBar: AppBar(title: const Text("علاقه‌مندی‌ها")),
//         body: Padding(
//           padding: const EdgeInsets.all(12),
//           child: Column(
//             children: [
//               _filterBar(all),
//               const SizedBox(height: 12),
//               Expanded(
//                 child: filtered.isEmpty
//                     ? Center(
//                   child: Text(
//                     _emptyTextForFilter(),
//                     textAlign: TextAlign.center,
//                   ),
//                 )
//                     : ListView.builder(
//                   itemCount: filtered.length,
//                   itemBuilder: (context, index) {
//                     final it = filtered[index];
//
//
//
//                     return ItemCard(
//                       title: it.title,
//
//                       trailing: Icon(
//                         fav.isFavorite(it.id)
//                             ? Icons.favorite
//                             : Icons.favorite_border,
//                       ),
//                       onTap: () async {
//                         await ItemDetailSheet.show(
//                           context,
//                           itemId: it.id,
//                         );
//                         if (context.mounted) {
//                           context
//                               .read<MotivationProvider>()
//                               .clearSelectedItem();
//                         }
//                       },
//                     );
//                   },
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }
//
//   Widget _filterBar(List<ItemEntity> all) {
//     final counts = _countByType(all);
//
//     Widget chip(String label, FavoriteFilter f, int count) {
//       final selected = _filter == f;
//       return FilterChip(
//         selected: selected,
//         label: Text("$label"),
//         onSelected: (_) => setState(() => _filter = f),
//       );
//     }
//
//     return Align(
//       alignment: Alignment.centerRight,
//       child: Wrap(
//         spacing: 8,
//         runSpacing: 8,
//         children: [
//           chip("همه", FavoriteFilter.all, counts.all),
//           chip("انگیزشی", FavoriteFilter.quotes, counts.quotes),
//           chip("موزیک", FavoriteFilter.music, counts.music),
//           chip("مانترا", FavoriteFilter.mantra, counts.mantra),
//         ],
//       ),
//     );
//   }
//
//   List<ItemEntity> _applyFilter(List<ItemEntity> all) {
//     bool match(ItemEntity it) {
//       return switch (_filter) {
//         FavoriteFilter.all => true,
//         FavoriteFilter.quotes => it is QuoteItemEntity,
//         FavoriteFilter.music => it is MusicItemEntity,
//         FavoriteFilter.mantra => it is MantraItemEntity,
//       };
//     }
//
//     final out = all.where(match).toList();
//
//     // مرتب‌سازی اختیاری: اول Quotes، بعد Music، بعد Mantra (یا هرچی دوست داری)
//     int rank(ItemEntity it) => switch (it) {
//       QuoteItemEntity _ => 0,
//       MusicItemEntity _ => 1,
//       MantraItemEntity _ => 2,
//       _ => 3,
//     };
//
//     out.sort((a, b) {
//       final r = rank(a).compareTo(rank(b));
//       if (r != 0) return r;
//       return a.title.compareTo(b.title);
//     });
//
//     return out;
//   }
//
//   String _emptyTextForFilter() {
//     return switch (_filter) {
//       FavoriteFilter.all => "هنوز چیزی به علاقه‌مندی‌ها اضافه نشده.",
//       FavoriteFilter.quotes => "هنوز جمله‌ای به علاقه‌مندی‌ها اضافه نشده.",
//       FavoriteFilter.music => "هنوز موزیکی به علاقه‌مندی‌ها اضافه نشده.",
//       FavoriteFilter.mantra => "هنوز مانترایی به علاقه‌مندی‌ها اضافه نشده.",
//     };
//   }
//
//   _Counts _countByType(List<ItemEntity> all) {
//     var quotes = 0;
//     var music = 0;
//     var mantra = 0;
//
//     for (final it in all) {
//       if (it is QuoteItemEntity) quotes++;
//       else if (it is MusicItemEntity) music++;
//       else if (it is MantraItemEntity) mantra++;
//     }
//
//     return _Counts(
//       all: all.length,
//       quotes: quotes,
//       music: music,
//       mantra: mantra,
//     );
//   }
// }
//
// class _Counts {
//   final int all;
//   final int quotes;
//   final int music;
//   final int mantra;
//
//   const _Counts({
//     required this.all,
//     required this.quotes,
//     required this.music,
//     required this.mantra,
//   });
// }