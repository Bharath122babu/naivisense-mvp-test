import 'package:naivisense/data/services/resource_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/models/user.dart';
import '../../../data/repositories/children_repository.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';
import 'center_head_provider.dart';

// Fetch therapists for dropdown
final therapistsProvider = FutureProvider.autoDispose<List<UserModel>>(
  (ref) => resourceRead(
    ref,
    resource: 'accounts',
    load: () async {
      final api = ref.read(apiServiceProvider);
      final res = await api.get('/users/staff', params: {'role': 'therapist'});
      final leads = await api.get(
        '/users/staff',
        params: {'role': 'lead_therapist'},
      );
      final list = [
        ...res.data as List<dynamic>,
        ...leads.data as List<dynamic>,
      ];
      return list
          .map((e) => UserModel.fromJson(e as Map<String, dynamic>))
          .toList();
    },
  ),
);

// Fetch parents for dropdown
final parentsProvider = FutureProvider.autoDispose<List<UserModel>>(
  (ref) => resourceRead(
    ref,
    resource: 'accounts',
    load: () async {
      final api = ref.read(apiServiceProvider);
      final res = await api.get('/users/staff', params: {'role': 'parent'});
      final list = res.data as List<dynamic>;
      return list
          .map((e) => UserModel.fromJson(e as Map<String, dynamic>))
          .toList();
    },
  ),
);

class EnrollmentState {
  final String? recurrenceWarning;
  final bool loading;
  final String? error;
  // Structured payload from AppException.details (e.g. an availability
  // conflict's therapist name / available slots / session modes) when
  // the backend sent one — null for plain-message errors.
  final Map<String, dynamic>? errorDetails;
  final bool success;
  const EnrollmentState({
    this.recurrenceWarning,
    this.loading = false,
    this.error,
    this.errorDetails,
    this.success = false,
  });
  EnrollmentState copyWith({
    bool? loading,
    String? error,
    Map<String, dynamic>? errorDetails,
    bool? success,
    String? recurrenceWarning,
  }) => EnrollmentState(
    recurrenceWarning: recurrenceWarning,
    loading: loading ?? this.loading,
    error: error,
    errorDetails: errorDetails,
    success: success ?? this.success,
  );
}

class EnrollmentNotifier extends Notifier<EnrollmentState> {
  @override
  EnrollmentState build() => const EnrollmentState();

  Future<bool> submit(Map<String, dynamic> payload) async {
    if (state.loading) return false;
    state = state.copyWith(loading: true, error: null);
    try {
      final saved = await ref
          .read(childrenRepositoryProvider)
          .createChild(payload);
      state = state.copyWith(
        loading: false,
        success: true,
        recurrenceWarning: saved.recurrence?.warning,
      );
      ref.invalidate(centerChildrenProvider);
      return true;
    } catch (e) {
      final details = e is AppException && e.details is Map
          ? Map<String, dynamic>.from(e.details as Map)
          : {
              'validation_fields': ErrorHandlerService.validationFields(
                ErrorHandlerService.handle(e).details,
              ),
            };
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
        errorDetails: details,
      );
      return false;
    }
  }

  /// Edit path: same shape as `submit`, but `PATCH`es the existing child
  /// (`ChildrenRepository.updateChild`, already used elsewhere) instead
  /// of creating a new one.
  Future<bool> update(String id, Map<String, dynamic> payload) async {
    if (state.loading) return false;
    state = state.copyWith(loading: true, error: null);
    try {
      final saved = await ref
          .read(childrenRepositoryProvider)
          .updateChild(id, payload);
      state = state.copyWith(
        loading: false,
        success: true,
        recurrenceWarning: saved.recurrence?.warning,
      );
      ref.invalidate(centerChildrenProvider);
      return true;
    } catch (e) {
      final details = e is AppException && e.details is Map
          ? Map<String, dynamic>.from(e.details as Map)
          : {
              'validation_fields': ErrorHandlerService.validationFields(
                ErrorHandlerService.handle(e).details,
              ),
            };
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
        errorDetails: details,
      );
      return false;
    }
  }
}

final enrollmentProvider =
    NotifierProvider<EnrollmentNotifier, EnrollmentState>(
      EnrollmentNotifier.new,
    );
