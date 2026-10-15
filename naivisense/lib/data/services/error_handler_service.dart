import 'package:dio/dio.dart';
import 'console_diagnostics.dart';

class AppException implements Exception {
  final String message;
  final String? code;
  final bool retryable;
  final dynamic details;
  final int? statusCode;
  final String? requestId;
  final Duration? retryAfter;
  final bool cancelled;

  const AppException(
    this.message, {
    this.code,
    this.retryable = false,
    this.details,
    this.statusCode,
    this.requestId,
    this.retryAfter,
    this.cancelled = false,
  });

  @override
  String toString() => message;
}

class ErrorHandlerService {
  ErrorHandlerService._();

  static AppException handle(Object error) {
    final result = _parse(error);
    ConsoleDiagnostics.report(error, code: result.code ?? 'CLIENT_ERROR',
      requestId: result.requestId, status: result.statusCode,
      method: error is DioException ? error.requestOptions.method : null,
      path: error is DioException ? error.requestOptions.path : null);
    return result;
  }

  static AppException _parse(Object error) {
    if (error is AppException) return error;
    if (error is DioException) {
      if (error.error is AppException) return error.error as AppException;
      final response = error.response;
      final status = response?.statusCode;
      final data = response?.data;
      final envelope = data is Map ? data['error'] : null;
      final requestId = _text(_header(response, 'x-request-id'));
      final retryAfter = _retryAfter(_header(response, 'retry-after'));
      if (envelope is Map) {
        final message = _text(envelope['message']);
        final code = _text(envelope['code']);
        if (message != null && code != null) {
          return AppException(
            code == 'VALIDATION_ERROR' &&
                    {
                      'invalid request',
                      'please check the request fields',
                    }.contains(message.toLowerCase())
                ? 'Please check the form fields and try again.'
                : status != null && status >= 500 ? _statusError(status).$1 : message,
            code: code,
            retryable: envelope['retryable'] == true,
            details: envelope['details'],
            statusCode: status,
            requestId: requestId,
            retryAfter: retryAfter,
          );
        }
      }

      final (message, code, retryable) = switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => (
          'The request timed out. Check whether your changes were saved before trying again.',
          'TIMEOUT',
          true,
        ),
        DioExceptionType.connectionError => (
          'Cannot reach the server. Check your connection and try again.',
          'CONNECTION_ERROR',
          true,
        ),
        DioExceptionType.badCertificate => (
          'The server connection could not be verified. Please contact support.',
          'BAD_CERTIFICATE',
          false,
        ),
        DioExceptionType.cancel => ('Request cancelled.', 'CANCELLED', false),
        _ => _statusError(status),
      };
      return AppException(
        message,
        code: code,
        retryable: retryable,
        statusCode: status,
        requestId: requestId,
        retryAfter: retryAfter,
        cancelled: error.type == DioExceptionType.cancel,
      );
    }
    if (error is FormatException || error is TypeError) {
      return const AppException(
        'The server returned an unexpected response. Please refresh and try again.',
        code: 'INVALID_RESPONSE',
      );
    }
    // Never expose exception text: it can contain URLs, credentials or records.
    return const AppException(
      'Something went wrong. Please try again or contact support.',
      code: 'UNEXPECTED_ERROR',
    );
  }

  static String? _text(dynamic value) {
    if (value is! String) return null;
    final text = value.trim();
    if (text.isEmpty ||
        text.length > 500 ||
        text.contains(RegExp(r'[<>\r\n]'))) {
      return null;
    }
    return text;
  }

  static String? _header(Response<dynamic>? response, String name) {
    final values = response?.headers[name];
    return values == null || values.isEmpty ? null : values.first;
  }

  static Duration? _retryAfter(String? value) {
    final seconds = int.tryParse(value ?? '');
    return seconds != null && seconds >= 0 ? Duration(seconds: seconds) : null;
  }

  static (String, String, bool) _statusError(int? status) => switch (status) {
    400 || 422 => (
      'Please check the form fields and try again.',
      'VALIDATION_ERROR',
      false,
    ),
    401 => (
      'Your session has expired. Please sign in again.',
      'UNAUTHORIZED',
      false,
    ),
    402 => (
      'This service requires billing or plan activation. Please contact your administrator.',
      'PAYMENT_REQUIRED',
      false,
    ),
    403 => (
      'You do not have permission to perform this action.',
      'FORBIDDEN',
      false,
    ),
    404 => (
      'This item could not be found. Refresh the page to check its status.',
      'NOT_FOUND',
      false,
    ),
    405 => (
      'This action is unavailable. Please contact support.',
      'METHOD_NOT_ALLOWED',
      false,
    ),
    409 => (
      'This conflicts with an existing record. Refresh and check before trying again.',
      'CONFLICT',
      false,
    ),
    413 => (
      'The upload is too large. Please select a smaller file.',
      'REQUEST_TOO_LARGE',
      false,
    ),
    429 => (
      'Too many requests. Please wait before trying again.',
      'RATE_LIMITED',
      true,
    ),
    500 || 502 || 503 || 504 => (
      'The service is temporarily unavailable. Check whether your changes were saved before trying again.',
      'SERVICE_UNAVAILABLE',
      true,
    ),
    _ => (
      'The request could not be completed. Please try again or contact support.',
      'REQUEST_FAILED',
      false,
    ),
  };
}
