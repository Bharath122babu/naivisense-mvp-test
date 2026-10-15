import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:naivisense/core/constants/app_constants.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/data/services/storage_service.dart';

class Adapter implements HttpClientAdapter {
  final FutureOr<ResponseBody> Function(RequestOptions) respond;
  Adapter(this.respond);
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await requestStream?.drain<void>();
    return await respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(dynamic data, int status) => ResponseBody.fromString(
  jsonEncode(data),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);
Dio client(Adapter adapter) =>
    Dio(BaseOptions(baseUrl: 'http://localhost:8000/api/v1'))
      ..httpClientAdapter = adapter;
final unauthorized = {
  'error': {
    'code': 'UNAUTHORIZED',
    'message': 'Session expired',
    'retryable': false,
  },
};
final tokens = {'accessToken': 'new-access', 'refreshToken': 'new-refresh'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({AppConstants.keyUserId: 'user-a'});
    FlutterSecureStorage.setMockInitialValues({
      AppConstants.keyAccessToken: 'old-access',
      AppConstants.keyRefreshToken: 'old-refresh',
    });
  });

  test(
    'parallel 401 requests share refresh and each finish with renewed credentials',
    () async {
      var refreshes = 0;
      final refreshGate = Completer<void>();
      final started = Completer<void>();
      final api = ApiService(
        client: client(
          Adapter((options) {
            if (options.headers['Authorization'] == 'Bearer new-access')
              return jsonBody({'saved': true}, 200);
            return jsonBody(unauthorized, 401);
          }),
        ),
        refreshClient: client(
          Adapter((options) async {
            refreshes++;
            if (!started.isCompleted) started.complete();
            await refreshGate.future;
            return jsonBody(tokens, 200);
          }),
        ),
      );
      final pending = Future.wait([
        api.get('/children'),
        api.get('/sessions'),
        api.get('/notifications'),
      ]);
      await started.future;
      refreshGate.complete();
      final responses = await pending.timeout(const Duration(seconds: 3));
      expect(responses.every((r) => r.statusCode == 200), isTrue);
      expect(refreshes, 1);
      expect(await StorageService.instance.getRefreshToken(), 'new-refresh');
    },
  );

  for (final status in [503, 403, 401]) {
    test(
      'refresh $status completes and clears credentials only for revocation',
      () async {
        final api = ApiService(
          client: client(Adapter((_) => jsonBody(unauthorized, 401))),
          refreshClient: client(
            Adapter(
              (_) => jsonBody(
                status == 401
                    ? unauthorized
                    : {
                        'error': {
                          'code': status == 403
                              ? 'FORBIDDEN'
                              : 'DATABASE_UNAVAILABLE',
                          'message': 'Database unavailable',
                          'retryable': true,
                        },
                      },
                status,
              ),
            ),
          ),
        );
        try {
          await api.get('/children').timeout(const Duration(seconds: 3));
          fail('Expected an error');
        } on DioException catch (error) {
          expect(error.requestOptions.path, '/children');
          expect(
            ErrorHandlerService.handle(error).code,
            status == 401
                ? 'UNAUTHORIZED'
                : status == 403
                ? 'FORBIDDEN'
                : 'DATABASE_UNAVAILABLE',
          );
        }
        expect(
          await StorageService.instance.getRefreshToken(),
          status == 401 ? isNull : 'old-refresh',
        );
      },
    );
  }

  test(
    'malformed refresh preserves session and reports invalid response',
    () async {
      final api = ApiService(
        client: client(Adapter((_) => jsonBody(unauthorized, 401))),
        refreshClient: client(
          Adapter((_) => jsonBody({'accessToken': 7}, 200)),
        ),
      );
      await expectLater(
        api.get('/children').timeout(const Duration(seconds: 3)),
        throwsA(
          isA<DioException>().having(
            (e) => ErrorHandlerService.handle(e).code,
            'code',
            'INVALID_RESPONSE',
          ),
        ),
      );
      expect(await StorageService.instance.getRefreshToken(), 'old-refresh');
    },
  );

  test('a second 401 after refresh finishes without a retry loop', () async {
    var attempts = 0;
    final api = ApiService(
      client: client(
        Adapter((_) {
          attempts++;
          return jsonBody(unauthorized, 401);
        }),
      ),
      refreshClient: client(Adapter((_) => jsonBody(tokens, 200))),
    );
    await expectLater(
      api.get('/children').timeout(const Duration(seconds: 3)),
      throwsA(isA<DioException>()),
    );
    expect(attempts, 2);
  });

  test(
    'multipart is cloned for replay after explicit unauthorized response',
    () async {
      var attempts = 0;
      final api = ApiService(
        client: client(
          Adapter((options) {
            attempts++;
            expect((options.data as FormData).isFinalized, isTrue);
            return jsonBody(
              attempts == 1 ? unauthorized : {'uploaded': true},
              attempts == 1 ? 401 : 201,
            );
          }),
        ),
        refreshClient: client(Adapter((_) => jsonBody(tokens, 200))),
      );
      final data = FormData.fromMap({
        'file': MultipartFile.fromBytes([1, 2, 3], filename: 'test.mp4'),
      });
      final response = await api
          .postForm('/videos', data)
          .timeout(const Duration(seconds: 3));
      expect(response.statusCode, 201);
      expect(attempts, 2);
    },
  );

  test('POST transport failure is never replayed automatically', () async {
    var attempts = 0;
    var refreshes = 0;
    final api = ApiService(
      client: client(
        Adapter((options) {
          attempts++;
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.receiveTimeout,
          );
        }),
      ),
      refreshClient: client(
        Adapter((_) {
          refreshes++;
          return jsonBody(tokens, 200);
        }),
      ),
    );
    await expectLater(
      api
          .post('/payments', data: {'amount': 10})
          .timeout(const Duration(seconds: 3)),
      throwsA(isA<DioException>()),
    );
    expect(attempts, 1);
    expect(refreshes, 0);
  });

  test('login unauthorized never attempts refresh', () async {
    var refreshes = 0;
    final api = ApiService(
      client: client(
        Adapter((options) {
          expect(options.headers.containsKey('Authorization'), isFalse);
          return jsonBody(unauthorized, 401);
        }),
      ),
      refreshClient: client(
        Adapter((_) {
          refreshes++;
          return jsonBody(tokens, 200);
        }),
      ),
    );
    await expectLater(api.post('/auth/login'), throwsA(isA<DioException>()));
    expect(refreshes, 0);
  });

  test(
    'storage failure rejects request instead of leaving it pending',
    () async {
      SharedPreferences.setMockInitialValues({AppConstants.keyUserId: 42});
      final api = ApiService(client: client(Adapter((_) => jsonBody({}, 200))));
      await expectLater(
        api.get('/children').timeout(const Duration(seconds: 3)),
        throwsA(
          isA<DioException>().having(
            (e) => ErrorHandlerService.handle(e).code,
            'code',
            'SESSION_STORAGE_ERROR',
          ),
        ),
      );
    },
  );
}
