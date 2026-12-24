import 'package:flutter/material.dart';
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";
import "package:mita_motivate/core/sync/central_sync_service.dart";
import 'package:mita_motivate/core/navigation/slow_material_page_route.dart';
import 'package:provider/provider.dart';

import 'package:mita_motivate/features/auth/presentation/providers/auth_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/personalization_screen.dart';
import '../../../auth/presentation/screens/auth_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<CentralSyncService>().refreshStatus();
    });
  }

  Future<void> _editName(BuildContext context, String currentName) async {
    final controller = TextEditingController(text: currentName);
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ویرایش نام'),
        content: NeumorphicInputSurface(child: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(labelText: 'نام نمایشی'),
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('انصراف'),
          ),
          NeumorphicActionButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !context.mounted) return;

    final success = await context.read<AuthProvider>().updateDisplayName(value);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success ? 'نام کاربری به‌روزرسانی شد.' : context.read<AuthProvider>().errorMessage ?? 'ذخیره انجام نشد.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final sync = context.watch<CentralSyncService>();
    final neumorphic = Theme.of(context).extension<NeumorphicThemeData>();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('حساب کاربری')),
        body: SafeArea(
          child: auth.isAuthenticated
              ? ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (neumorphic != null)
                      NeumorphicSurface(
                        shape: BoxShape.circle,
                        width: 72,
                        height: 72,
                        radius: 36,
                        padding: EdgeInsets.zero,
                        child: Center(
                          child: Text(
                            auth.displayName.isNotEmpty ? auth.displayName.characters.first.toUpperCase() : 'M',
                            style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: neumorphic.accent),
                          ),
                        ),
                      )
                    else
                      CircleAvatar(
                        radius: 36,
                        child: Text(
                          auth.displayName.isNotEmpty ? auth.displayName.characters.first.toUpperCase() : 'M',
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text(
                      auth.displayName,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(auth.email, textAlign: TextAlign.center),
                    const SizedBox(height: 24),
                    NeumorphicCard(
                      child: ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: const Text('نام نمایشی'),
                        subtitle: Text(auth.displayName),
                        trailing: const Icon(Icons.edit_outlined),
                        onTap: () => _editName(context, auth.displayName),
                      ),
                    ),
                    const SizedBox(height: 10),
                    NeumorphicCard(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.sync_rounded),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'همگام‌سازی اطلاعات',
                                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if (sync.isSyncing)
                                  const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              sync.lastSuccessfulSync == null
                                  ? 'هنوز همگام‌سازی موفقی ثبت نشده است.'
                                  : 'آخرین همگام‌سازی موفق: ${sync.lastSuccessfulSync!.toLocal().toString().substring(0, 16)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('تغییرات در انتظار ارسال', style: Theme.of(context).textTheme.bodySmall),
                                Text(
                                  sync.pendingChangesCount.toString(),
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              sync.isSyncing
                                  ? 'وضعیت: در حال همگام‌سازی'
                                  : sync.lastError != null
                                      ? 'وضعیت: نیازمند تلاش مجدد'
                                      : sync.pendingChangesCount > 0
                                          ? 'وضعیت: تغییرات محلی در انتظار ارسال'
                                          : 'وضعیت: همه تغییرات همگام شده‌اند',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (sync.lastError != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                sync.lastError!,
                                style: TextStyle(color: Theme.of(context).colorScheme.error),
                              ),
                            ],
                            const SizedBox(height: 12),
                            NeumorphicActionButton(
                              onPressed: sync.isSyncing
                                  ? null
                                  : () async {
                                      await sync.syncNow();
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            sync.lastError == null
                                                ? 'همگام‌سازی به پایان رسید.'
                                                : sync.lastError!,
                                          ),
                                        ),
                                      );
                                    },
                              child: Text(sync.isSyncing ? 'در حال همگام‌سازی...' : 'همگام‌سازی اکنون'),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'اعلان‌ها، علاقه‌مندی‌ها، ردپا و اطلاعات مسیر رشد فقط با اجرای همین دکمه همگام می‌شوند.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    NeumorphicCard(
                      child: ListTile(
                        leading: const Icon(Icons.tune_rounded),
                        title: const Text('تنظیمات و شخصی‌سازی'),
                        subtitle: const Text('ظاهر، رنگ‌ها و تجربه برنامه'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.of(context).push(
                          SlowMaterialPageRoute(
                            builder: (_) => const PersonalizationScreen(),
                          ),
                        ),
                      ),
                    ),
                    if (auth.isProfileLoading)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    if (auth.errorMessage != null)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          auth.errorMessage!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Theme.of(context).colorScheme.error),
                        ),
                      ),
                    const SizedBox(height: 16),
                    NeumorphicIconActionButton(outlined: true, 
                      onPressed: auth.isLoading
                          ? null
                          : () async {
                              await auth.signOut();
                              if (!context.mounted) return;
                              Navigator.of(context).popUntil((route) => route.isFirst);
                            },
                      icon: const Icon(Icons.logout),
                      label: const Text('خروج از حساب'),
                    ),
                  ],
                )
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (neumorphic != null)
                          NeumorphicSurface(
                            shape: BoxShape.circle,
                            width: 80,
                            height: 80,
                            radius: 40,
                            padding: EdgeInsets.zero,
                            child: Center(child: Icon(Icons.account_circle_outlined, size: 42, color: neumorphic.accent)),
                          )
                        else
                          const Icon(Icons.account_circle_outlined, size: 64),
                        const SizedBox(height: 16),
                        Text(
                          'فعلاً به‌صورت مهمان از Mita استفاده می‌کنی.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'برای همگام‌سازی علاقه‌مندی‌ها و اطلاعاتت بین دستگاه‌ها وارد شو یا حساب بساز.',
                          textAlign: TextAlign.center,
                        ),
                        NeumorphicCard(
                          child: ListTile(
                            leading: const Icon(Icons.tune_rounded),
                            title: const Text('تنظیمات و شخصی‌سازی'),
                            subtitle: const Text('اعلان‌ها، ظاهر، رنگ‌ها و تجربه برنامه'),
                            trailing: const Icon(Icons.chevron_left_rounded),
                            onTap: () => Navigator.of(context).push(
                              SlowMaterialPageRoute(
                                builder: (_) => const PersonalizationScreen(),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const SizedBox(height: 20),
                        NeumorphicActionButton(
                          onPressed: () => Navigator.of(context).push(
                            SlowMaterialPageRoute(builder: (_) => const AuthScreen()),
                          ),
                          child: const Text('ورود یا ثبت‌نام'),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
