import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/services/error_handler_service.dart';

DioException failure({
  int? status,
  dynamic data,
  DioExceptionType type = DioExceptionType.badResponse,
  Map<String, List<String>>? headers,
}) {
  final options = RequestOptions(path: '/children');
  return DioException(
    requestOptions: options,
    type: type,
    message: 'SECRET URL AND TOKEN',
    response: status == null
        ? null
        : Response(
            requestOptions: options,
            statusCode: status,
            data: data,
            headers: Headers.fromMap(headers ?? {}),
          ),
  );
}

void main() {
  for (final code in [
    'AI_TIMEOUT',
    'AI_BUSY',
    'AI_PROVIDER_QUOTA',
    'AI_UPSTREAM_ERROR',
    'AI_INCOMPLETE_RESPONSE',
  ]) {
    test(
      '$code uses AI-specific recovery copy without leaking upstream text',
      () {
        final result = ErrorHandlerService.handle(
          failure(
            status: 504,
            data: {
              'error': {
                'code': code,
                'message': 'SECRET provider response',
                'retryable': true,
              },
            },
          ),
        );
        expect(result.message, contains('AI'));
        expect(result.message, isNot(contains('changes were saved')));
        expect(result.message, isNot(contains('SECRET')));
        expect(result.code, code);
        expect(result.retryable, isTrue);
      },
    );
  }
  test(
    'HTTP-date rate limit uses server time and malformed delays are ignored',
    () {
      final error = ErrorHandlerService.handle(
        failure(
          status: 429,
          headers: {
            'date': ['Wed, 04 Nov 2026 10:00:00 GMT'],
            'retry-after': ['Wed, 04 Nov 2026 10:02:00 GMT'],
          },
        ),
      );
      expect(error.retryAfter, const Duration(minutes: 2));
      for (final value in [
        '-1',
        'NaN',
        '9999999999999999999999999',
        'not a date',
      ]) {
        expect(
          ErrorHandlerService.handle(
            failure(
              status: 429,
              headers: {
                'retry-after': [value],
              },
            ),
          ).retryAfter,
          isNull,
        );
      }
    },
  );
  test('edit and disabled-service failures have actionable safe copy', () {
    expect(
      ErrorHandlerService.handle(failure(status: 428)).code,
      'EDIT_VERSION_REQUIRED',
    );
    final ai = ErrorHandlerService.handle(
      failure(
        status: 503,
        data: {
          'error': {
            'code': 'AI_NOT_CONFIGURED',
            'message': 'SECRET provider configuration',
            'retryable': false,
          },
        },
      ),
    );
    expect(ai.message, contains('Continue manually'));
    expect(ai.message, isNot(contains('SECRET')));
    expect(ai.retryable, isFalse);
  });
  test('keeps domain errors and safe support metadata', () {
    final error = ErrorHandlerService.handle(
      failure(
        status: 409,
        data: {
          'error': {
            'code': 'SESSION_CONFLICT',
            'message': 'This time is already booked',
            'retryable': false,
            'details': {'field': 'scheduled_at'},
          },
        },
        headers: {
          'x-request-id': ['request-123', 'duplicate'],
          'retry-after': ['5'],
        },
      ),
    );
    expect(error.message, 'This time is already booked');
    expect(error.code, 'SESSION_CONFLICT');
    expect(error.statusCode, 409);
    expect(error.requestId, 'request-123');
    expect(error.retryAfter, const Duration(seconds: 5));
  });
  for (final data in [
    null,
    '<html>SECRET</html>',
    [],
    {'error': 'SECRET'},
    {'error': []},
    {
      'error': {'message': 2, 'code': [], 'retryable': 'yes'},
    },
    {
      'error': {'message': '<html>SECRET</html>', 'code': 'SECRET'},
    },
  ]) {
    test('malformed envelope uses safe fallback: $data', () {
      final error = ErrorHandlerService.handle(
        failure(status: 503, data: data),
      );
      expect(error.code, 'SERVICE_UNAVAILABLE');
      expect(error.retryable, isTrue);
      expect(error.message, isNot(contains('SECRET')));
    });
  }
  for (final status in [
    400,
    401,
    402,
    403,
    404,
    405,
    409,
    413,
    422,
    429,
    500,
    502,
    503,
    504,
  ]) {
    test('non-JSON HTTP $status is handled', () {
      final error = ErrorHandlerService.handle(failure(status: status));
      expect(error.statusCode, status);
      expect(error.message, isNot(contains('SECRET')));
      expect(error.code, isNot('REQUEST_FAILED'));
      expect(error.retryable, status == 429 || status >= 500);
    });
  }
  for (final type in [
    DioExceptionType.connectionTimeout,
    DioExceptionType.sendTimeout,
    DioExceptionType.receiveTimeout,
    DioExceptionType.connectionError,
  ]) {
    test('$type is retryable without leaking internals', () {
      final error = ErrorHandlerService.handle(failure(type: type));
      expect(error.retryable, isTrue);
      expect(error.message, isNot(contains('SECRET')));
    });
  }
  test('cancellation and certificate errors are distinct', () {
    expect(
      ErrorHandlerService.handle(
        failure(type: DioExceptionType.cancel),
      ).cancelled,
      isTrue,
    );
    expect(
      ErrorHandlerService.handle(
        failure(type: DioExceptionType.badCertificate),
      ).code,
      'BAD_CERTIFICATE',
    );
    expect(
      ErrorHandlerService.handle(
        failure(type: DioExceptionType.badCertificate),
      ).retryable,
      isFalse,
    );
  });
  test('unknown and parsing errors never display exception contents', () {
    expect(
      ErrorHandlerService.handle(Exception('SECRET PASSWORD')).message,
      isNot(contains('SECRET')),
    );
    expect(
      ErrorHandlerService.handle(const FormatException('SECRET')).code,
      'INVALID_RESPONSE',
    );
    const domain = AppException('Select a video', code: 'VIDEO_REQUIRED');
    expect(identical(ErrorHandlerService.handle(domain), domain), isTrue);
    expect(
      identical(
        ErrorHandlerService.handle(
          DioException(
            requestOptions: RequestOptions(path: '/videos'),
            error: domain,
          ),
        ),
        domain,
      ),
      isTrue,
    );
  });
}
