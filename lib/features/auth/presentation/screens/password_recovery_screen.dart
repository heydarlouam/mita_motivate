import 'package:flutter/material.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';

class PasswordRecoveryScreen extends StatefulWidget {
  const PasswordRecoveryScreen({super.key});

  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final success = await context.read<AuthProvider>().updatePassword(_password.text);
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('رمز عبور با موفقیت تغییر کرد.')),
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('تغییر رمز عبور')),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: AdaptiveNeumorphicPanel(
                  padding: const EdgeInsets.all(24),
                  radius: 26,
                  depth: 8,
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.lock_reset, size: 56),
                    const SizedBox(height: 16),
                    const Text(
                      'رمز عبور جدیدت را وارد کن.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    NeumorphicInputSurface(child: TextFormField(
                      controller: _password,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        labelText: 'رمز عبور جدید',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                        ),
                      ),
                      validator: (value) =>
                          value == null || value.length < 8 ? 'حداقل ۸ کاراکتر وارد کنید.' : null,
                    )),
                    const SizedBox(height: 14),
                    NeumorphicInputSurface(child: TextFormField(
                      controller: _confirm,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'تکرار رمز عبور',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) =>
                          value != _password.text ? 'رمزهای عبور یکسان نیستند.' : null,
                    )),
                    if (auth.errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        auth.errorMessage!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 20),
                    NeumorphicActionButton(
                      onPressed: auth.isLoading ? null : _save,
                      child: auth.isLoading
                          ? const CircularProgressIndicator()
                          : const Text('ذخیره رمز جدید'),
                    ),
                  ],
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
