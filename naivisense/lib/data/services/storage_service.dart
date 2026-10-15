import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_constants.dart';

class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();
  String? _webSession;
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
  }) async {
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

  Future<void> saveRole(String role) => _write(AppConstants.keyUserRole, role);
  Future<String?> getRole() => _read(AppConstants.keyUserRole);

  Future<void> saveUserId(String id) => _write(AppConstants.keyUserId, id);
  Future<String?> getUserId() => _read(AppConstants.keyUserId);

  Future<void> clearAll() => _deleteAll();
}
