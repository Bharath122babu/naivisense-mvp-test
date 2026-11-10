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
  final List<String> validationFields;
  final List<String> pendingDocumentTypes;
  const TherapistEnrollmentState({
    this.inviteUrl,
    this.loading = false,
    this.error,
    this.success = false,
    this.validationFields = const [],
    this.pendingDocumentTypes = const [],
  });
  TherapistEnrollmentState copyWith({
    bool? loading,
    String? error,
    bool? success,
    String? inviteUrl,
    List<String>? validationFields,
    List<String>? pendingDocumentTypes,
  }) => TherapistEnrollmentState(
    inviteUrl: inviteUrl ?? this.inviteUrl,
    validationFields: validationFields ?? this.validationFields,
    pendingDocumentTypes: pendingDocumentTypes ?? this.pendingDocumentTypes,
    loading: loading ?? this.loading,
    error: error,
    success: success ?? this.success,
  );
}

class TherapistEnrollmentNotifier extends Notifier<TherapistEnrollmentState> {
  final _pendingFiles = <String, XFile>{};
  String? _pendingProfileId;
  int _generation = 0;
  void beginForm(String? id) {
    _generation++;
    if (id == null || id != _pendingProfileId) {
      _pendingFiles.clear();
      _pendingProfileId = null;
    }
    state = TherapistEnrollmentState(
      pendingDocumentTypes: _pendingFiles.keys.toList(),
      error: _pendingFiles.isEmpty
          ? null
          : 'Profile already saved. Retry the remaining documents.',
    );
  }

  void clearError() =>
      state = state.copyWith(validationFields: [], error: null);
  void discardPendingDocument(String kind) {
    _pendingFiles.remove(kind);
    state = state.copyWith(
      pendingDocumentTypes: _pendingFiles.keys.toList(),
      error: null,
    );
  }

  Future<bool> retryDocuments({
    required String id,
    XFile? profilePhoto,
    XFile? degreeCert,
    XFile? identityProof,
  }) async {
    if (state.loading || _pendingProfileId == null || _pendingProfileId != id)
      return false;
    final operation = _generation;
    final target = _pendingProfileId!;
    state = state.copyWith(loading: true);
    final replacements = {
      'photo': profilePhoto,
      'degree': degreeCert,
      'identity': identityProof,
    };
    String? failure;
    for (final kind in _pendingFiles.keys.toList()) {
      try {
        final file = replacements[kind] ?? _pendingFiles[kind]!;
        final document = await prepareTherapistDocument(
          file,
          photo: kind == 'photo',
        );
        if (operation != _generation) return false;
        await ref
            .read(apiServiceProvider)
            .postForm(
              '/users/therapists/$target/$kind',
              FormData.fromMap({'file': document.multipart(file.name)}),
            );
        if (operation != _generation) return false;
        _pendingFiles.remove(kind);
      } catch (error) {
        failure = ErrorHandlerService.handle(error).message;
      }
    }
    if (operation != _generation) return false;
    ref.invalidate(therapistsOverviewProvider);
    state = state.copyWith(
      loading: false,
      success: _pendingFiles.isEmpty,
      pendingDocumentTypes: _pendingFiles.keys.toList(),
      error: failure == null
          ? null
          : 'Profile already saved. Retry the remaining documents. $failure',
    );
    return _pendingFiles.isEmpty;
  }

  @override
  TherapistEnrollmentState build() => const TherapistEnrollmentState();

  Future<bool> submit({
    required Map<String, dynamic> data,
    XFile? profilePhoto,
    XFile? degreeCert,
    XFile? identityProof,
  }) async {
    if (state.loading) return false;
    final operation = _generation;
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
      if (operation != _generation) return false;
      final api = ref.read(apiServiceProvider);

      // Create therapist account + profile
      final res = await api.post<Map<String, dynamic>>(
        '/users/therapists',
        data: data,
      );
      if (operation != _generation) {
        ref.invalidate(therapistsOverviewProvider);
        return false;
      }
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

      if (operation != _generation) return false;
      ref.invalidate(therapistsOverviewProvider);
      state = state.copyWith(loading: false, success: true);
      return true;
    } catch (e) {
      if (operation != _generation) return false;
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
        validationFields: ErrorHandlerService.validationFields(
          ErrorHandlerService.handle(e).details,
        ),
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
    final operation = _generation;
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
      if (operation != _generation) return false;
      final api = ref.read(apiServiceProvider);

      await api.patch<Map<String, dynamic>>('/users/$id', data: data);
      if (operation != _generation) {
        ref.invalidate(therapistsOverviewProvider);
        return false;
      }
      _pendingProfileId = id;
      _pendingFiles.clear();
      final files = {
        'photo': profilePhoto,
        'degree': degreeCert,
        'identity': identityProof,
      };
      String? failure;
      await Future.wait([
        for (final (kind, document) in documents)
          () async {
            try {
              await api.postForm(
                '/users/therapists/$id/$kind',
                FormData.fromMap({'file': document}),
              );
            } catch (error) {
              if (operation != _generation) return;
              _pendingFiles[kind] = files[kind]!;
              failure = ErrorHandlerService.handle(error).message;
            }
          }(),
      ]);
      if (operation != _generation) return false;
      if (_pendingFiles.isNotEmpty) {
        ref.invalidate(therapistsOverviewProvider);
        state = state.copyWith(
          loading: false,
          pendingDocumentTypes: _pendingFiles.keys.toList(),
          error:
              'Profile saved. Only these documents need retry: ${_pendingFiles.keys.join(', ')}. $failure',
        );
        return false;
      }

      if (operation != _generation) return false;
      ref.invalidate(therapistsOverviewProvider);
      state = state.copyWith(loading: false, success: true);
      return true;
    } catch (e) {
      if (operation != _generation) return false;
      state = state.copyWith(
        loading: false,
        error: ErrorHandlerService.handle(e).message,
        validationFields: ErrorHandlerService.validationFields(
          ErrorHandlerService.handle(e).details,
        ),
      );
      return false;
    }
  }
}

final therapistEnrollmentProvider =
    NotifierProvider<TherapistEnrollmentNotifier, TherapistEnrollmentState>(
      TherapistEnrollmentNotifier.new,
    );
