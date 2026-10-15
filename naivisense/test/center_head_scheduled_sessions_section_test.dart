// Coverage for the Centre Head Child Report Overview tab's "Scheduled
// Sessions" section — placed right after Care Team, approved direction
// "A: Merged List" (see the "Scheduled Sessions Redesign" mockup): a
// plain extension of Care Team's own bordered-list shape — a colored dot,
// therapy type, one dot-separated meta line (days · time · mode) — no
// icons, no elevated card, unlike the originally-reused Parent widget
// this replaced.
//
// No new backend call or model: each therapist's recurring schedule is
// already on `child.therapists[].schedule` (`SessionSchedule`), and its
// own `daysLabel`/`timeLabel` getters are reused directly.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/features/center_head/widgets/scheduled_sessions_section.dart';

ChildModel _child({required List<TherapistAssignmentModel> therapists}) {
  return ChildModel(
    id: 'c1',
    name: 'Aarav Sharma',
    ageYears: 6,
    diagnosis: const ['Speech Delay'],
    severity: 'moderate',
    centerId: 'center1',
    therapists: therapists,
    parentId: 'p1',
  );
}

Future<void> _pumpAt(WidgetTester tester, double width, ChildModel child) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ScheduledSessionsSection(child: child),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('Renders each therapist with a schedule as one dot-separated row at ${width.toInt()}px', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        width,
        _child(
          therapists: [
            TherapistAssignmentModel(
              therapistId: 't1',
              therapyType: 'Speech Therapy',
              therapistName: 'Dr. Nair',
              schedule: const SessionSchedule(
                enrollmentMode: 'offline',
                days: [1, 3, 5],
                fromTime: '4:00 PM',
                toTime: '4:45 PM',
              ),
            ),
            TherapistAssignmentModel(
              therapistId: 't2',
              therapyType: 'Occupational Therapy',
              therapistName: 'Ms. Rao',
              schedule: const SessionSchedule(
                enrollmentMode: 'online',
                days: [2, 4],
                fromTime: '11:00 AM',
                toTime: '11:45 AM',
              ),
            ),
          ],
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Speech Therapy'), findsOneWidget);
      expect(find.text('Occupational Therapy'), findsOneWidget);
      // One merged line, no separate icon chips.
      expect(find.text('Mon, Wed, Fri · 4:00 PM – 4:45 PM · Offline'), findsOneWidget);
      expect(find.text('Tue, Thu · 11:00 AM – 11:45 AM · Online'), findsOneWidget);
    });
  }

  testWidgets('No icons anywhere in the section', (tester) async {
    await _pumpAt(
      tester,
      390,
      _child(
        therapists: const [
          TherapistAssignmentModel(
            therapistId: 't1',
            therapyType: 'Speech Therapy',
            therapistName: 'Dr. Nair',
            schedule: SessionSchedule(enrollmentMode: 'offline', days: [1], fromTime: '4:00 PM', toTime: '4:45 PM'),
          ),
        ],
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('A therapist with no schedule on file is simply omitted, no crash', (tester) async {
    await _pumpAt(
      tester,
      390,
      _child(
        therapists: const [
          TherapistAssignmentModel(therapistId: 't1', therapyType: 'Speech Therapy', therapistName: 'Dr. Nair'),
        ],
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Speech Therapy'), findsNothing);
    expect(find.text('No recurring schedule set'), findsOneWidget);
  });

  testWidgets('No therapists at all shows the same clean empty state, not an error', (tester) async {
    await _pumpAt(tester, 390, _child(therapists: const []));

    expect(tester.takeException(), isNull);
    expect(find.text('No recurring schedule set'), findsOneWidget);
  });

  testWidgets('A Sunday-scheduled day renders as "Sun"', (tester) async {
    await _pumpAt(
      tester,
      390,
      _child(
        therapists: const [
          TherapistAssignmentModel(
            therapistId: 't1',
            therapyType: 'Behavioral Therapy',
            therapistName: 'Mr. Iyer',
            schedule: SessionSchedule(enrollmentMode: 'offline', days: [0], fromTime: '9:00 AM', toTime: '9:45 AM'),
          ),
        ],
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Sun'), findsOneWidget);
  });

  testWidgets('Multiple therapists with schedules do not overflow with long therapy type names', (tester) async {
    await _pumpAt(
      tester,
      360,
      _child(
        therapists: [
          TherapistAssignmentModel(
            therapistId: 't1',
            therapyType: 'A Very Long Therapy Type Name That Keeps Going',
            therapistName: 'Dr. Extremely Long Therapist Name',
            schedule: const SessionSchedule(
              enrollmentMode: 'online',
              days: [0, 1, 2, 3, 4, 5, 6],
              fromTime: '7:00 AM',
              toTime: '7:45 AM',
            ),
          ),
        ],
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
