import "package:flutter/material.dart";
import "package:mita_motivate/core/notifications/notification_service.dart";
import 'package:mita_motivate/features/motivation/data/models/motivation_models.dart';
import "package:mita_motivate/features/motivation/presentation/screens/favorites_screen.dart";
import "package:mita_motivate/features/motivation/presentation/screens/motivation_flow_screen.dart";
import "package:mita_motivate/features/motivation/presentation/screens/personalization_screen.dart";
import "package:provider/provider.dart";

import "../../domain/entities/motivation_entities.dart";
import "../providers/motivation_provider.dart";

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/motivation_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/favorites_screen.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/motivation_flow_screen.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/personalization_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _loaded = false;
  bool _askedPermissionThisEntry = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_askedPermissionThisEntry) return;
    _askedPermissionThisEntry = true;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final notif = context.read<NotificationService>();
      final granted = await notif.isPermissionGranted();
      if (granted) return;

      final ok = await showModalBottomSheet<bool>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        isScrollControlled: false,
        builder: (ctx) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.notifications_active_outlined),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "اعلان‌ها",
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    "برای یادآوری‌ها و نوتیف‌های روزانه، اعلان‌ها رو فعال کن.",
                    style: Theme.of(ctx).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text("فعلاً نه"),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text("فعال کن"),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          );
        },
      );

      if (ok == true) {
        await notif.requestPermission();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loaded) return;
      _loaded = true;
      context.read<MotivationProvider>().loadCategories();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<MotivationProvider>();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text("اپ انگیزشی")),
        drawer: Drawer(
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    "دسته‌بندی‌ها",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                const Divider(height: 1),
                if (p.isLoading && p.categories.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  Expanded(
                    child: ListView.builder(
                      itemCount: p.categories.length,
                      itemBuilder: (context, index) {
                        final cat = p.categories[index];
                        return ListTile(
                          title: Text(cat.title),
                          leading: Icon(_iconFor(cat.type)),
                          onTap: () {
                            Navigator.pop(context);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => MotivationFlowScreen(category: cat),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ListTile(
                  leading: const Icon(Icons.favorite),
                  title: const Text("علاقه‌مندی‌ها"),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const FavoritesScreen()),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.tune),
                  title: const Text("شخصی‌سازی"),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PersonalizationScreen()),
                    );
                  },
                ),
                const Divider(height: 1),
              ],
            ),
          ),
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.self_improvement,
                  size: 80,
                  color: Theme.of(context).primaryColor,
                ),
                const SizedBox(height: 24),
                Text(
                  "به اپلیکیشن ما خوش آمدید",
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  "از طریق منوی کناری به دسته‌بندی‌ها دسترسی پیدا کنید",
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _iconFor(CategoryType type) {
    return switch (type) {
      CategoryType.quotes => Icons.format_quote,
      CategoryType.music => Icons.music_note,
      CategoryType.mantra => Icons.self_improvement,
    };
  }
}
// class HomeScreen extends StatefulWidget {
//   const HomeScreen({super.key});
//
//   @override
//   State<HomeScreen> createState() => _HomeScreenState();
// }
//
// class _HomeScreenState extends State<HomeScreen> {
//   bool _loaded = false;
//
//   bool _askedPermissionThisEntry = false;
//
//   @override
//   void didChangeDependencies() {
//     super.didChangeDependencies();
//
//     if (_askedPermissionThisEntry) return;
//     _askedPermissionThisEntry = true;
//
//     WidgetsBinding.instance.addPostFrameCallback((_) async {
//       final notif = context.read<NotificationService>();
//       final granted = await notif.isPermissionGranted();
//       if (granted) return;
//
//       final ok = await showModalBottomSheet<bool>(
//         context: context,
//         useSafeArea: true,
//         showDragHandle: true,
//         isScrollControlled: false,
//         builder: (ctx) {
//           return Directionality(
//             textDirection: TextDirection.rtl,
//             child: Padding(
//               padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
//               child: Column(
//                 mainAxisSize: MainAxisSize.min,
//                 crossAxisAlignment: CrossAxisAlignment.stretch,
//                 children: [
//                   Row(
//                     children: [
//                       const Icon(Icons.notifications_active_outlined),
//                       const SizedBox(width: 10),
//                       Expanded(
//                         child: Text(
//                           "اعلان‌ها",
//                           style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
//                             fontWeight: FontWeight.bold,
//                           ),
//                         ),
//                       ),
//                     ],
//                   ),
//                   const SizedBox(height: 10),
//                   Text(
//                     "برای یادآوری‌ها و نوتیف‌های روزانه، اعلان‌ها رو فعال کن.",
//                     style: Theme.of(ctx).textTheme.bodyMedium,
//                   ),
//                   const SizedBox(height: 14),
//                   Row(
//                     children: [
//                       Expanded(
//                         child: OutlinedButton(
//                           onPressed: () => Navigator.pop(ctx, false),
//                           child: const Text("فعلاً نه"),
//                         ),
//                       ),
//                       const SizedBox(width: 12),
//                       Expanded(
//                         child: FilledButton(
//                           onPressed: () => Navigator.pop(ctx, true),
//                           child: const Text("فعال کن"),
//                         ),
//                       ),
//                     ],
//                   ),
//                   const SizedBox(height: 6),
//                 ],
//               ),
//             ),
//           );
//         },
//       );
//
//       if (ok == true) {
//         await notif.requestPermission();
//       }
//     });
//   }
//   @override
//   void initState() {
//     super.initState();
//     WidgetsBinding.instance.addPostFrameCallback((_) {
//       if (!mounted || _loaded) return;
//       _loaded = true;
//       context.read<MotivationProvider>().loadCategories();
//     });
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     final p = context.watch<MotivationProvider>();
//
//     return Directionality(
//       textDirection: TextDirection.rtl,
//       child: Scaffold(
//         appBar: AppBar(title: const Text("اپ انگیزشی")),
//         drawer: Drawer(
//           child: SafeArea(
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.stretch,
//               children: [
//                 const Padding(
//                   padding: EdgeInsets.all(16),
//                   child: Text(
//                     "دسته‌بندی‌ها",
//                     style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
//                   ),
//                 ),
//                 const Divider(height: 1),
//                 if (p.isLoading && p.categories.isEmpty)
//                   const Padding(
//                     padding: EdgeInsets.all(16),
//                     child: Center(child: CircularProgressIndicator()),
//                   )
//                 else
//                   Expanded(
//                     child: ListView.builder(
//                       itemCount: p.categories.length,
//                       itemBuilder: (context, index) {
//                         final cat = p.categories[index];
//                         return ListTile(
//                           title: Text(cat.title),
//                           leading: Icon(_iconFor(cat.type)),
//
//                           onTap: () {
//                             Navigator.pop(context);
//                             Navigator.push(
//                               context,
//                               MaterialPageRoute(
//                                 builder: (_) => MotivationFlowScreen(category: cat),
//                               ),
//                             );
//                           },
//                         );
//
//
//                       },
//                     ),
//                   ),
//
//                 ListTile(
//                   leading: const Icon(Icons.favorite),
//                   title: const Text("علاقه‌مندی‌ها"),
//                   onTap: () {
//                     Navigator.pop(context);
//                     Navigator.push(
//                       context,
//                       MaterialPageRoute(builder: (_) => const FavoritesScreen()),
//                     );
//                   },
//                 ),
//                 const Divider(height: 1),
//
//                 ListTile(
//                   leading: const Icon(Icons.tune),
//                   title: const Text("شخصی‌سازی"),
//                   onTap: () {
//                     Navigator.pop(context);
//                     Navigator.of(context).push(
//                       MaterialPageRoute(builder: (_) => const PersonalizationScreen()),
//                     );
//                   },
//                 ),
//                 const Divider(height: 1),
//               ],
//             ),
//           ),
//         ),
//         body: Padding(
//           padding: const EdgeInsets.all(16),
//           child: Center(
//             child: Text(
//               "به اپلیکیشن ما خوش امدید",
//               textAlign: TextAlign.center,
//               style: Theme.of(context).textTheme.titleMedium,
//             ),
//           ),
//         ),
//       ),
//     );
//   }
//
//   IconData _iconFor(CategoryType type) {
//     return switch (type) {
//       CategoryType.quotes => Icons.format_quote,
//       CategoryType.music => Icons.music_note,
//       CategoryType.mantra => Icons.self_improvement,
//
//
//     };
//   }
// }