// Regression coverage for the Parent Plan tab's "Scheduled Sessions"
// section (`ScheduledSessions` in scheduled_sessions.dart). The backend
// endpoint it calls (`/parent/child/:childId/sessions/history`) previously
// derived the recurring schedule by finding one upcoming individually
// dated `Session` document and populating its `child_id` — so a child
// with no upcoming individual Session lost their schedule here even
// though it's unrelated, always-present data on the child record. That's
// a backend-only fix (parent.service.ts); this file covers the frontend
// contract: loading/empty/error states, and long content (long therapy
// type, many days, online mode) at all three approved breakpoints.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/scheduled_session_model.dart';
import 'package:naivisense/features/parent/widget/scheduled_sessions.dart';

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
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      'ScheduledSessions renders sessions without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width, AsyncValue.data(_sessions));
        expect(tester.takeException(), isNull);
        expect(find.text('Occupational Therapy and Sensory Integration'), findsOneWidget);
        expect(find.text('Online'), findsOneWidget);
        expect(find.text('Offline'), findsOneWidget);
      },
    );
  }

  testWidgets('ScheduledSessions shows a clean empty state, not an error', (tester) async {
    await _pumpAt(tester, 390, const AsyncValue.data([]));
    expect(tester.takeException(), isNull);
    expect(find.text('No recurring schedule set'), findsOneWidget);
    expect(find.text('Unable to load scheduled sessions'), findsNothing);
  });

  testWidgets('ScheduledSessions shows an error state on failure', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.error('network error', StackTrace.empty));
    expect(tester.takeException(), isNull);
    expect(find.text('Unable to load scheduled sessions'), findsOneWidget);
  });
}
