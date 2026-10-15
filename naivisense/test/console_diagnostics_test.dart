import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/services/console_diagnostics.dart';
import 'package:naivisense/data/services/error_handler_service.dart';

void main() {
  final lines = <String>[];
  late void Function(String) original;
  setUp(() {
    original = ConsoleDiagnostics.write;
    ConsoleDiagnostics.write = lines.add;
    ConsoleDiagnostics.resetBudget();
    lines.clear();
  });
  tearDown(() {
    ConsoleDiagnostics.write = original;
  });

  test(
    'console has support details while UI and console omit private values',
    () {
      final request = RequestOptions(
        path: '/children/private-child?token=SECRET',
        method: 'POST',
        headers: {'Authorization': 'Bearer SECRET'},
        data: {'password': 'SECRET'},
      );
      final source = DioException(
        requestOptions: request,
        message: 'SECRET private message',
        stackTrace: StackTrace.fromString(
          'at save (https://private.example/api_service.dart:22:3?token=SECRET)',
        ),
        response: Response(
          requestOptions: request,
          statusCode: 500,
          headers: Headers.fromMap({
            'x-request-id': ['request-123'],
          }),
          data: {
            'error': {
              'code': 'INTERNAL_ERROR',
              'message': 'SECRET SQL',
              'details': {'patient': 'SECRET'},
            },
          },
        ),
      );
      final failure = ErrorHandlerService.handle(source);
      expect(failure.message, isNot(contains('SECRET')));
      final detail = jsonDecode(lines.single) as Map;
      expect(detail['code'], 'INTERNAL_ERROR');
      expect(detail['status'], 500);
      expect(detail['requestId'], 'request-123');
      expect(detail['frames'], ['api_service.dart:22:3']);
      expect(detail['endpoint'], '/children/{action-or-id}');
      expect(lines.single, isNot(contains('SECRET')));
      expect(lines.single, isNot(contains('private.example')));
      ErrorHandlerService.handle(source);
      expect(lines, hasLength(1));
    },
  );

  test('network chatter is excluded and console rate remains bounded', () {
    for (var i = 0; i < 50; i++) {
      ErrorHandlerService.handle(
        DioException(
          requestOptions: RequestOptions(path: '/children'),
          type: DioExceptionType.connectionError,
        ),
      );
    }
    expect(lines, isEmpty);
    for (var i = 0; i < 100; i++) {
      ConsoleDiagnostics.report(
        StateError('SECRET'),
        code: 'CLIENT_RUNTIME_ERROR',
      );
    }
    expect(lines, hasLength(10));
    expect(lines.join(), isNot(contains('SECRET')));
  });
}
