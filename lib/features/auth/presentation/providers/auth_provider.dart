import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:mita_motivate/core/auth/account_local_data_cleanup_service.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/sync/central_sync_service.dart';
import 'package:mita_motivate/core/monitoring/mita_error_reporter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthProvider extends ChangeNotifier with WidgetsBindingObserver {
  AuthProvider({
    required this.onPasswordRecovery,
    this.onUserChanged,
  }) {
    _user = _client.auth.currentUser;
    WidgetsBinding.instance.addObserver(this);
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
      _handleConnectivityChanged,
      onError: (Object error) {
        debugPrint('[MITA_AUTH] connectivity stream failed: $error');
      },
    );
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
    initialDeviceCheck = _user != null ? _initializeDevice() : Future<void>.value();
  }

  final VoidCallback onPasswordRecovery;
  final Future<void> Function(String? userId)? onUserChanged;
  final SupabaseClient _client = Supabase.instance.client;
  late final StreamSubscription<AuthState> _authSubscription;
  late final StreamSubscription<List<ConnectivityResult>> _connectivitySubscription;
  bool _backendUnavailable = false;
  bool _connectivityRecoveryCheckInFlight = false;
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
  DateTime? _lastInstallationAttemptAt;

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
      await _handleRevokedPreviousInstallation();
      try {
        await _applyUserChanged(_user?.id);
      } catch (error) {
        debugPrint('[MITA_AUTH] post-login local migration failed: $error');
      }
      await _loadProfile();
      final userId = _user?.id;
      if (userId != null && !deviceTransferRequired) {
        unawaited(locator<CentralSyncService>().restoreAfterLogin(userId));
      }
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
      final userId = _user?.id;
      if (userId != null && !deviceTransferRequired) {
        unawaited(locator<CentralSyncService>().restoreAfterLogin(userId));
      }
    });
  }

  static const _activeAccountMarker = 'mita_active_account_installation_v1';

  Future<void> _initializeDevice() async {
    await _claimInstallation(transfer: false);
    await _handleRevokedPreviousInstallation();
  }

  Future<void> _handleRevokedPreviousInstallation() async {
    final userId = _user?.id;
    if (userId == null || !deviceTransferRequired) return;
    final marker = locator<AppStorage>().getString(_activeAccountMarker);
    if (marker != userId) return;
    try {
      await locator<AccountLocalDataCleanupService>().clearUserData(userId, force: true);
    } catch (error) {
      // Keep the local session marker so cleanup is retried on the next resume.
      // Cloud access is already denied by the server-side installation guard.
      debugPrint('[MITA_AUTH] revoked installation cleanup failed: $error');
      return;
    }
    try {
      await _client.auth.signOut();
    } catch (error) {
      debugPrint('[MITA_AUTH] revoked installation sign-out failed: $error');
    }
    _user = null;
    _profile = null;
    deviceTransferRequired = false;
    await locator<AppStorage>().remove(_activeAccountMarker);
    await _applyUserChanged(null);
    notifyListeners();
  }

  void _handleConnectivityChanged(List<ConnectivityResult> results) {
    final hasNetwork = results.any((result) => result != ConnectivityResult.none);
    if (!hasNetwork || !_backendUnavailable || _user == null ||
        _connectivityRecoveryCheckInFlight) {
      return;
    }
    debugPrint('[MITA_AUTH] network restored; validating installation and pending sync');
    _connectivityRecoveryCheckInFlight = true;
    unawaited(_verifyInstallationOnResume(force: true).whenComplete(() {
      _connectivityRecoveryCheckInFlight = false;
    }));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _user != null) {
      unawaited(_verifyInstallationOnResume());
    }
  }

  Future<void> _verifyInstallationOnResume({bool force = false}) async {
    // Startup already validates the installation. Android may emit a resumed
    // lifecycle event immediately after the first frame; avoid duplicating
    // the same RPC during that short window. A later resume retries normally,
    // including when the previous attempt failed because the device was offline.
    final lastAttempt = _lastInstallationAttemptAt;
    if (!force && lastAttempt != null &&
        DateTime.now().difference(lastAttempt) < const Duration(seconds: 30)) {
      debugPrint('[MITA_AUTH] installation resume check skipped: recent validation attempt');
      return;
    }
    try {
      await _claimInstallation(transfer: false);
      await _handleRevokedPreviousInstallation();
      if (_user != null && !deviceTransferRequired) {
        await locator<CentralSyncService>().syncPendingDomains();
      }
    } catch (error) {
      debugPrint('[MITA_AUTH] installation resume check failed: $error');
    }
  }

  Future<void> _claimInstallation({required bool transfer}) async {
    _lastInstallationAttemptAt = DateTime.now();
    final dynamic result;
    try {
      result = await _client.rpc(
        'claim_account_installation',
        params: {'p_transfer': transfer},
      );
    } catch (_) {
      _backendUnavailable = true;
      locator<CentralSyncService>().setBackendSyncAllowed(false);
      rethrow;
    }
    final payload = result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};
    _backendUnavailable = false;
    locator<CentralSyncService>().setBackendSyncAllowed(
      payload['status'] == 'active' && _user != null,
    );
    deviceTransferRequired = payload['status'] == 'transfer_required';
    activeDeviceLastSyncAt = DateTime.tryParse(payload['last_sync_at']?.toString() ?? '')?.toLocal();
    notifyListeners();
    if (payload['status'] == 'active' && _user != null) {
      await locator<AppStorage>().setString(_activeAccountMarker, _user!.id);
    }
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

  Future<bool> signOut({bool emergency = false}) async {
    errorMessage = null;
    isLoading = true;
    notifyListeners();
    var success = false;
    try {
      final userId = _user?.id;
      if (userId != null) {
        if (!emergency) {
          final sync = locator<CentralSyncService>();
          await sync.refreshStatus();
          // No pending changes: do not perform a redundant cloud sync.
          // Pending changes require successful Supabase requests before logout.
          if (sync.hasUnbackedUpData) {
            final synced = await sync.syncPendingDomains();
            if (!synced) {
              throw StateError(
                'برای خروج، اتصال اینترنت لازم است و ابتدا باید تغییرات معوق همگام شوند.',
              );
            }
          }
        }
        await _client.rpc('release_account_installation');
        await locator<AccountLocalDataCleanupService>().clearUserData(userId, force: emergency);
        await locator<AppStorage>().remove(_activeAccountMarker);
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
      final message = error.toString();
      errorMessage = message.contains('همگام‌سازی کامل')
          ? 'برای خروج عادی ابتدا همگام‌سازی را کامل کن.'
          : 'خروج از حساب انجام نشد. اتصال اینترنت را بررسی کنید.';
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
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription.cancel();
    _connectivitySubscription.cancel();
    super.dispose();
  }
}
