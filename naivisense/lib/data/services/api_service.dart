import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import 'error_handler_service.dart';
import 'storage_service.dart';
import 'socket_service.dart';
import 'cloud_demo_service.dart';

class RevokedSession {
  final String? userId;
  const RevokedSession(this.userId);
}

final revokedSessionProvider = StateProvider<RevokedSession?>((ref) => null);
final apiServiceProvider = Provider<ApiService>(
  (ref) => ApiService(
    onSessionRevoked: (userId) =>
        ref.read(revokedSessionProvider.notifier).state = RevokedSession(
          userId,
        ),
  ),
);

class ApiService {
  late final Dio _dio;
  final Map<String, Future<Response<dynamic>>> _pendingReads = {};
  int _readGeneration = 0;
  int _accountGeneration = 0;

  /// Separate reads on opposite sides of a mutation or account change.
  void invalidatePendingReads({bool accountChanged = false}) {
    _readGeneration++;
    if (accountChanged) _accountGeneration++;
    _pendingReads.clear();
  }

  Future<String?> _readAccount(String path) async {
    try {
      return await StorageService.instance.getUserId();
    } catch (_) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        error: const AppException(
          'Your saved session could not be accessed. Please restart the app and sign in again.',
          code: 'SESSION_STORAGE_ERROR',
        ),
      );
    }
  }

  ApiService({
    Dio? client,
    Dio? refreshClient,
    void Function(String?)? onSessionRevoked,
  }) {
    _dio =
        client ??
        Dio(
          BaseOptions(
            baseUrl: AppConstants.baseUrl,
            connectTimeout: AppConstants.connectTimeout,
            receiveTimeout: AppConstants.receiveTimeout,
            sendTimeout: AppConstants.receiveTimeout,
            headers: {'Content-Type': 'application/json'},
          ),
        );
    _dio.interceptors.add(
      _AuthInterceptor(
        _dio,
        refreshClient ??
            Dio(
              BaseOptions(
                baseUrl: AppConstants.baseUrl,
                connectTimeout: AppConstants.connectTimeout,
                receiveTimeout: AppConstants.receiveTimeout,
                sendTimeout: AppConstants.connectTimeout,
                headers: kIsWeb ? {'X-Naivisense-Client': 'web'} : {},
              ),
            ),
        onSessionRevoked,
      ),
    );
  }

  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async {
    final accountGeneration = _accountGeneration;
    final user = await _readAccount(path);
    final key = jsonEncode([
      user,
      _readGeneration,
      '$T',
      path,
      _canonical(params),
    ]);
    final pending = _pendingReads.putIfAbsent(
      key,
      () => _get<dynamic>(path, params: params),
    );
    try {
      final result = await pending;
      if (user != await _readAccount(path) ||
          accountGeneration != _accountGeneration) {
        throw const AppException(
          'The signed-in account changed. Open this screen again.',
          code: 'ACCOUNT_CHANGED',
        );
      }
      return Response<T>(
        data: result.data as T?,
        headers: result.headers,
        statusCode: result.statusCode,
        statusMessage: result.statusMessage,
        requestOptions: result.requestOptions,
        redirects: result.redirects,
        isRedirect: result.isRedirect,
        extra: result.extra,
      );
    } finally {
      if (identical(_pendingReads[key], pending)) _pendingReads.remove(key);
    }
  }

  Future<Response<T>> _get<T>(
    String path, {
    Map<String, dynamic>? params,
  }) async {
    final result = await _dio.get<T>(path, queryParameters: params);
    if (result.data is! List ||
        params?.containsKey('offset') == true ||
        params?.containsKey('limit') == true) {
      return result;
    }
    final items = List<dynamic>.from(result.data as List);
    var next = result.headers.value('x-next-offset');
    var previous = -1;
    while (next != null) {
      final offset = int.tryParse(next);
      if (offset == null || offset <= previous || items.length >= 10000) {
        throw const AppException(
          'This list is too large. Narrow your search or load a specific page.',
          code: 'PAGINATION_LIMIT',
        );
      }
      previous = offset;
      final page = await _dio.get<dynamic>(
        path,
        queryParameters: {...?params, 'offset': offset},
      );
      if (page.data is! List) {
        throw const AppException(
          'The server returned an invalid list.',
          code: 'INVALID_RESPONSE',
        );
      }
      items.addAll(page.data as List);
      next = page.headers.value('x-next-offset');
    }
    result.data = items as T;
    return result;
  }

  Future<Response<T>> _mutate<T>(Future<Response<T>> Function() send) async {
    invalidatePendingReads();
    try {
      return await send();
    } finally {
      invalidatePendingReads();
    }
  }

  Future<Response<T>> post<T>(String path, {dynamic data}) =>
      _mutate(() => _post<T>(path, data));
  Future<Response<T>> put<T>(String path, {dynamic data}) =>
      _mutate(() => _dio.put<T>(path, data: data));
  Future<Response<T>> patch<T>(String path, {dynamic data}) =>
      _mutate(() => _dio.patch<T>(path, data: data));
  Future<Response<T>> delete<T>(String path, {String? ifMatch}) => _mutate(
    () => _dio.delete<T>(
      path,
      options: ifMatch == null ? null : Options(headers: {'If-Match': ifMatch}),
    ),
  );
  Future<Response<T>> postForm<T>(String path, FormData data) =>
      _mutate(() => _post<T>(path, data));

  static bool _slowRequest(String path) =>
      path.startsWith('/ai/') ||
      RegExp(
        r'^/sessions/[a-f0-9]{24}/(feedback|change-requests)$',
      ).hasMatch(path) ||
      RegExp(r'^/chatbot/thread/[a-f0-9]{24}/messages$').hasMatch(path) ||
      path.endsWith('/ai-draft') ||
      path.startsWith('/chatbot/') ||
      path == '/rag';

  static Future<void> _keyTail = Future.value();
  static bool _repeatSafe(String path) =>
      {
        '/children',
        '/payments',
        '/videos',
        '/sessions',
        '/alerts',
        '/concerns',
        '/goals',
        '/reviews',
        '/diet-requests',
        '/notifications',
        '/home-plans',
        '/diet-plans',
        '/assessments',
        '/users/center-heads',
        '/users/parents',
        '/users/therapists',
        '/users/staff',
        '/users/me/photo',
      }.contains(path) ||
      RegExp(
        r'^/sessions/[a-f0-9]{24}/(feedback|change-requests)$',
      ).hasMatch(path) ||
      RegExp(r'^/chatbot/thread/[a-f0-9]{24}/messages$').hasMatch(path) ||
      path.endsWith('/ai-draft') ||
      {
        '/ai/plan',
        '/ai/therapy-plan',
        '/ai/home-plan',
        '/ai/diet-summary',
        '/ai/reinforcement-activities',
        '/ai/insights-v2',
      }.contains(path) ||
      RegExp(
        r'^/users/therapists/[a-f0-9]{24}/(photo|degree|identity)$',
      ).hasMatch(path);

  static dynamic _canonical(dynamic value) {
    if (value is Map) {
      final keys = value.keys.map((e) => e.toString()).toList()..sort();
      return {for (final key in keys) key: _canonical(value[key])};
    }
    if (value is List) return value.map(_canonical).toList();
    return value;
  }

  Future<Response<T>> _post<T>(String path, dynamic data) async {
    if (!_repeatSafe(path))
      return _dio.post<T>(
        path,
        data: data,
        options: _slowRequest(path)
            ? Options(receiveTimeout: const Duration(seconds: 120))
            : null,
      );
    final user = await StorageService.instance.getUserId();
    dynamic fingerprint = data;
    if (data is FormData) {
      fingerprint = {
        'fields': data.fields.map((e) => [e.key, e.value]).toList(),
        'files': [
          for (final entry in data.files)
            [
              entry.key,
              entry.value.filename,
              (await sha256.bind(entry.value.clone().finalize()).first)
                  .toString(),
            ],
        ],
      };
    }
    // Persist only a hash and random identity, never credentials/clinical data.
    final storageKey =
        'ns_operation_${sha256.convert(utf8.encode(jsonEncode([user, path, _canonical(fingerprint)])))}';
    final previous = _keyTail;
    final done = Completer<void>();
    _keyTail = done.future;
    late String key;
    try {
      await previous;
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final old in prefs.getKeys().where(
        (k) => k.startsWith('ns_operation_'),
      )) {
        final time =
            int.tryParse((prefs.getString(old) ?? '').split(':').first) ?? 0;
        if (now - time > 23 * 60 * 60 * 1000) await prefs.remove(old);
      }
      final saved = prefs.getString(storageKey);
      key =
          saved?.split(':').last ??
          List.generate(
            24,
            (_) =>
                Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
          ).join();
      if (saved == null && !await prefs.setString(storageKey, '$now:$key')) {
        throw const AppException(
          'Your submission could not be saved for safe retry. Please restart the app.',
          code: 'OPERATION_STORAGE_ERROR',
        );
      }
    } finally {
      done.complete();
    }
    try {
      final response = await _dio.post<T>(
        path,
        data: data,
        options: Options(
          headers: {'Idempotency-Key': key},
          sendTimeout: path == '/videos' ? const Duration(minutes: 10) : null,
          receiveTimeout: path == '/videos'
              ? const Duration(minutes: 10)
              : _slowRequest(path)
              ? const Duration(seconds: 120)
              : null,
        ),
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
      return response;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final body = error.response?.data;
      final code = body is Map && body['error'] is Map
          ? body['error']['code']
          : null;
      if (status != null &&
          status >= 400 &&
          status < 500 &&
          code != 'OPERATION_IN_PROGRESS') {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(storageKey);
      }
      rethrow;
    }
  }
}

