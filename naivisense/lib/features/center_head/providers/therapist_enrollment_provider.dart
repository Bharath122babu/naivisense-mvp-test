import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';
import 'center_head_provider.dart';
import '../../../data/services/therapist_document.dart';

class TherapistEnrollmentState {
  final String? inviteUrl;
  final bool loading;
  final String? error;
  final bool success;
  const TherapistEnrollmentState({
    this.inviteUrl,
    this.loading = false,
    this.error,
    this.success = false,
  });
  TherapistEnrollmentState copyWith({
    bool? loading,
    String? error,
    bool? success,
    String? inviteUrl,
  }) => TherapistEnrollmentState(
    inviteUrl: inviteUrl ?? this.inviteUrl,
    loading: loading ?? this.loading,
    error: error,
    success: success ?? this.success,
  );
}

class TherapistEnrollmentNotifier extends Notifier<TherapistEnrollmentState> {
  @override
  TherapistEnrollmentState build() => const TherapistEnrollmentState();

  Future<bool> submit({
    required Map<String, dynamic> data,
    XFile? profilePhoto,
    XFile? degreeCert,
    XFile? identityProof,
  }) async {
    if (state.loading) return false;
    state = const TherapistEnrollmentState(loading: true);
    bool accountCreated = false;
    try {
      // Validate all files before creating/updating an account.
      final documents = <(String, MultipartFile)>[
        if (profilePhoto != null)
          (
            'photo',
            (await prepareTherapistDocument(
              profilePhoto,
              photo: true,
            )).multipart(profilePhoto.name),
          ),
        if (degreeCert != null)
          (
            'degree',
            (await prepareTherapistDocument(
              degreeCert,
            )).multipart(degreeCert.name),
          ),
        if (identityProof != null)
          (
            'identity',
            (await prepareTherapistDocument(
              identityProof,
            )).multipart(identityProof.name),
          ),
      ];
      final api = ref.read(apiServiceProvider);

      // Create therapist account + profile
      final res = await api.post<Map<String, dynamic>>(
        '/users/therapists',
        data: data,
      );
      final account = (res.data!['user'] as Map<String, dynamic>?) ?? res.data!;
      final therapistId = account['_id'] as String;
      accountCreated = true;
      state = state.copyWith(inviteUrl: res.data?['invite_url'] as String?);

      // Upload documents in parallel
      await Future.wait([
        for (final (kind, document) in documents)
          api.postForm(
            '/users/therapists/$therapistId/$kind',
            FormData.fromMap({'file': document}),
          ),
      ]);

      ref.invalidate(therapistsOverviewProvider);
      state = state.copyWith(loading: false, success: true);
      return true;
    } catch (e) {
      if (accountCreated) {
        ref.invalidate(therapistsOverviewProvider);
        state = state.copyWith(
          loading: false,
          success: true,
          error:
              'Account created, but a document upload failed. Open Manage Enrollments to retry the documents. ${ErrorHandlerService.handle(e).message}',
        );
        return true;
      }
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );
      return false;
    }
  }

  /// Edit path: same shape as `submit`, but `PATCH`es the existing
  /// therapist instead of creating a new one — reuses the same document
  /// upload helper so a Centre Head can also replace a photo/degree/
  /// identity file while editing, not just at original enrollment.
  Future<bool> update({
    required String id,
    required Map<String, dynamic> data,
    XFile? profilePhoto,
    XFile? degreeCert,
    XFile? identityProof,
  }) async {
    if (state.loading) return false;
    state = const TherapistEnrollmentState(loading: true);
    try {
      // Validate all files before creating/updating an account.
      final documents = <(String, MultipartFile)>[
        if (profilePhoto != null)
          (
            'photo',
            (await prepareTherapistDocument(
              profilePhoto,
              photo: true,
            )).multipart(profilePhoto.name),
          ),
        if (degreeCert != null)
          (
            'degree',
            (await prepareTherapistDocument(
              degreeCert,
            )).multipart(degreeCert.name),
          ),
        if (identityProof != null)
          (
            'identity',
            (await prepareTherapistDocument(
              identityProof,
            )).multipart(identityProof.name),
          ),
      ];
      final api = ref.read(apiServiceProvider);

      await api.patch<Map<String, dynamic>>('/users/$id', data: data);

      await Future.wait([
        for (final (kind, document) in documents)
          api.postForm(
            '/users/therapists/$id/$kind',
            FormData.fromMap({'file': document}),
          ),
      ]);

      ref.invalidate(therapistsOverviewProvider);
      state = state.copyWith(loading: false, success: true);
      return true;
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
      );
      return false;
    }
  }
}

final therapistEnrollmentProvider =
    NotifierProvider<TherapistEnrollmentNotifier, TherapistEnrollmentState>(
      TherapistEnrollmentNotifier.new,
    );
