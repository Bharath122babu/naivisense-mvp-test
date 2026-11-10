import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/center_head/providers/parent_enrollment_provider.dart';
import 'package:naivisense/features/center_head/providers/therapist_enrollment_provider.dart';

class EnrollmentApi implements ApiService {
  int calls = 0;
  int patchCalls = 0;
  @override
  Future<Response<T>> patch<T>(String path, {dynamic data}) async {
    patchCalls++;
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
    );
  }

  bool failUpload = false;
  final uploads = <FormData>[];
  @override
  Future<Response<T>> postForm<T>(String path, FormData data) async {
    uploads.add(data);
    if (failUpload) throw Exception("Synthetic network failure");
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
    );
  }

  @override
  Future<Response<T>> post<T>(String path, {dynamic data}) async {
    calls++;
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 201,
      data:
          <String, dynamic>{
                '_id': 'created-account',
                if (data['password'] == null)
                  'invite_url':
                      'https://app.example/#/accept-invite?token=synthetic',
              }
              as T,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('failed documents retry without reapplying the saved profile', () async {
    final api = EnrollmentApi()..failUpload = true;
    final container = ProviderContainer(
      overrides: [apiServiceProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(therapistEnrollmentProvider.notifier);
    final file = XFile.fromData(
      Uint8List.fromList('%PDF-1.7'.codeUnits),
      name: 'degree.pdf',
    );
    expect(
      await notifier.update(
        id: 'therapist',
        data: {'name': 'Edited'},
        degreeCert: file,
      ),
      isFalse,
    );
    expect(api.patchCalls, 1);
    expect(container.read(therapistEnrollmentProvider).pendingDocumentTypes, [
      'degree',
    ]);
    expect(
      container.read(therapistEnrollmentProvider).error,
      contains('Profile saved'),
    );
    expect(await notifier.retryDocuments(id: 'other-profile'), isFalse);
    expect(api.uploads.length, 1);
    api.failUpload = false;
    expect(await notifier.retryDocuments(id: 'therapist'), isTrue);
    expect(api.patchCalls, 1);
    expect(api.uploads.length, 2);
    notifier.beginForm('another-therapist');
    expect(await notifier.retryDocuments(id: 'therapist'), isFalse);
    expect(api.uploads.length, 2);
  });

  test(
    'therapist enrollment accepts the flat API response and keeps the invitation',
    () async {
      final api = EnrollmentApi();
      final container = ProviderContainer(
        overrides: [apiServiceProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      final result = await container
          .read(therapistEnrollmentProvider.notifier)
          .submit(data: {'name': 'Invited'});
      expect(result, isTrue);
      expect(
        container.read(therapistEnrollmentProvider).inviteUrl,
        contains('/#/accept-invite?token='),
      );
      expect(api.calls, 1);
    },
  );
  test(
    'failed therapist document does not report an already-created account as failed',
    () async {
      final api = EnrollmentApi();
      api.failUpload = true;
      final container = ProviderContainer(
        overrides: [apiServiceProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      final result = await container
          .read(therapistEnrollmentProvider.notifier)
          .submit(
            data: {'name': 'Invited'},
            degreeCert: XFile.fromData(
              Uint8List.fromList('%PDF-1.7'.codeUnits),
              name: 'degree.pdf',
            ),
          );
      expect(result, isTrue);
      final state = container.read(therapistEnrollmentProvider);
      expect(state.success, isTrue);
      expect(state.loading, isFalse);
      expect(state.inviteUrl, isNotNull);
      expect(
        state.error,
        contains('Account created, but a document upload failed'),
      );
      expect(api.calls, 1);
    },
  );
  test('invalid file is rejected before creating the therapist', () async {
    final api = EnrollmentApi();
    final container = ProviderContainer(
      overrides: [apiServiceProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
    final result = await container
        .read(therapistEnrollmentProvider.notifier)
        .submit(
          data: {'name': 'Invited'},
          degreeCert: XFile.fromData(
            Uint8List.fromList('not a PDF'.codeUnits),
            name: 'degree.pdf',
          ),
        );
    expect(result, isFalse);
    expect(api.calls, 0);
    expect(
      container.read(therapistEnrollmentProvider).error,
      contains('PDF, JPG, PNG or WebP'),
    );
  });
  test('gallery WebP with a JPEG filename is sent as WebP', () async {
    final api = EnrollmentApi();
    final container = ProviderContainer(
      overrides: [apiServiceProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
    final result = await container
        .read(therapistEnrollmentProvider.notifier)
        .submit(
          data: {'name': 'Invited'},
          profilePhoto: XFile.fromData(
            Uint8List.fromList('RIFFxxxxWEBPVP8 '.codeUnits),
            name: 'gallery.jpg',
          ),
        );
    expect(result, isTrue);
    expect(api.calls, 1);
    expect(
      api.uploads.single.files.single.value.contentType.toString(),
      'image/webp',
    );
  });
  test(
    'a later temporary-password enrollment cannot reuse a previous invitation',
    () async {
      final api = EnrollmentApi();
      final container = ProviderContainer(
        overrides: [apiServiceProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(parentEnrollmentProvider.notifier);
      expect(await notifier.submit({'name': 'Invited'}), isTrue);
      expect(container.read(parentEnrollmentProvider).inviteUrl, isNotNull);
      expect(
        await notifier.submit({
          'name': 'Temporary',
          'password': 'temporarypass123',
        }),
        isTrue,
      );
      expect(container.read(parentEnrollmentProvider).inviteUrl, isNull);
    },
  );
}
