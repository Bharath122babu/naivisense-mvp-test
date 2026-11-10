import 'package:dio/dio.dart';
import 'package:intl/intl.dart';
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

  static const fieldLabels = <String, String>{
    'name': 'Full name',
    'phone': 'Phone number',
    'email': 'Email address',
    'password': 'Initial password',
    'dob': 'Date of birth',
    'gender': 'Gender',
    'qualification': 'Qualification',
    'license_number': 'Registration number',
    'organization_name': 'Organization',
    'certifications': 'Certifications',
    'years_experience': 'Experience',
    'available_slots': 'Weekly availability',
    'available_days': 'Weekly availability',
    'session_modes': 'Appointment mode',
    'session_duration': 'Session duration',
    'identity_proof_type': 'Identity proof',
    'therapists': 'Therapist assignments',
    'medical': 'Medical history',
    'parent_id': 'Parent',
    'diagnosis': 'Diagnosis',
    'therapy_targets': 'Therapy focus',
    'consent_record': 'Consent',
    'functional_baseline': 'Functional baseline',
    'home_context': 'Home context',
    'goals': 'Care goals',
    'nutrition_profile': 'Nutrition profile',
    'previous_therapy': 'Previous therapy',
    'emergency_contact': 'Emergency contact',
    'conditions_handled': 'Conditions handled',
    'age_groups': 'Age groups',
    'therapy_methods': 'Therapy methods',
    'workplace_type': 'Workplace type',
  };
  static List<String> validationFields(Object? details) {
    if (details is! List) return [];
    return {
      for (final row in details.whereType<Map>())
        for (final field
            in (row['loc'] is List ? row['loc'] as List : const []))
          if (field is String && fieldLabels.containsKey(field)) field,
    }.toList();
  }

  static String validationMessage(Object? details) {
    final labels = validationFields(
      details,
    ).map((field) => fieldLabels[field]!).toSet();
    return labels.isEmpty
        ? 'Please check the form fields and try again.'
        : 'Please check: ${labels.join(', ')}.';
  }

  static AppException handle(Object error) {
    final result = _parse(error);
    ConsoleDiagnostics.report(
      error,
      code: result.code ?? 'CLIENT_ERROR',
      requestId: result.requestId,
      status: result.statusCode,
      method: error is DioException ? error.requestOptions.method : null,
      path: error is DioException ? error.requestOptions.path : null,
    );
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
      final candidateId = _header(response, 'x-request-id');
      final requestId =
          candidateId != null &&
              RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(candidateId)
          ? candidateId
          : null;
      final retryAfter = _retryAfter(
        _header(response, 'retry-after'),
        _header(response, 'date'),
      );
      if (envelope is Map) {
        final message = _text(envelope['message']);
        final candidateCode = _text(envelope['code']);
        final code =
            candidateCode != null &&
                RegExp(r'^[A-Z0-9_]{1,80}$').hasMatch(candidateCode)
            ? candidateCode
            : null;
        if (message != null && code != null) {
          return AppException(
            code == 'VALIDATION_ERROR' &&
                    {
                      'invalid request',
                      'please check the request fields',
                    }.contains(message.toLowerCase())
                ? validationMessage(envelope['details'])
                : _recoveryMessage(code) ??
                      (status != null && status >= 500
                          ? _statusError(status).$1
                          : message),
            code: code,
            retryable:
                code != 'SCANNER_NOT_CONFIGURED' &&
                envelope['retryable'] == true,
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
        code == 'CONNECTION_ERROR' &&
                !{
                  'GET',
                  'HEAD',
                  'OPTIONS',
                }.contains(error.requestOptions.method)
            ? 'Cannot reach the server. Check whether your changes were saved before trying again.'
            : message,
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

  static DateTime? _httpDate(String? value) {
    if (value == null || value.length > 80) return null;
    for (final pattern in [
      "EEE, dd MMM yyyy HH:mm:ss 'GMT'",
      "EEEE, dd-MMM-yy HH:mm:ss 'GMT'",
      'EEE MMM d HH:mm:ss yyyy',
    ]) {
      try {
        return DateFormat(pattern, 'en_US').parseStrict(value, true);
      } on FormatException {
        /* Try the next HTTP-date format. */
      }
    }
    return null;
  }

  static Duration? _retryAfter(String? value, String? serverDate) {
    if (value == null || value.length > 80) return null;
    if (RegExp(r'^\d+$').hasMatch(value)) {
      final seconds = int.tryParse(value);
      // Avoid an overflowing Duration from an invalid intermediary header.
      return seconds != null && seconds <= 315360000
          ? Duration(seconds: seconds)
          : null;
    }
    final target = _httpDate(value);
    if (target == null) return null;
    final wait = target.difference(
      _httpDate(serverDate) ?? DateTime.now().toUtc(),
    );
    return wait.isNegative ? Duration.zero : wait;
  }

  static String? _recoveryMessage(String code) => switch (code) {
    'AI_TIMEOUT' => 'AI did not respond in time. Please try again.',
    'AI_BUSY' || 'AI_QUEUE_FULL' =>
      'AI is handling other requests. Please try again shortly.',
    'AI_PROVIDER_QUOTA' || 'AI_QUOTA_EXCEEDED' =>
      'The AI usage limit was reached. Please try again later.',
    'AI_UPSTREAM_ERROR' ||
    'AI_EMPTY_RESPONSE' ||
    'AI_INCOMPLETE_RESPONSE' ||
    'AI_RESPONSE_TOO_LARGE' =>
      'AI could not return a complete answer. Please try again.',
    'EDIT_CONFLICT' || 'EDIT_VERSION_REQUIRED' =>
      'This record may have changed. Keep your input, reopen the latest record and compare before saving again.',
    'AI_NOT_CONFIGURED' ||
    'AI_PROVIDER_NOT_APPROVED' ||
    'AI_PROVIDER_UNAVAILABLE' ||
    'AI_CLINICAL_ACCEPTANCE_REQUIRED' ||
    'AI_REFERENCE_ACCEPTANCE_REQUIRED' ||
    'AI_AUTH_ERROR' ||
    'AI_MODEL_UNAVAILABLE' =>
      'AI assistance is unavailable for this service. Continue manually or contact your centre administrator.',
    'RECOVERY_UNAVAILABLE' =>
      'Account email recovery is unavailable. Contact your centre administrator.',
    'SCANNER_NOT_CONFIGURED' =>
      'Uploads are unavailable until file scanning is configured. Contact your centre administrator.',
    'JOBS_UNAVAILABLE' =>
      'Background processing is unavailable. Contact your centre administrator.',
    'AUDIT_UNAVAILABLE' =>
      'The server could not confirm the completed request. Refresh to check whether your changes were saved before submitting again.',
    _ => null,
  };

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
    428 => (
      'Reopen the latest record and compare your input before saving again.',
      'EDIT_VERSION_REQUIRED',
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
