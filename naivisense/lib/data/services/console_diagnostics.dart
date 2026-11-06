import 'dart:convert';
import 'dart:ui';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Console-only diagnostics. No telemetry requests or persistent client logs.
class ConsoleDiagnostics {
  static void Function(String) write = debugPrintSynchronously;
  static final Expando<bool> _reported = Expando<bool>();
  static DateTime _window = DateTime.now();
  static int _count = 0;

  static void report(
    Object error, {
    required String code,
    String? requestId,
    int? status,
    StackTrace? stack,
    String? method,
    String? path,
  }) {
    // Routine user connectivity/auth/form errors are handled by the UI.
    if ({
      'CONNECTION_ERROR',
      'TIMEOUT',
      'CANCELLED',
      'UNAUTHORIZED',
      'FORBIDDEN',
      'VALIDATION_ERROR',
      'NOT_FOUND',
      'RATE_LIMITED',
      'CONFLICT',
      'SIGN_OUT_PENDING',
      'EDIT_CONFLICT',
      'EDIT_VERSION_REQUIRED',
    }.contains(code)) {
      return;
    }
    try {
      if (error is Exception || error is Error) {
        if (_reported[error] == true) return;
        _reported[error] = true;
      }
      final now = DateTime.now();
      if (now.difference(_window) >= const Duration(minutes: 1)) {
        _window = now;
        _count = 0;
      }
      if (_count >= 10) return;
      _count++;
      final trace =
          stack ??
          (error is DioException
              ? error.stackTrace
              : error is Error
              ? error.stackTrace
              : null);
      final frames = <String>[];
      if (trace != null) {
        final source = trace.toString();
        final limited = source.length > 4096
            ? source.substring(0, 4096)
            : source;
        // Retain file/line locations, never complete URLs, source or values.
        for (final match in RegExp(
          r'([a-z0-9_.-]+\.(?:dart|js)):(\d+)(?::(\d+))?',
        ).allMatches(limited)) {
          frames.add(
            '${match[1]}:${match[2]}${match[3] == null ? '' : ':${match[3]}'}',
          );
          if (frames.length == 8) break;
        }
      }
      write(
        jsonEncode({
          'code': RegExp(r'^[A-Z0-9_]{1,80}$').hasMatch(code)
              ? code
              : 'CLIENT_ERROR',
          'summary':
              'Application failure. Use the code, request ID and frame locations to investigate.',
          'exceptionType': error.runtimeType.toString(),
          if (requestId != null &&
              RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(requestId))
            'requestId': requestId,
          'status': ?status,
          if (method != null &&
              {'GET', 'POST', 'PATCH', 'PUT', 'DELETE'}.contains(method))
            'method': method,
          if (path != null) 'endpoint': _endpoint(path),
          'frames': frames,
        }),
      );
    } catch (_) {
      /* Diagnostic output must not break error handling. */
    }
  }

  @visibleForTesting
  static void resetBudget() {
    _count = 0;
    _window = DateTime.now();
  }

  static String _endpoint(String path) {
    final segments = Uri.tryParse(path)?.pathSegments.toList() ?? [];
    if (segments.length >= 2 && segments[0] == 'api' && segments[1] == 'v1') {
      segments.removeRange(0, 2);
    }
    const resources = {
      'auth',
      'users',
      'children',
      'sessions',
      'session-notes',
      'session-timings',
      'payments',
      'alerts',
      'concerns',
      'reviews',
      'videos',
      'media',
      'assessments',
      'home-plans',
      'diet-plans',
      'notifications',
      'attendance',
      'verification',
      'goals',
      'ai',
      'google',
      'reports',
      'rag',
      'chat',
    };
    if (segments.isEmpty || !resources.contains(segments.first)) {
      return '/{route}';
    }
    return '/${segments.first}${segments.length > 1 ? '/{action-or-id}' : ''}';
  }

  static void install({VoidCallback? showUserError}) {
    FlutterError.onError = (details) {
      if (details.silent || details.library == 'image resource service') return;
      report(
        details.exception,
        code: 'CLIENT_FRAMEWORK_ERROR',
        stack: details.stack,
      );
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => showUserError?.call(),
      );
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      if (error is DioException &&
          {
            DioExceptionType.connectionError,
            DioExceptionType.connectionTimeout,
            DioExceptionType.receiveTimeout,
            DioExceptionType.sendTimeout,
            DioExceptionType.cancel,
          }.contains(error.type)) {
        return true;
      }
      report(error, code: 'CLIENT_RUNTIME_ERROR', stack: stack);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => showUserError?.call(),
      );
      return true;
    };
    ErrorWidget.builder = (_) => const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: Text(
          'This screen could not load. Please refresh or restart the app.',
        ),
      ),
    );
  }
}
