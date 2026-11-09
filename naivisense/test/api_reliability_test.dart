import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:naivisense/core/constants/app_constants.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/data/models/session.dart';
import 'api_error_handling_test.dart' as support;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({
      AppConstants.keyUserId: 'retry-user',
    });
    FlutterSecureStorage.setMockInitialValues({
      AppConstants.keyAccessToken: 'synthetic-access',
    });
  });

  test(
    'identical in-flight reads combine, completed reads are not cached',
    () async {
      final gate = Completer<void>();
      final started = Completer<void>();
      var calls = 0;
      final api = ApiService(
        client: support.client(
          support.Adapter((options) async {
            calls++;
            if (!started.isCompleted) started.complete();
            await gate.future;
            return support.jsonBody({'count': calls}, 200);
          }),
        ),
      );
      final first = api.get('/children/one', params: {'a': 1, 'b': 2});
      await started.future;
      final second = api.get('/children/one', params: {'b': 2, 'a': 1});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      gate.complete();
      await Future.wait([first, second]);
      expect(calls, 1);
      await api.get('/children/one', params: {'a': 1, 'b': 2});
      expect(calls, 2);
    },
  );

  test('mutation boundary does not reuse an older in-flight read', () async {
    final gate = Completer<void>();
    final started = Completer<void>();
    var reads = 0;
    final api = ApiService(
      client: support.client(
        support.Adapter((options) async {
          if (options.method == 'GET') {
            reads++;
            if (reads == 1) {
              started.complete();
              await gate.future;
            }
          }
          return support.jsonBody({}, 200);
        }),
      ),
    );
    final old = api.get('/children/one');
    await started.future;
    await api.patch('/children/one', data: {'name': 'Changed'});
    await api.get('/children/one');
    expect(reads, 2);
    gate.complete();
    await old;
  });

  test(
    'account switch never shares or returns an earlier account read',
    () async {
      final gate = Completer<void>();
      final started = Completer<void>();
      var reads = 0;
      final api = ApiService(
        client: support.client(
          support.Adapter((options) async {
            reads++;
            if (reads == 1) {
              started.complete();
              await gate.future;
            }
            return support.jsonBody({}, 200);
          }),
        ),
      );
      final old = api.get('/children');
      final rejected = expectLater(
        old,
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', 'ACCOUNT_CHANGED'),
        ),
      );
      await started.future;
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(AppConstants.keyUserId, 'other-user');
      await api.get('/children');
      expect(reads, 2);
      gate.complete();
      await rejected;
    },
  );

  test(
    'uncertain create keeps identity across new service instances, successful create clears it',
    () async {
      final keys = <String>[];
      final adapter = support.Adapter((options) {
        keys.add(options.headers['Idempotency-Key'] as String);
        if (keys.length == 1) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return support.jsonBody({'_id': 'payment'}, 200);
      });
      final payload = {'amount_paise': 500};
      await expectLater(
        ApiService(
          client: support.client(adapter),
        ).post('/payments', data: payload),
        throwsA(isA<DioException>()),
      );
      await ApiService(
        client: support.client(adapter),
      ).post('/payments', data: payload);
      await ApiService(
        client: support.client(adapter),
      ).post('/payments', data: payload);
      expect(keys[0], keys[1]);
      expect(keys[2], isNot(keys[1]));
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getKeys().where((k) => k.startsWith('ns_operation_')),
        isEmpty,
      );
    },
  );

  for (final path in [
    '/children',
    '/users/therapists-overview',
    '/chatbot/thread/thread-id/messages',
  ]) {
    test('$path retains records after the first 100', () async {
      final offsets = <dynamic>[];
      final adapter = support.Adapter((options) {
        expect(options.path, path);
        offsets.add(options.queryParameters['offset']);
        if (offsets.length == 1) {
          return ResponseBody.fromString(
            jsonEncode(List.generate(100, (index) => {'_id': index})),
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
              'x-next-offset': ['100'],
            },
          );
        }
        return support.jsonBody([
          {'_id': 100},
        ], 200);
      });
      final result = await ApiService(
        client: support.client(adapter),
      ).get(path);
      expect(
        (result.data as List).map((e) => e['_id']),
        List.generate(101, (i) => i),
      );
      expect(offsets, [null, 100]);
    });
  }

  test('explicit pagination returns one page', () async {
    var calls = 0;
    final adapter = support.Adapter((options) {
      calls++;
      return ResponseBody.fromString(
        '[]',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
          'x-next-offset': ['100'],
        },
      );
    });
    await ApiService(
      client: support.client(adapter),
    ).get('/children', params: {'limit': 100});
    expect(calls, 1);
  });

  test(
    'multipart identity is stable across distinct equivalent form bodies',
    () async {
      final keys = <String>[];
      final adapter = support.Adapter((options) {
        keys.add(options.headers['Idempotency-Key'] as String);
        if (keys.length == 1) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return support.jsonBody({'_id': 'video'}, 200);
      });
      FormData form() => FormData.fromMap({
        'title': 'Synthetic',
        'video': MultipartFile.fromBytes([1, 2, 3], filename: 'test.mp4'),
      });
      await expectLater(
        ApiService(client: support.client(adapter)).postForm('/videos', form()),
        throwsA(isA<DioException>()),
      );
      await ApiService(
        client: support.client(adapter),
      ).postForm('/videos', form());
      expect(keys[0], keys[1]);
    },
  );

  test('calendar pending and failure messages are explicit', () {
    final body = {
      '_id': 's',
      'scheduled_at': '2036-01-01T10:00:00Z',
      'mode': 'online',
      'calendar_sync_status': 'pending',
    };
    expect(
      SessionModel.fromJson(body).calendarSyncMessage,
      contains('prepared'),
    );
    expect(
      SessionModel.fromJson({
        ...body,
        'calendar_sync_status': 'failed',
      }).calendarSyncMessage,
      contains('needs attention'),
    );
  });
}
