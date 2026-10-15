import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/providers/socket_event_provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../data/models/api/auth_requests.dart';
import '../../../data/models/user.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/services/account_cache.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../data/services/storage_service.dart';
import '../../../providers/socket_provider.dart';
import '../../center_head/providers/enrollment_provider.dart';
import '../../center_head/providers/notification_provider.dart';
import '../../center_head/providers/payment_provider.dart';
import '../../center_head/providers/verification_provider.dart';
import '../../dietician/providers/dietician_provider.dart';
import '../../clinical_psychologist/providers/clinical_psychologist_provider.dart';
import '../../lead_therapist/providers/lead_therapist_provider.dart';
import '../../parent/providers/parent_provider.dart';
import '../../therapist/providers/therapist_provider.dart';
import '../../assessments/providers/assessment_provider.dart';
import '../../center_head/providers/parent_enrollment_provider.dart';
import '../../center_head/providers/therapist_enrollment_provider.dart';
import '../../parent/providers/attendance_provider.dart';

/// Providers whose result depends on the currently authenticated account.
/// Riverpod keeps successful FutureProvider results cached, so they must be
/// invalidated whenever the user changes or logs out.
void _invalidateAccountScopedData(Ref ref) {
  invalidateAccountReads(ref);
  ref.invalidate(assessmentSubmitProvider);
  ref.invalidate(parentEnrollmentProvider);
  ref.invalidate(therapistEnrollmentProvider);
  ref.invalidate(attendanceProvider);
  ref.invalidate(enrollmentProvider);
  ref.invalidate(composeNotificationProvider);
  ref.invalidate(recordPaymentProvider);
  ref.invalidate(verificationResolveProvider);
  ref.invalidate(chatSendProvider);
  ref.invalidate(taskLogProvider);
  ref.invalidate(alertProvider);
  ref.invalidate(videoUploadProvider);
  ref.invalidate(aiGenerateProvider);
  ref.invalidate(dietPlanProvider);
  ref.invalidate(sessionNotesProvider);
  ref.invalidate(createSessionProvider);
  ref.invalidate(homePlanProvider);
  ref.invalidate(resolveConcernProvider);
  ref.invalidate(dietRequestProvider);
  ref.invalidate(updateDietRequestProvider);
  ref.invalidate(raiseConcernProvider);
}

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  final AuthStatus status;
  final UserModel? user;
  final String? error;
  final bool loading;
  final String? token;
  final bool verificationRequired;

  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.error,
    this.loading = false,
    this.token,
    this.verificationRequired = false,
  });

  AuthState copyWith({
    AuthStatus? status,
    UserModel? user,
    String? error,
    bool? loading,
    String? token,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      error: error,
      loading: loading ?? this.loading,
      token: token ?? this.token,
    );
  }
}

class AuthNotifier extends AsyncNotifier<AuthState> {
  @override
  Future<AuthState> build() async {
    try {
      final storedToken = await StorageService.instance.getAccessToken();
      if (!kIsWeb && (storedToken == null || storedToken.isEmpty)) {
        return const AuthState(status: AuthStatus.unauthenticated);
      }
      // getMe runs through the auth interceptor. If the stored access token
      // has expired, the interceptor performs one refresh and retries it.
      final user = await ref.read(authRepositoryProvider).getMe();
      if (kIsWeb) {
        await StorageService.instance.saveTokens(access: '', refresh: '');
        await StorageService.instance.saveRole(user.role);
        await StorageService.instance.saveUserId(user.id);
      }
      final currentToken = await StorageService.instance.getAccessToken();
      if (currentToken == null || currentToken.isEmpty) {
        return const AuthState(status: AuthStatus.unauthenticated);
      }

      // Realtime is secondary. Do not block session restoration on a socket
      // failure or make a valid HTTP session look logged out.
      unawaited(_connectRealtime(currentToken, user.id));
      return AuthState(
        status: AuthStatus.authenticated,
        user: user,
        token: currentToken,
      );
    } catch (e) {
      final error = ErrorHandlerService.handle(e);
      if (error.code == 'UNAUTHORIZED') {
        try {
          await StorageService.instance.clearAll();
        } catch (_) {
          return const AuthState(
            status: AuthStatus.unauthenticated,
            error:
                'Your saved session could not be cleared. Please restart the app.',
          );
        }
      }
      return AuthState(
        status: AuthStatus.unauthenticated,
        error: error.code == 'UNAUTHORIZED' ? null : error.message,
      );
    }
  }

