import 'package:flutter/foundation.dart';

void validateReleaseEndpoints({
  required bool release,
  required bool web,
  required String api,
  required String socket,
  String localTestHost = '',
}) {
  if (!release || web) return;
  if (localTestHost.isNotEmpty) {
    final parts = localTestHost.split('.').map(int.tryParse).toList();
    final privateHost =
        parts.length == 4 &&
        parts.every((p) => p != null && p >= 0 && p <= 255) &&
        (parts[0] == 10 ||
            (parts[0] == 172 && parts[1]! >= 16 && parts[1]! <= 31) ||
            (parts[0] == 192 && parts[1] == 168));
    if (!privateHost)
      throw StateError('LAN testing requires a private IPv4 address.');
    for (final value in [api, socket]) {
      final uri = Uri.tryParse(value);
      if (uri == null ||
          uri.scheme != 'http' ||
          uri.host != localTestHost ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment) {
        throw StateError(
          'LAN test endpoints must use the configured private host.',
        );
      }
    }
    return;
  }
  for (final value in [api, socket]) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.host == 'localhost' ||
        uri.host == '127.0.0.1' ||
        uri.host == '::1' ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw StateError(
        'A mobile release requires explicit HTTPS API and socket URLs.',
      );
    }
  }
}

class AppConstants {
  AppConstants._();

  // The app can be pointed at any backend without editing source:
  // flutter run --dart-define=NAIVISENSE_API_BASE_URL=http://10.0.2.2:8000/api/v1 \
  //             --dart-define=NAIVISENSE_SOCKET_URL=http://10.0.2.2:8000
  //
  // For Flutter web, leaving both values empty intentionally uses the same
  // origin that served the app. This is what makes the one-port local/tunnel
  // launcher work: the FastAPI server serves both the web build and /api/v1.
  static const String _configuredApiBaseUrl = String.fromEnvironment(
    'NAIVISENSE_API_BASE_URL',
    defaultValue: '',
  );
  static const String _configuredSocketUrl = String.fromEnvironment(
    'NAIVISENSE_SOCKET_URL',
    defaultValue: '',
  );

  static String get baseUrl {
    validateConfiguration();
    if (_configuredApiBaseUrl.trim().isNotEmpty) {
      return _configuredApiBaseUrl.replaceFirst(RegExp(r'/$'), '');
    }
    final uri = Uri.base;
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      return '${uri.origin}/api/v1';
    }
    return 'http://localhost:8000/api/v1';
  }

  static String get socketUrl {
    validateConfiguration();
    if (_configuredSocketUrl.trim().isNotEmpty) {
      return _configuredSocketUrl.replaceFirst(RegExp(r'/$'), '');
    }
    final uri = Uri.base;
    if (uri.scheme == 'http' || uri.scheme == 'https') return uri.origin;
    return 'http://localhost:8000';
  }

  static const Duration connectTimeout = Duration(seconds: 15);
  static void validateConfiguration() => validateReleaseEndpoints(
    release: kReleaseMode,
    web: kIsWeb,
    api: _configuredApiBaseUrl,
    socket: _configuredSocketUrl,
    localTestHost: const String.fromEnvironment('NAIVISENSE_TEST_HTTP_HOST'),
  );
  static const Duration receiveTimeout = Duration(seconds: 30);

  static const String keyAccessToken = 'ns_access_token';
  static const String keyRefreshToken = 'ns_refresh_token';
  static const String keyUserRole = 'ns_user_role';
  static const String keyUserId = 'ns_user_id';

  static const int ratingMin = 1;
  static const int ratingMax = 10;
  static const int pageSize = 20;
}
