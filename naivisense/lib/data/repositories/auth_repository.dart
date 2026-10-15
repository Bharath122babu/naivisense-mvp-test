import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../services/error_handler_service.dart';
import '../models/api/auth_requests.dart';
import '../models/api/auth_responses.dart';
import '../models/user.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.read(apiServiceProvider)),
);

class AuthRepository {
  final ApiService _api;
  AuthRepository(this._api);

  Future<AuthResponse> login(LoginRequest req) async {
    try {
      final res = await _api.post('/auth/login', data: req.toJson());
      final auth = AuthResponse.fromJson(res.data as Map<String, dynamic>);
      final access = auth.accessToken;
      final refresh = auth.refreshToken;
      await StorageService.instance.saveTokens(
        access: access,
        refresh: refresh,
      );
      await StorageService.instance.saveRole(auth.user.role);
      await StorageService.instance.saveUserId(auth.user.id);
      return auth;
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<AuthResponse> register(RegisterRequest req) async {
    try {
      final res = await _api.post('/auth/register', data: req.toJson());
      final auth = AuthResponse.fromJson(res.data as Map<String, dynamic>);
      if (auth.verificationRequired) return auth;
      await StorageService.instance.saveTokens(
        access: auth.accessToken,
        refresh: auth.refreshToken,
      );
      await StorageService.instance.saveRole(auth.user.role);
      await StorageService.instance.saveUserId(auth.user.id);
      return auth;
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<void> requestPasswordReset(String email) async {
    try {
      await _api.post('/auth/forgot-password', data: {'email': email.trim()});
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<void> verifyEmail(String token) async {
    try {
      await _api.post('/auth/verify-email', data: {'token': token});
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<void> resendVerification(String email) async {
    try {
      await _api.post(
        '/auth/resend-verification',
        data: {'email': email.trim()},
      );
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<void> resetPassword(String token, String password) async {
    try {
      await _api.post(
        '/auth/reset-password',
        data: {'token': token, 'password': password},
      );
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<UserModel> getMe() async {
    try {
      final res = await _api.get('/auth/me');
      return UserModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  /// Matches the backend's real, minimal contract exactly — `PATCH
  /// /users/me` only accepts `name` today (schema-enforced server-side).
  Future<UserModel> updateMe({required String name}) async {
    try {
      final res = await _api.patch('/users/me', data: {'name': name});
      return UserModel.fromJson(res.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<AuthResponse> acceptInvitation(String token, String password) async {
    try {
      final response = await _api.post(
        '/auth/accept-invite',
        data: {'token': token, 'password': password},
      );
      return await _saveSession(response.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<AuthResponse> changePassword(String current, String next) async {
    try {
      final response = await _api.post(
        '/auth/change-password',
        data: {'current_password': current, 'new_password': next},
      );
      return await _saveSession(response.data as Map<String, dynamic>);
    } catch (e) {
      throw ErrorHandlerService.handle(e);
    }
  }

  Future<AuthResponse> _saveSession(Map<String, dynamic> data) async {
    final auth = AuthResponse.fromJson(data);
    await StorageService.instance.saveTokens(
      access: auth.accessToken,
      refresh: auth.refreshToken,
    );
    await StorageService.instance.saveRole(auth.user.role);
    await StorageService.instance.saveUserId(auth.user.id);
    return auth;
  }

  Future<void> logoutEverywhere() async {
    await _api.post('/auth/logout-all');
    await StorageService.instance.clearAll();
  }

  Future<void> logout() async {
    try {
      await _api.post('/auth/logout');
    } catch (e) {
      final error = ErrorHandlerService.handle(e);
      if (error.code != 'UNAUTHORIZED') throw error;
    }
    await StorageService.instance.clearAll();
  }
}
