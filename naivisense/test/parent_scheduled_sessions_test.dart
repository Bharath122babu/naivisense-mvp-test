// Recurring schedules are independent of appointment history.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:naivisense/data/models/scheduled_session_model.dart';
import 'package:naivisense/data/repositories/sessions_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/parent/widget/scheduled_sessions.dart';
import 'api_error_handling_test.dart' as support;

final _sessions = [
  const ScheduledSessionModel(
    therapyType: 'Occupational Therapy and Sensory Integration',
    days: [1, 2, 3, 4, 5],
    fromTime: '10:00 AM',
    toTime: '11:00 AM',
    hasPendingAttendance: false,
    enrollmentMode: 'online',
  ),
  const ScheduledSessionModel(
    therapyType: 'Speech Therapy',
    days: [6],
    fromTime: '2:00 PM',
    toTime: '2:45 PM',
    hasPendingAttendance: false,
    enrollmentMode: 'offline',
  ),
];

Future<void> _pumpAt(
  WidgetTester tester,
  double width,
  AsyncValue<List<ScheduledSessionModel>> scheduledSession,
) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ScheduledSessions(scheduledSession: scheduledSession),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test(
    'repository loads recurring slots and labels Sunday correctly',
    () async {
      final adapter = support.Adapter((request) {
        expect(request.path, '/parent/child/child-id/schedule');
        return support.jsonBody([
          {
            'therapyType': 'speech',
            'days': [0, 3],
            'fromTime': '10:00',
            'toTime': '10:45',
            'enrollmentMode': 'offline',
          },
        ], 200);
      });
      final repository = SessionsRepository(
        ApiService(client: support.client(adapter)),
      );
      final slots = await repository.getScheduledSession(childId: 'child-id');
      expect(slots.single.daysLabel, 'Sun, Wed');
      expect(slots.single.timeLabel, '10:00 - 10:45');
    },
  );
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      'ScheduledSessions renders sessions without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width, AsyncValue.data(_sessions));
        expect(tester.takeException(), isNull);
        expect(
          find.text('Occupational Therapy and Sensory Integration'),
          findsOneWidget,
        );
        expect(find.text('Online'), findsOneWidget);
        expect(find.text('Offline'), findsOneWidget);
      },
    );
  }

  testWidgets('ScheduledSessions shows a clean empty state, not an error', (
    tester,
  ) async {
    await _pumpAt(tester, 390, const AsyncValue.data([]));
    expect(tester.takeException(), isNull);
    expect(find.text('No recurring schedule set'), findsOneWidget);
    expect(find.text('Unable to load scheduled sessions'), findsNothing);
  });

  testWidgets('ScheduledSessions shows an error state on failure', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      AsyncValue.error('network error', StackTrace.empty),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Unable to load scheduled sessions'), findsOneWidget);
  });
  testWidgets(
    'Recurring schedules display the therapy name instead of API codes',
    (tester) async {
      await _pumpAt(
        tester,
        390,
        const AsyncValue.data([
          ScheduledSessionModel(
            therapyType: 'sensory_integration',
            days: [1],
            fromTime: '10:00',
            toTime: '10:45',
            hasPendingAttendance: false,
            enrollmentMode: 'offline',
          ),
        ]),
      );
      expect(find.text('Sensory Integration'), findsOneWidget);
      expect(find.text('sensory_integration'), findsNothing);
    },
  );
}
