import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:naivisense/core/constants/app_constants.dart';
import 'package:naivisense/data/services/api_service.dart';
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

  test(
    'list continuation is followed without silently dropping later records',
    () async {
      final offsets = <dynamic>[];
      final adapter = support.Adapter((options) {
        offsets.add(options.queryParameters['offset']);
        if (offsets.length == 1)
          return ResponseBody.fromString(
            '[{"_id":"a"}]',
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
              'x-next-offset': ['1'],
            },
          );
        return support.jsonBody([
          {'_id': 'b'},
        ], 200);
      });
      final result = await ApiService(
        client: support.client(adapter),
      ).get<List<dynamic>>('/children');
      expect(result.data!.map((e) => e['_id']), ['a', 'b']);
      expect(offsets, [null, 1]);
    },
  );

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
      contains('failed'),
    );
  });
}
