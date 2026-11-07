import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';

class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();
  String? _webSession;
  bool _locked = false;
  static const _logoutPendingKey = 'ns_logout_pending';
  static const _logoutEverywhereKey = 'ns_logout_everywhere';
  void lockForSignOut() => _locked = true;

  /// Keep account screens locked across a restart until remote revocation is
  /// confirmed. This marker contains no identity or credential.
  Future<bool> isLogoutPending() async =>
      _locked ||
      (await SharedPreferences.getInstance()).getBool(_logoutPendingKey) ==
          true;

  Future<bool> isLogoutEverywherePending() async =>
      (await SharedPreferences.getInstance()).getBool(_logoutEverywhereKey) ==
      true;

  Future<void> setLogoutPending(bool value, {bool everywhere = false}) async {
    if (value) _locked = true;
    final prefs = await SharedPreferences.getInstance();
    if (!value && !await prefs.remove(_logoutEverywhereKey)) {
      throw StateError('Sign-out scope could not be cleared');
    }
    final saved = value
        ? await prefs.setBool(_logoutPendingKey, true)
        : await prefs.remove(_logoutPendingKey);
    if (!saved) throw StateError('Session lock could not be persisted');
    if (value &&
        everywhere &&
        !await prefs.setBool(_logoutEverywhereKey, true)) {
      throw StateError('Sign-out scope could not be persisted');
    }
    _locked = value;
  }

  static const _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  Future<void> _write(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  Future<String?> _read(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  Future<void> _deleteAll() async {
    final prefs = await SharedPreferences.getInstance();

    _webSession = null;
    for (final key in [
      AppConstants.keyAccessToken,
      AppConstants.keyRefreshToken,
      AppConstants.keyUserRole,
      AppConstants.keyUserId,
    ]) {
      await prefs.remove(key);
    }

    if (!kIsWeb) {
      await _secure.deleteAll();
    }
  }

  Future<void> saveTokens({
    required String access,
    required String refresh,
    bool forRevocation = false,
  }) async {
    if (await isLogoutPending() && !forRevocation) {
      throw StateError('Session is locked for sign out');
    }
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();

      // Credentials are HttpOnly cookies. Remove tokens from older releases.
      await prefs.remove(AppConstants.keyAccessToken);
      await prefs.remove(AppConstants.keyRefreshToken);
      _webSession = 'cookie-session';
    } else {
      await _secure.write(key: AppConstants.keyAccessToken, value: access);

      await _secure.write(key: AppConstants.keyRefreshToken, value: refresh);
    }
  }

  Future<String?> getAccessToken() async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();

      await prefs.remove(AppConstants.keyAccessToken);
      await prefs.remove(AppConstants.keyRefreshToken);
      return _webSession;
    }

    return _secure.read(key: AppConstants.keyAccessToken);
  }

  Future<String?> getRefreshToken() async {
    if (kIsWeb) {
      return _webSession;
    }

    return _secure.read(key: AppConstants.keyRefreshToken);
  }

  Future<void> saveUserId(String id) => _write(AppConstants.keyUserId, id);
  Future<String?> getUserId() => _read(AppConstants.keyUserId);

  Future<void> saveDraft(String key, String jsonStr) =>
      _write('draft_$key', jsonStr);

  Future<String?> getDraft(String key) => _read('draft_$key');

  Future<void> clearDraft(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('draft_$key');
  }

  Future<void> clearAll() => _deleteAll();
}
