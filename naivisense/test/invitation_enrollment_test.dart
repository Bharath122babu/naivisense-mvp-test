import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/center_head/providers/parent_enrollment_provider.dart';
import 'package:naivisense/features/center_head/providers/therapist_enrollment_provider.dart';

class EnrollmentApi implements ApiService {
  int calls = 0;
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
      final container = ProviderContainer(
        overrides: [apiServiceProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      final result = await container
          .read(therapistEnrollmentProvider.notifier)
          .submit(
            data: {'name': 'Invited'},
            degreeCert: XFile('/missing-synthetic-document.jpg'),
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
