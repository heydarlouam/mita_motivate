import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mita_motivate/core/monitoring/mita_error_reporter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider({
    required this.onPasswordRecovery,
    this.onUserChanged,
  }) {
    _user = _client.auth.currentUser;
    unawaited(_applyUserChanged(_user?.id).catchError((error) {
      debugPrint('[MITA_AUTH] initial local scope switch failed: $error');
    }));
    _authSubscription = _client.auth.onAuthStateChange.listen((state) async {
      _user = state.session?.user;
      // Switch the active local profile before notifying screens about the
      // newly authenticated identity. Duplicate SDK events share one operation.
      try {
        await _applyUserChanged(_user?.id);
      } catch (error) {
        debugPrint('[MITA_AUTH] local scope switch failed: $error');
      }
      if (state.event == AuthChangeEvent.passwordRecovery) {
        onPasswordRecovery();
      }
      await _loadProfile();
      notifyListeners();
    });
    unawaited(_loadProfile());
    initialDeviceCheck = _user != null ? _claimInstallation(transfer: false) : Future<void>.value();
  }

  final VoidCallback onPasswordRecovery;
  final Future<void> Function(String? userId)? onUserChanged;
  final SupabaseClient _client = Supabase.instance.client;
  late final StreamSubscription<AuthState> _authSubscription;
  Future<void> _userChangeQueue = Future<void>.value();
  String? _lastQueuedUserId;
  bool _hasQueuedUserChange = false;

  User? _user;
  Map<String, dynamic>? _profile;
  bool isLoading = false;
  bool isProfileLoading = false;
  bool deviceTransferRequired = false;
  DateTime? activeDeviceLastSyncAt;
  late final Future<void> initialDeviceCheck;
  String? errorMessage;

  User? get user => _user;
  Map<String, dynamic>? get profile => _profile;
  bool get isAuthenticated => _user != null;
  String get email => _user?.email ?? '';
  String get displayName =>
      (_profile?['display_name'] as String?)?.trim().isNotEmpty == true
          ? (_profile!['display_name'] as String).trim()
          : email;

  Future<void> _applyUserChanged(String? userId) {
    if (_hasQueuedUserChange && _lastQueuedUserId == userId) {
      return _userChangeQueue;
    }
    _hasQueuedUserChange = true;
    _lastQueuedUserId = userId;
    final next = _userChangeQueue
        .catchError((_) {})
        .then((_) async {
          try {
            await onUserChanged?.call(userId);
          } catch (_) {
            if (_lastQueuedUserId == userId) {
              _hasQueuedUserChange = false;
            }
            rethrow;
          }
        });
    _userChangeQueue = next;
    return next;
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    return _run(() async {
      final response = await _client.auth.signInWithPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      _user = response.user;
      await _claimInstallation(transfer: false);
      try {
        await _applyUserChanged(_user?.id);
      } catch (error) {
        debugPrint('[MITA_AUTH] post-login local migration failed: $error');
      }
      await _loadProfile();
    });
  }

  Future<bool> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    return _run(() async {
      final response = await _client.auth.signUp(
        email: email.trim().toLowerCase(),
        password: password,
        data: {
          if (displayName != null && displayName.trim().isNotEmpty)
            'display_name': displayName.trim(),
        },
      );

      if (response.session == null) {
        throw AuthException(
          'ثبت‌نام انجام شد؛ برای فعال‌سازی حساب ایمیل خود را تأیید کنید و سپس وارد شوید.',
        );
      }
      _user = response.user;
      await _claimInstallation(transfer: false);
      try {
        await _applyUserChanged(_user?.id);
      } catch (error) {
        debugPrint('[MITA_AUTH] post-registration local migration failed: $error');
      }
      await _loadProfile();
    });
  }

  Future<void> _claimInstallation({required bool transfer}) async {
    final result = await _client.rpc(
      'claim_account_installation',
      params: {'p_transfer': transfer},
    );
    final payload = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
    deviceTransferRequired = payload['status'] == 'transfer_required';
    activeDeviceLastSyncAt = DateTime.tryParse(payload['last_sync_at']?.toString() ?? '')?.toLocal();
    notifyListeners();
    if (payload['status'] != 'active' && !deviceTransferRequired) {
      throw StateError('دستگاه فعلی نتوانست برای حساب فعال شود.');
    }
  }

  Future<bool> transferAccountToThisDevice() async {
    return _run(() async {
      await _claimInstallation(transfer: true);
      if (deviceTransferRequired) throw StateError('انتقال حساب انجام نشد.');
      await _loadProfile();
    });
  }

  Future<bool> resetPassword(String email) async {
    return _run(() async {
      await _client.auth.resetPasswordForEmail(
        email.trim().toLowerCase(),
        redirectTo: 'mita://auth-callback',
      );
    });
  }

  Future<bool> updatePassword(String value) async {
    if (value.length < 8) {
      errorMessage = 'رمز عبور حداقل ۸ کاراکتر باشد.';
      notifyListeners();
      return false;
    }
    return _run(() async {
      await _client.auth.updateUser(UserAttributes(password: value));
    });
  }

  Future<bool> updateDisplayName(String value) async {
    final clean = value.trim();
    if (clean.isEmpty) {
      errorMessage = 'نام نمایشی نمی‌تواند خالی باشد.';
      notifyListeners();
      return false;
    }
    if (_user == null) return false;

    return _run(() async {
      await _client
          .from('profiles')
          .update({'display_name': clean})
          .eq('id', _user!.id);
      await _loadProfile();
    });
  }

  Future<bool> signOut() async {
    errorMessage = null;
    isLoading = true;
    notifyListeners();
    var success = false;
    try {
      try {
        await _client.rpc('release_account_installation');
      } catch (error) {
        debugPrint('[MITA_AUTH] device release failed; signing out locally: $error');
      }
      await _client.auth.signOut();
      _user = null;
      _profile = null;
      deviceTransferRequired = false;
      try {
        await _applyUserChanged(null);
      } catch (error) {
        // Supabase has already signed the user out; local scope recovery must
        // not turn a completed sign-out into a reported authentication failure.
        debugPrint('[MITA_AUTH] post-logout local scope switch failed: $error');
      }
      success = true;
    } on AuthException catch (error) {
      errorMessage = _friendlyMessage(error.message);
    } catch (error, stackTrace) {
      MitaErrorReporter.report('sign_out', stackTrace);
      errorMessage = 'خروج از حساب انجام نشد. اتصال اینترنت را بررسی کنید.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
    return success;
  }

  Future<void> _loadProfile() async {
    final currentUser = _user;
    if (currentUser == null) {
      _profile = null;
      notifyListeners();
      return;
    }

    isProfileLoading = true;
    notifyListeners();
    try {
      final profile = await _client
          .from('profiles')
          .select('id, display_name, created_at')
          .eq('id', currentUser.id)
          .maybeSingle();
      // Ignore a late response from a previous session after account switching.
      if (_user?.id == currentUser.id) {
        _profile = profile;
      }
    } catch (error, stackTrace) {
      // Auth remains usable if profile loading is temporarily unavailable.
      MitaErrorReporter.report('profile_load', stackTrace);
      _profile = null;
    } finally {
      isProfileLoading = false;
      notifyListeners();
    }
  }

  Future<bool> _run(Future<void> Function() action) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      await action();
      return true;
    } on AuthException catch (error) {
      errorMessage = _friendlyMessage(error.message);
    } on PostgrestException catch (error) {
      errorMessage = _friendlyMessage(error.message);
    } catch (error, stackTrace) {
      MitaErrorReporter.report('authentication_request', stackTrace);
      errorMessage = 'ارتباط با سرور برقرار نشد. اتصال اینترنت را بررسی کنید.';
    } finally {
      isLoading = false;
      notifyListeners();
    }
    return false;
  }

  String _friendlyMessage(String message) {
    final value = message.toLowerCase();
    if (message.startsWith('ثبت‌نام انجام شد؛ برای فعال‌سازی حساب')) return message;
    if (value.contains('invalid login credentials')) {
      return 'ایمیل یا رمز عبور اشتباه است.';
    }
    if (value.contains('user already registered')) {
      return 'این ایمیل قبلاً ثبت‌نام کرده است.';
    }
    if (value.contains('password should be at least')) {
      return 'رمز عبور کوتاه است.';
    }
    if (value.contains('email not confirmed')) {
      return 'تأیید ایمیل این حساب هنوز انجام نشده است.';
    }
    if (value.contains('rate limit')) {
      return 'تعداد درخواست‌ها زیاد است. کمی بعد دوباره تلاش کنید.';
    }
    return 'درخواست انجام نشد. اطلاعات واردشده و اتصال اینترنت را بررسی کنید.';
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }
}