  Future<void> _connectRealtime(String token, String userId) async {
    try {
      // A restore and a fresh login can overlap briefly. Check persisted
      // identity before and after the async socket handshake so an older
      // session can never reattach after logout/account switching.
      final storedToken = await StorageService.instance.getAccessToken();
      final storedUserId = await StorageService.instance.getUserId();
      if (storedToken != token || storedUserId != userId) return;

      final socketService = ref.read(socketServiceProvider);
      ref.read(socketEventHandlerProvider).initialize();
      await socketService.connect(
        baseUrl: AppConstants.socketUrl,
        token: token,
        userId: userId,
      );

      final currentToken = await StorageService.instance.getAccessToken();
      final currentUserId = await StorageService.instance.getUserId();
      if (currentToken != token || currentUserId != userId) {
        socketService.disconnectIfSession(token: token, userId: userId);
        return;
      }
    } catch (_) {
      // HTTP remains authoritative; the UI continues without realtime.
    }
  }

  Future<void> login(String phone, String password) async {
    state = const AsyncLoading();

    try {
      final auth = await ref
          .read(authRepositoryProvider)
          .login(LoginRequest(phone: phone, password: password));

      state = AsyncData(
        AuthState(
          status: AuthStatus.authenticated,
          user: auth.user,
          token: auth.accessToken,
        ),
      );

      _invalidateAccountScopedData(ref);
      unawaited(_connectRealtime(auth.accessToken, auth.user.id));
    } catch (e) {
      state = AsyncData(
        AuthState(
          status: AuthStatus.unauthenticated,
          error: ErrorHandlerService.handle(e).message,
        ),
      );
    }
  }

  Future<void> register({
    required String name,
    required String centerName,
    required String phone,
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();

    try {
      final auth = await ref
          .read(authRepositoryProvider)
          .register(
            RegisterRequest(
              name: name,
              centerName: centerName,
              phone: phone,
              email: email,
              password: password,
            ),
          );
      if (auth.verificationRequired) {
        state = const AsyncData(
          AuthState(
            status: AuthStatus.unauthenticated,
            verificationRequired: true,
          ),
        );
        return;
      }
      state = AsyncData(
        AuthState(
          status: AuthStatus.authenticated,
          user: auth.user,
          token: auth.accessToken,
        ),
      );
      _invalidateAccountScopedData(ref);
      unawaited(_connectRealtime(auth.accessToken, auth.user.id));
    } catch (e) {
      state = AsyncData(
        AuthState(
          status: AuthStatus.unauthenticated,
          error: ErrorHandlerService.handle(e).message,
        ),
      );
    }
  }

  void updateUser(UserModel user) {
    final current = state.valueOrNull;
    if (current == null || current.status != AuthStatus.authenticated) return;
    state = AsyncData(current.copyWith(user: user));
  }

  Future<void> clearRevokedSession() async {
    ref.read(socketEventHandlerProvider).dispose();
    ref.read(socketServiceProvider).disconnect();
    await StorageService.instance.clearAll();
    state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
    _invalidateAccountScopedData(ref);
  }

  Future<void> acceptInvitation(String token, String password) async {
    final auth = await ref
        .read(authRepositoryProvider)
        .acceptInvitation(token, password);
    ref.read(socketEventHandlerProvider).dispose();
    ref.read(socketServiceProvider).disconnect();
    state = AsyncData(
      AuthState(
        status: AuthStatus.authenticated,
        user: auth.user,
        token: auth.accessToken,
      ),
    );
    _invalidateAccountScopedData(ref);
    unawaited(_connectRealtime(auth.accessToken, auth.user.id));
  }

  Future<void> changePassword(String current, String next) async {
    final auth = await ref
        .read(authRepositoryProvider)
        .changePassword(current, next);
    ref.read(socketEventHandlerProvider).dispose();
    ref.read(socketServiceProvider).disconnect();
    state = AsyncData(
      AuthState(
        status: AuthStatus.authenticated,
        user: auth.user,
        token: auth.accessToken,
      ),
    );
    _invalidateAccountScopedData(ref);
    unawaited(_connectRealtime(auth.accessToken, auth.user.id));
  }

  Future<void> refreshUser() async =>
      updateUser(await ref.read(authRepositoryProvider).getMe());

  Future<void> logoutEverywhere() async {
    await ref.read(authRepositoryProvider).logoutEverywhere();
    ref.read(socketEventHandlerProvider).dispose();
    ref.read(socketServiceProvider).disconnect();
    state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
    _invalidateAccountScopedData(ref);
  }

  Future<void> logout() async {
    final current = state.valueOrNull;
    ref.read(socketEventHandlerProvider).dispose();
    ref.read(socketServiceProvider).disconnect();

    try {
      await ref.read(authRepositoryProvider).logout();
    } catch (e) {
      if (current != null) {
        state = AsyncData(
          current.copyWith(
            error: 'Sign out failed. Check your connection and try again.',
          ),
        );
        final token = current.token;
        if (token != null && current.user != null)
          unawaited(_connectRealtime(token, current.user!.id));
      }
      return;
    }
    state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
    _invalidateAccountScopedData(ref);
  }
}

final authProvider = AsyncNotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
