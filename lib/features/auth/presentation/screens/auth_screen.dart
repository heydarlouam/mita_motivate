import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart';
import 'package:mita_motivate/core/sync/central_sync_service.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isRegister = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    final centralSync = context.read<CentralSyncService>();

    final success = _isRegister
        ? await auth.signUp(
            email: _emailController.text,
            password: _passwordController.text,
            displayName: _nameController.text,
          )
        : await auth.signIn(
            email: _emailController.text,
            password: _passwordController.text,
          );

    var syncSucceeded = true;
    if (success && auth.isAuthenticated && !auth.deviceTransferRequired) {
      // Login and completed registration are explicit lifecycle events. Run
      // the existing central sync pipeline without changing its domains.
      try {
        syncSucceeded = await centralSync.syncNow();
      } catch (_) {
        // Authentication remains successful if the post-login sync cannot run.
        syncSucceeded = false;
      }
    }

    final registrationNeedsEmailConfirmation = _isRegister &&
        auth.errorMessage?.startsWith('ثبت‌نام انجام شد؛ برای فعال‌سازی حساب') == true;
    if (success || registrationNeedsEmailConfirmation) {
      TextInput.finishAutofillContext(shouldSave: true);
    }

    if (!mounted) return;
    if (success && auth.isAuthenticated && !auth.deviceTransferRequired) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      if (!syncSucceeded) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'ورود انجام شد، اما همگام‌سازی کامل نشد. اطلاعات محلی حفظ شده‌اند؛ بعداً از تنظیمات دوباره تلاش کن.',
            ),
          ),
        );
      }
    } else if (success && _isRegister) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ثبت‌نام انجام شد. اکنون ایمیل خود را بررسی کنید.')),
      );
    }
  }

  Future<void> _transferAccount() async {
    final auth = context.read<AuthProvider>();
    final transferred = await auth.transferAccountToThisDevice();
    if (!mounted || !transferred) return;
    final sync = context.read<CentralSyncService>();
    final syncSucceeded = await sync.syncNow();
    if (!mounted) return;
    Navigator.of(context).pop();
    if (!syncSucceeded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حساب منتقل شد؛ بازیابی اطلاعات کامل نشد. از تنظیمات دوباره همگام‌سازی کنید.')),
      );
    }
  }

  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ابتدا ایمیل معتبر خود را وارد کنید.')),
      );
      return;
    }
    final success = await context.read<AuthProvider>().resetPassword(email);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'اگر حسابی با این ایمیل وجود داشته باشد، راهنمای بازیابی ارسال می‌شود.'
              : context.read<AuthProvider>().errorMessage ?? 'درخواست بازیابی انجام نشد.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final centralSync = context.watch<CentralSyncService>();
    final theme = Theme.of(context);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(_isRegister ? 'ساخت حساب کاربری' : 'ورود به حساب')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: AutofillGroup(
                  child: Form(
                    key: _formKey,
                    child: AdaptiveNeumorphicPanel(
                    padding: const EdgeInsets.all(24),
                    radius: 26,
                    depth: 8,
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(Icons.auto_awesome, size: 54, color: theme.colorScheme.primary),
                      const SizedBox(height: 12),
                      Text(
                        _isRegister ? 'به Mita خوش آمدی' : 'خوش برگشتی',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _isRegister
                            ? 'برای ذخیره و همگام‌سازی اطلاعاتت حساب بساز.'
                            : 'برای دسترسی به اطلاعات ذخیره‌شده وارد شو.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 28),
                      if (_isRegister) ...[
                        NeumorphicInputSurface(child: TextFormField(
                          controller: _nameController,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'نام نمایشی',
                            prefixIcon: Icon(Icons.person_outline),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) return 'نام را وارد کنید.';
                            return null;
                          },
                        )),
                        const SizedBox(height: 14),
                      ],
                      NeumorphicInputSurface(child: TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.username, AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'ایمیل',
                          prefixIcon: Icon(Icons.email_outlined),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final email = value?.trim() ?? '';
                          if (!email.contains('@') || !email.contains('.')) {
                            return 'ایمیل معتبر وارد کنید.';
                          }
                          return null;
                        },
                      )),
                      const SizedBox(height: 14),
                      NeumorphicInputSurface(child: TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        autofillHints: _isRegister
                            ? const [AutofillHints.newPassword]
                            : const [AutofillHints.password],
                        textInputAction: _isRegister ? TextInputAction.next : TextInputAction.done,
                        decoration: InputDecoration(
                          labelText: 'رمز عبور',
                          prefixIcon: const Icon(Icons.lock_outline),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                            icon: Icon(_obscurePassword ? Icons.visibility : Icons.visibility_off),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.length < 8) return 'رمز عبور حداقل ۸ کاراکتر باشد.';
                          return null;
                        },
                        onFieldSubmitted: (_) {
                          if (!_isRegister) _submit();
                        },
                      )),
                      if (_isRegister) ...[
                        const SizedBox(height: 14),
                        NeumorphicInputSurface(child: TextFormField(
                          controller: _confirmController,
                          obscureText: _obscureConfirm,
                          autofillHints: const [AutofillHints.newPassword],
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            labelText: 'تکرار رمز عبور',
                            prefixIcon: const Icon(Icons.lock_reset_outlined),
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
                              icon: Icon(_obscureConfirm ? Icons.visibility : Icons.visibility_off),
                            ),
                          ),
                          validator: (value) {
                            if (value != _passwordController.text) return 'رمزهای عبور یکسان نیستند.';
                            return null;
                          },
                          onFieldSubmitted: (_) => _submit(),
                        )),
                      ],
                      if (!_isRegister)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: auth.isLoading ? null : _forgotPassword,
                            child: const Text('فراموشی رمز عبور؟'),
                          ),
                        ),
                      if (auth.deviceTransferRequired) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Column(
                            children: [
                              Icon(Icons.devices_other_outlined, size: 34),
                              SizedBox(height: 8),
                              Text('این حساب روی دستگاه دیگری فعال است.', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold)),
                              SizedBox(height: 6),
                              Text('این گزینه انتقال اضطراری است؛ دستگاه قبلی فوراً از دسترسی ابری خارج می‌شود و اطلاعات همگام‌نشده آن منتقل نمی‌شوند.', textAlign: TextAlign.center),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        NeumorphicActionButton(
                          onPressed: auth.isLoading || centralSync.isSyncing ? null : _transferAccount,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 13),
                            child: Text('انتقال اضطراری به این گوشی'),
                          ),
                        ),
                      ],
                      if (auth.deviceTransferRequired) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.devices_other_outlined, size: 34),
                              SizedBox(height: 8),
                              Text('این حساب روی دستگاه دیگری فعال است.', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold)),
                              SizedBox(height: 6),
                              Text('با انتقال اضطراری، این گوشی فعال و دستگاه قبلی از دسترسی به اطلاعات ابری خارج می‌شود. برای حفظ آخرین اطلاعات، ابتدا در گوشی قبلی همگام‌سازی و خروج عادی انجام بده.', textAlign: TextAlign.center),
                              SizedBox(height: 8),
                              Text(
                                auth.activeDeviceLastSyncAt == null
                                    ? 'زمان آخرین پشتیبان در دسترس نیست.'
                                    : 'آخرین همگام‌سازی موفق: ${auth.activeDeviceLastSyncAt!.toString().substring(0, 16)}',
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        NeumorphicActionButton(
                          onPressed: auth.isLoading || centralSync.isSyncing ? null : _transferAccount,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 13),
                            child: Text('انتقال حساب به این گوشی'),
                          ),
                        ),
                      ],
                      if (auth.errorMessage != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          auth.errorMessage!,
                          style: TextStyle(color: theme.colorScheme.error),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 18),
                      NeumorphicActionButton(
                        onPressed: auth.isLoading || centralSync.isSyncing ? null : _submit,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          child: auth.isLoading || centralSync.isSyncing
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(
                                centralSync.isSyncing
                                    ? 'در حال همگام‌سازی...'
                                    : _isRegister
                                        ? 'ثبت‌نام'
                                        : 'ورود',
                              ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: auth.isLoading || centralSync.isSyncing
                            ? null
                            : () => setState(() {
                                  _isRegister = !_isRegister;
                                  auth.errorMessage = null;
                                }),
                        child: Text(
                          _isRegister ? 'قبلاً حساب ساخته‌ای؟ ورود' : 'حساب نداری؟ ثبت‌نام کن',
                        ),
                      ),
                    ],
                    ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