const _noAuthPaths = [
  '/auth/join-requests',
  '/auth/join-status',
  '/auth/accept-invite',
  '/auth/login',
  '/auth/refresh',
  '/auth/forgot-password',
  '/auth/reset-password',
  '/auth/verify-email',
  '/auth/resend-verification',
];

class _RefreshResult {
  final bool refreshed;
  final Object? error;
  const _RefreshResult(this.refreshed, [this.error]);
}

class _AuthInterceptor extends Interceptor {
  final Dio _client;
  final Dio _refreshClient;
  final void Function(String?)? _onSessionRevoked;
  _AuthInterceptor(this._client, this._refreshClient, this._onSessionRevoked);

  // Rotating tokens are single-use: concurrent failures share one result,
  // including its error. A later refresh cannot overwrite another's failure.
  static Future<_RefreshResult>? _refreshFuture;
  static int _generation = 0;
  static const _retried = 'nsAuthRetried';
  static const _body = 'nsReplayBody';
  static const _user = 'nsSessionUser';
  static const _version = 'nsSessionGeneration';

  bool _public(RequestOptions options) =>
      _noAuthPaths.any(options.path.endsWith);

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      await CloudDemoService.instance.ensureReady();
      if (options.path.endsWith('/auth/login') ||
          options.path.endsWith('/auth/logout') ||
          options.path.endsWith('/auth/logout-all')) {
        await _refreshFuture;
      }
      if (kIsWeb) options.headers['X-Naivisense-Client'] = 'web';
      if (await StorageService.instance.isLogoutPending() &&
          !options.path.endsWith('/auth/logout') &&
          !options.path.endsWith('/auth/logout-all')) {
        throw const AppException(
          'Account screens are locked. Retry sign-out to continue.',
          code: 'SIGN_OUT_PENDING',
        );
      }
      if (!_public(options)) {
        if (options.extra[_retried] != true) {
          options.extra[_user] = await StorageService.instance.getUserId();
          options.extra[_version] = _generation;
          // FormData is finalized on send. Retain a fresh clone for one
          // replay after an explicit 401, never after an uncertain timeout.
          if (options.data is FormData) {
            options.extra[_body] = (options.data as FormData).clone();
          }
        }
        if (!kIsWeb) {
          final token = await StorageService.instance.getAccessToken();
          if (token != null) options.headers['Authorization'] = 'Bearer $token';
        }
      }
      if (!_public(options)) {
        final expected = options.extra[_user];
        if (await StorageService.instance.getUserId() != expected)
          throw const AppException(
            'The signed-in account changed. Open this screen again.',
            code: 'ACCOUNT_CHANGED',
          );
        final header = options.headers['Authorization']?.toString();
        if (expected != null && header != null) {
          String? subject;
          try {
            final parts = header.substring(7).split('.');
            if (parts.length == 3)
              subject =
                  (jsonDecode(
                            utf8.decode(
                              base64Url.decode(base64Url.normalize(parts[1])),
                            ),
                          )
                          as Map)['sub']
                      as String?;
          } catch (_) {}
          if (subject != null && subject != expected)
            throw const AppException(
              'The signed-in account changed. Open this screen again.',
              code: 'ACCOUNT_CHANGED',
            );
        }
      }
      handler.next(options);
    } catch (error) {
      handler.reject(
        DioException(
          requestOptions: options,
          error: error is AppException
              ? error
              : const AppException(
                  'Your saved session could not be accessed. Please restart the app and sign in again.',
                  code: 'SESSION_STORAGE_ERROR',
                ),
        ),
      );
    }
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    if (err.response?.statusCode != 401 ||
        _public(options) ||
        options.extra[_retried] == true ||
        (!kIsWeb && !options.headers.containsKey('Authorization'))) {
      handler.next(err);
      return;
    }
    try {
      if (await StorageService.instance.isLogoutPending() &&
          !options.path.endsWith('/auth/logout') &&
          !options.path.endsWith('/auth/logout-all')) {
        handler.next(err);
        return;
      }
      final sessionUserId = options.extra[_user];
      if (await StorageService.instance.getUserId() != sessionUserId) {
        handler.next(err);
        return;
      }
      final result = options.extra[_version] != _generation
          ? const _RefreshResult(true)
          : await _refreshOnce();
      if (result.error != null) {
        final failure = result.error;
        // Keep the failed operation's identity, not /auth/refresh, while
        // preserving the refresh status/network reason for the UI.
        handler.reject(
          DioException(
            requestOptions: options,
            response: failure is DioException ? failure.response : null,
            type: failure is DioException
                ? failure.type
                : DioExceptionType.unknown,
            error: ErrorHandlerService.handle(failure!),
          ),
        );
        return;
      }
      if (!result.refreshed ||
          await StorageService.instance.getUserId() != sessionUserId ||
          (sessionUserId == null && !options.path.endsWith('/auth/me'))) {
        handler.next(err);
        return;
      }
      if (options.data is Stream) {
        handler.reject(
          DioException(
            requestOptions: options,
            error: const AppException(
              'Your session was renewed. Please submit this upload again.',
              code: 'REQUEST_NOT_REPLAYABLE',
            ),
          ),
        );
        return;
      }
      options.extra[_retried] = true;
      if (options.extra[_body] is FormData)
        options.data = options.extra.remove(_body);
      final retry = await _client.fetch<dynamic>(options);
      handler.resolve(retry);
    } on DioException catch (failure) {
      handler.reject(failure);
    } catch (failure) {
      handler.reject(
        DioException(
          requestOptions: options,
          error: ErrorHandlerService.handle(failure),
        ),
      );
    }
  }

  Future<_RefreshResult> _refreshOnce() =>
      _refreshFuture ??= _tryRefresh().whenComplete(() {
        _refreshFuture = null;
      });

  Future<_RefreshResult> _tryRefresh() async {
    try {
      final sessionUserId = await StorageService.instance.getUserId();
      final refresh = await StorageService.instance.getRefreshToken();
      if (!kIsWeb && refresh == null) return const _RefreshResult(false);
      Response<dynamic> res;
      try {
        res = await _refreshClient.post(
          '/auth/refresh',
          data: kIsWeb ? {} : {'refresh_token': refresh},
        );
      } on DioException catch (error) {
        if (error.response?.statusCode != 401) rethrow;
        // Only definitive revocation clears the matching session. Offline,
        // malformed responses and server failures keep stored credentials.
        if (await StorageService.instance.getRefreshToken() == refresh &&
            await StorageService.instance.getUserId() == sessionUserId) {
          await StorageService.instance.clearAll();
          _onSessionRevoked?.call(sessionUserId);
        }
        return const _RefreshResult(false);
      }
      final data = res.data;
      final access = data is Map
          ? data['access_token'] ?? data['accessToken']
          : null;
      final nextRefresh = data is Map
          ? data['refresh_token'] ?? data['refreshToken']
          : null;
      if (data is! Map ||
          (kIsWeb
              ? data['cookieSession'] != true
              : access is! String ||
                    access.isEmpty ||
                    nextRefresh is! String ||
                    nextRefresh.isEmpty)) {
        throw const AppException(
          'The server returned an invalid session response. Please try again.',
          code: 'INVALID_RESPONSE',
        );
      }
      if (await StorageService.instance.getRefreshToken() != refresh ||
          await StorageService.instance.getUserId() != sessionUserId) {
        return const _RefreshResult(false);
      }
      await StorageService.instance.saveTokens(
        access: kIsWeb ? 'cookie-session' : access as String,
        refresh: kIsWeb ? 'cookie-session' : nextRefresh as String,
        forRevocation: true,
      );
      _generation++;
      final token = await StorageService.instance.getAccessToken();
      if (token != null && !await StorageService.instance.isLogoutPending()) {
        SocketService.instance.refreshCredentials(token);
      }
      return const _RefreshResult(true);
    } catch (error) {
      return _RefreshResult(false, error);
    }
  }
}
