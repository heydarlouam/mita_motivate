import 'package:flutter/material.dart';
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";
import 'package:mita_motivate/core/navigation/slow_material_page_route.dart';
import 'package:provider/provider.dart';

import 'package:mita_motivate/features/auth/presentation/providers/auth_provider.dart';
import 'package:mita_motivate/core/auth/account_local_data_cleanup_service.dart';
import 'package:mita_motivate/core/sync/central_sync_service.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/user_activity_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/personalization_screen.dart';
import 'package:mita_motivate/features/account/presentation/screens/orders_screen.dart';
import 'package:mita_motivate/features/account/presentation/screens/transactions_screen.dart';
import 'package:mita_motivate/features/account/presentation/screens/purchases_screen.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/permission_status_banner.dart';
import '../../../auth/presentation/screens/auth_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  Future<void> _showSecureLogoutSheet() async {
    final didLogout = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _SecureLogoutSheet(),
    );
    if (didLogout == true && mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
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
                    const PermissionStatusBanner(showWhenGranted: true),
                    const SizedBox(height: 12),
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
                      child: ListTile(
                        leading: const Icon(Icons.receipt_long_rounded),
                        title: const Text('سفارش‌های من'),
                        subtitle: const Text('مشاهده وضعیت خریدها و استعلام سفارش‌های ناموفق'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.of(context).push(
                          SlowMaterialPageRoute(builder: (_) => const OrdersScreen()),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    NeumorphicCard(
                      child: ListTile(
                        leading: const Icon(Icons.shopping_bag_outlined),
                        title: const Text('خریدهای من'),
                        subtitle: const Text('مشاهده خریدهایی که توسط مایکت تأیید شده‌اند'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.of(context).push(
                          SlowMaterialPageRoute(builder: (_) => const PurchasesScreen()),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    NeumorphicCard(
                      child: ListTile(
                        leading: const Icon(Icons.account_balance_wallet_outlined),
                        title: const Text('تراکنش‌های من'),
                        subtitle: const Text('سوابق مالی و وضعیت تراکنش‌های مایکت'),
                        trailing: const Icon(Icons.chevron_left_rounded),
                        onTap: () => Navigator.of(context).push(
                          SlowMaterialPageRoute(builder: (_) => const TransactionsScreen()),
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
                    NeumorphicIconActionButton(
                      outlined: true,
                      onPressed: auth.isLoading ? null : _showSecureLogoutSheet,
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
                        const PermissionStatusBanner(showWhenGranted: true),
                        const SizedBox(height: 12),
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

class _SecureLogoutSheet extends StatefulWidget {
  const _SecureLogoutSheet();

  @override
  State<_SecureLogoutSheet> createState() => _SecureLogoutSheetState();
}

class _SecureLogoutSheetState extends State<_SecureLogoutSheet> {
  bool _isSyncing = false;
  bool _syncCompleted = false;
  bool _isLoggingOut = false;
  String? _errorMessage;

  Future<void> _syncBeforeLogout() async {
    if (_isSyncing || _isLoggingOut) return;
    setState(() {
      _isSyncing = true;
      _errorMessage = null;
    });

    final sync = context.read<CentralSyncService>();
    try {
      final success = await sync.syncNow();
      if (!mounted) return;
      final noPendingChanges = sync.pendingChangesCount == 0;
      setState(() {
        _isSyncing = false;
        _syncCompleted = success && noPendingChanges;
        _errorMessage = _syncCompleted
            ? null
            : sync.lastError ??
                (noPendingChanges
                    ? 'همگام‌سازی کامل نشد. دوباره تلاش کن.'
                    : 'هنوز تغییرات همگام‌نشده‌ای وجود دارد. دوباره تلاش کن.');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSyncing = false;
        _syncCompleted = false;
        _errorMessage = 'همگام‌سازی انجام نشد. اتصال اینترنت را بررسی و دوباره تلاش کن.';
      });
    }
  }

  Future<void> _logoutSecurely() async {
    if (!_syncCompleted || _isLoggingOut) return;
    final auth = context.read<AuthProvider>();
    final favorites = context.read<FavoritesProvider>();
    final activity = context.read<UserActivityProvider>();
    final centralSync = context.read<CentralSyncService>();
    final cleanup = locator<AccountLocalDataCleanupService>();
    final userId = auth.user?.id;
    if (userId == null) {
      setState(() => _errorMessage = 'حساب کاربری فعال پیدا نشد.');
      return;
    }

    setState(() {
      _isLoggingOut = true;
      _errorMessage = null;
    });

    try {
      // The cleanup service rechecks the pending count before deleting data.
      await cleanup.clearUserData(userId);
      final signedOut = await auth.signOut();
      if (!signedOut) {
        throw StateError(auth.errorMessage ?? 'خروج از حساب انجام نشد.');
      }
      // Clear account-scoped provider snapshots from memory before returning
      // to the guest home screen.
      await favorites.refreshLocalForCurrentAccount();
      await activity.load();
      await centralSync.resetAfterLogout();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoggingOut = false;
        _syncCompleted = false;
        _errorMessage = error is StateError
            ? error.toString().replaceFirst('Bad state: ', '')
            : 'خروج امن انجام نشد. دوباره تلاش کن.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sync = context.watch<CentralSyncService>();
    final busy = _isSyncing || _isLoggingOut;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              _syncCompleted ? Icons.verified_user_outlined : Icons.warning_amber_rounded,
              size: 36,
              color: _syncCompleted
                  ? theme.colorScheme.primary
                  : theme.colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              'خروج امن از حساب',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _syncCompleted
                  ? 'همگام‌سازی با موفقیت انجام شد. پس از خروج، اطلاعات محلی این حساب از دستگاه پاک می‌شود. انتخاب محتوا برای اعلان‌ها، رویدادهای خام ردپا و تنظیمات شخصیِ فقط محلی (مثل تم و اندازه متن) از Supabase بازیابی نمی‌شوند.'
                  : 'با خروج، اطلاعات محلی این حساب از دستگاه پاک می‌شود. انتخاب محتوا برای اعلان‌ها، رویدادهای خام ردپا و تنظیمات شخصیِ فقط محلی روی همین دستگاه نگهداری می‌شوند. برای حفظ اطلاعات قابل همگام‌سازی، ابتدا باید Sync کامل شود.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.7,
              ),
            ),
            if (_errorMessage != null || sync.lastError != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMessage ?? sync.lastError!,
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : _syncCompleted
                      ? _logoutSecurely
                      : _syncBeforeLogout,
              icon: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(_syncCompleted ? Icons.logout_rounded : Icons.sync_rounded),
              label: Text(
                _isSyncing
                    ? 'در حال همگام‌سازی...'
                    : _isLoggingOut
                        ? 'در حال خروج امن...'
                        : _syncCompleted
                            ? 'خروج امن'
                            : 'همگام‌سازی',
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: busy ? null : () => Navigator.of(context).pop(false),
              child: const Text('انصراف'),
            ),
          ],
        ),
      ),
    );
  }
}

