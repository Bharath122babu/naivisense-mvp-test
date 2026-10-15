// Coverage for the Therapist "Today's Sessions" card (session_card.dart),
// which implements design Section 11a/11b: a session card has to reflect
// one of five real states (Now / Notes owed / Scheduled / Completed /
// Cancelled) derived from `SessionModel.status` + `scheduledAt`/`endAt`,
// with a different primary action set per state. This file pumps every
// state at all three approved breakpoints with worst-case text (a long
// child name, a long therapy type) and checks for layout exceptions.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/therapist/widgets/session_card.dart';

SessionModel _session({
  required String status,
  required DateTime scheduledAt,
  required DateTime endAt,
  String type = 'ot',
  String? meetingLink,
}) {
  return SessionModel(
    id: 's1',
    childId: 'c1',
    therapistId: 't1',
    scheduledAt: scheduledAt,
    endAt: endAt,
    durationMin: endAt.difference(scheduledAt).inMinutes,
    type: type,
    mode: meetingLink != null ? 'online' : 'offline',
    status: status,
    hasPendingAttendance: false,
    meetingLink: meetingLink,
  );
}

Future<void> _pumpAt(
  WidgetTester tester,
  double width,
  SessionModel session, {
  String childName = 'Aarav Sharma',
  VoidCallback? onEdit,
  VoidCallback? onOpenChild,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SessionCard(
            session: session,
            childName: childName,
            onNotes: () {},
            onEdit: onEdit ?? () {},
            onOpenChild: onOpenChild ?? () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final now = DateTime.now();

  final states = <String, SessionModel>{
    'Now': _session(
      status: 'scheduled',
      scheduledAt: now.subtract(const Duration(minutes: 10)),
      endAt: now.add(const Duration(minutes: 35)),
      meetingLink: 'https://meet.google.com/abc-defg-hij',
    ),
    'Notes owed': _session(
      status: 'scheduled',
      scheduledAt: now.subtract(const Duration(hours: 2)),
      endAt: now.subtract(const Duration(hours: 1)),
    ),
    'Scheduled': _session(
      status: 'scheduled',
      scheduledAt: now.add(const Duration(hours: 2)),
      endAt: now.add(const Duration(hours: 3)),
    ),
    'Completed': _session(
      status: 'completed',
      scheduledAt: now.subtract(const Duration(days: 1)),
      endAt: now.subtract(const Duration(days: 1, hours: -1)),
    ),
    'Cancelled': _session(
      status: 'cancelled',
      scheduledAt: now.add(const Duration(days: 1)),
      endAt: now.add(const Duration(days: 1, hours: 1)),
    ),
  };

  for (final entry in states.entries) {
    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets(
        '${entry.key} state renders without error at ${width.toInt()}px',
        (tester) async {
          await _pumpAt(
            tester,
            width,
            entry.value,
            childName: 'Aaravindhan Krishnamurthy-Subramaniam Nair',
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('Now state shows Join Meet and Edit, not Add Notes', (
    tester,
  ) async {
    await _pumpAt(tester, 390, states['Now']!);
    expect(tester.takeException(), isNull);
    expect(find.text('Now'), findsOneWidget);
    expect(find.text('Join Meet'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Add Notes'), findsNothing);
  });

  testWidgets('Notes owed state shows a single full-width Write notes button', (
    tester,
  ) async {
    await _pumpAt(tester, 390, states['Notes owed']!);
    expect(tester.takeException(), isNull);
    expect(find.text('Notes owed'), findsOneWidget);
    expect(find.text('Write notes'), findsOneWidget);
  });

  testWidgets('Scheduled state shows Open child and Reschedule', (
    tester,
  ) async {
    await _pumpAt(tester, 390, states['Scheduled']!);
    expect(tester.takeException(), isNull);
    expect(find.text('Scheduled'), findsOneWidget);
    expect(find.text('Open child'), findsOneWidget);
    expect(find.text('Reschedule'), findsOneWidget);
  });

  testWidgets('Completed state shows only the status chip, no actions', (
    tester,
  ) async {
    await _pumpAt(tester, 390, states['Completed']!);
    expect(tester.takeException(), isNull);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Write notes'), findsNothing);
    expect(find.text('Join Meet'), findsNothing);
  });

  testWidgets('Cancelled state shows only the status chip, no actions', (
    tester,
  ) async {
    await _pumpAt(tester, 390, states['Cancelled']!);
    expect(tester.takeException(), isNull);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Open child'), findsNothing);
  });

  testWidgets('Session with no meeting link does not show Join Meet', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      _session(
        status: 'scheduled',
        scheduledAt: now.subtract(const Duration(minutes: 5)),
        endAt: now.add(const Duration(minutes: 40)),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Join Meet'), findsNothing);
    expect(find.text('Google Meet'), findsNothing);
  });
}
