import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/data/services/location_service.dart';
import '../../../data/services/storage_service.dart';

import '../../../data/repositories/attendance_repository.dart';

class AttendanceState {
  final String? loadingSessionId;
  final bool success;
  final String? error;

  const AttendanceState({
    this.loadingSessionId,
    this.success = false,
    this.error,
  });

  bool isLoading(String sessionId) => loadingSessionId == sessionId;

  AttendanceState copyWith({
    String? loadingSessionId,
    bool? success,
    String? error,
  }) {
    return AttendanceState(
      loadingSessionId: loadingSessionId,
      success: success ?? this.success,
      error: error,
    );
  }
}

class AttendanceNotifier extends Notifier<AttendanceState> {
  bool _isSubmitting = false;
  int _requestGeneration = 0;
  bool _disposed = false;

  @override
  AttendanceState build() {
    ref.onDispose(() {
      _disposed = true;
      _requestGeneration++;
    });
    return const AttendanceState();
  }

  Future<bool> markAttendance(
    String childId,
    String sessionId, {
    String mode = 'offline',
  }) async {
    if (_isSubmitting) return false;

    _isSubmitting = true;
    final generation = ++_requestGeneration;
    bool current() => !_disposed && generation == _requestGeneration;

    state = state.copyWith(
      loadingSessionId: sessionId,
      success: false,
      error: null,
    );

    try {
      final actor = await StorageService.instance.getUserId();
      if (mode != 'online' && mode != 'offline') {
        throw const AppException(
          'Refresh the session before checking in.',
          code: 'INVALID_SESSION_MODE',
        );
      }
      final position = mode == 'online'
          ? null
          : await LocationService.getCurrentLocation(requiredForAction: true);
      if (!current() || actor != await StorageService.instance.getUserId())
        return false;

      if (mode == 'offline' && position == null) {
        state = state.copyWith(
          loadingSessionId: null,
          success: false,
          error: 'Unable to get current location.',
        );

        _isSubmitting = false;
        return false;
      }

      await ref
          .read(attendanceRepositoryProvider)
          .markAttendance(
            childId: childId,
            sessionId: sessionId,
            date: DateTime.now(),
            latitude: position?.latitude,
            longitude: position?.longitude,
          );
      if (!current() || actor != await StorageService.instance.getUserId())
        return false;

      state = state.copyWith(
        loadingSessionId: null,
        success: true,
        error: null,
      );

      _isSubmitting = false;
      return true;
    } catch (e) {
      if (!current()) return false;
      state = state.copyWith(
        loadingSessionId: null,
        success: false,
        error: ErrorHandlerService.handle(e).message,
      );

      _isSubmitting = false;
      return false;
    } finally {
      if (current()) _isSubmitting = false;
    }
  }

  void reset() {
    _requestGeneration++;
    _isSubmitting = false;
    state = const AttendanceState();
  }
}

final attendanceProvider =
    NotifierProvider<AttendanceNotifier, AttendanceState>(
      AttendanceNotifier.new,
    );
