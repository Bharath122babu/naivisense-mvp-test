import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:naivisense/core/constants/app_constants.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/models/recurrence_outcome.dart';
import 'package:naivisense/data/repositories/sessions_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/parent/providers/attendance_provider.dart';
import 'package:naivisense/features/center_head/widgets/step4_availability.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'api_error_handling_test.dart' as support;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const version = '2026-11-03T12:34:56.123456+00:00';
  setUp(() {
    SharedPreferences.setMockInitialValues({AppConstants.keyUserId: 'parent'});
    FlutterSecureStorage.setMockInitialValues({
      AppConstants.keyAccessToken: 'synthetic',
    });
  });

  test('last-read versions retain microseconds and offset spelling', () {
    expect(ChildModel.fromJson({'updated_at': version}).editVersion, version);
    expect(SessionModel.fromJson({'updated_at': version}).editVersion, version);
    expect(ChildModel.fromJson({}).editVersion, isNull);
  });

  test(
    'committed notes preserve blocked booking through repository and provider',
    () async {
      final api = ApiService(
        client: support.client(
          support.Adapter((request) {
            expect(request.path, '/session-notes/session/notes');
            expect(request.data['expected_edit_version'], version);
            return support.jsonBody({
              'data': {
                '_id': 'session',
                'status': 'completed',
                'updated_at': version,
              },
              'recurrence': {
                'status': 'attention_required',
                'assignments': [
                  {'status': 'blocked', 'code': 'AVAILABILITY_NOT_CONFIGURED'},
                ],
              },
            }, 200);
          }),
        ),
      );
      final container = ProviderContainer(
        overrides: [
          sessionsRepositoryProvider.overrideWithValue(SessionsRepository(api)),
        ],
      );
      addTearDown(container.dispose);
      await container.read(sessionNotesProvider.notifier).submit('session', {
        'expected_edit_version': version,
        'notes': 'Synthetic care note',
      });
      final state = container.read(sessionNotesProvider);
      expect(state.success, isTrue);
      expect(state.error, isNull);
      expect(state.recurrenceWarning, contains('saved'));
      expect(state.recurrenceWarning, contains('AVAILABILITY_NOT_CONFIGURED'));
    },
  );

  test(
    'routine off differs from missing availability and malformed disposition',
    () {
      expect(
        RecurrenceOutcome.fromJson({
          'status': 'ready',
          'assignments': [],
        })!.warning,
        isNull,
      );
      expect(
        RecurrenceOutcome.fromJson({
          'status': 'disabled',
          'assignments': [],
        })!.warning,
        contains('disabled'),
      );
      expect(RecurrenceOutcome.fromJson({})!.warning, contains('needs review'));
    },
  );

  test(
    'online check-in succeeds without invoking a location plugin or sending GPS',
    () async {
      var posts = 0;
      final api = ApiService(
        client: support.client(
          support.Adapter((request) {
            posts++;
            expect(request.path, '/attendance/parent-checkin');
            expect(request.data.containsKey('location'), isFalse);
            return support.jsonBody({
              '_id': 'attendance',
              'child_id': 'child',
              'session_id': 'session',
              'date': '2026-11-04T10:00:00Z',
              'source': 'online',
            }, 200);
          }),
        ),
      );
      final container = ProviderContainer(
        overrides: [apiServiceProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      expect(
        await container
            .read(attendanceProvider.notifier)
            .markAttendance('child', 'session', mode: 'online'),
        isTrue,
      );
      expect(posts, 1);
    },
  );

  test('editing day/time retains an existing online availability mode', () {
    const slot = TherapistSlotDraft(
      day: 1,
      mode: 'online',
      fromTime: TimeOfDay(hour: 9, minute: 0),
      toTime: TimeOfDay(hour: 10, minute: 0),
    );
    final edited = slot.copyWith(
      day: 2,
      toTime: const TimeOfDay(hour: 11, minute: 0),
    );
    expect(edited.mode, 'online');
    expect(edited.day, 2);
  });

  test(
    'late check-in response cannot restore success after account reset',
    () async {
      final sent = Completer<void>();
      final release = Completer<void>();
      final api = ApiService(
        client: support.client(
          support.Adapter((request) async {
            sent.complete();
            await release.future;
            return support.jsonBody({'_id': 'attendance'}, 200);
          }),
        ),
      );
      final container = ProviderContainer(
        overrides: [apiServiceProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(attendanceProvider.notifier);
      final pending = notifier.markAttendance(
        'child',
        'session',
        mode: 'online',
      );
      await sent.future;
      notifier.reset();
      release.complete();
      expect(await pending, isFalse);
      expect(container.read(attendanceProvider).success, isFalse);
      expect(container.read(attendanceProvider).loadingSessionId, isNull);
    },
  );
}
