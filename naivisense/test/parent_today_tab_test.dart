// Regression coverage for the Today tab's "no truncation, no overflow"
// polish pass: SessionCard's therapist name, TaskCard's description, and
// the Home Plan card's title/description all used to be clipped with
// maxLines + TextOverflow.ellipsis. This pumps the real `ChildDetailTodayTab`
// with deliberately long content for every one of those fields at all three
// approved breakpoints, so a future regression that reintroduces truncation
// (or an overflow from removing it carelessly) fails loudly here instead of
// only showing up as a "..." or a yellow-black stripe in a real device.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/alert.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/parent/widget/child_detail_today_tab.dart';
import 'package:naivisense/features/parent/providers/parent_provider.dart';

const _longTherapistName =
    'Dr. Anjali Venkataraman-Subramaniam, Senior Speech and Language Therapist';

const _longPlanTitle =
    'Home Activity Plan for Attention, Communication, and Fine Motor '
    'Skills Development';

const _longPlanDescription =
    'This home plan focuses on improving attention, communication, and '
    'fine motor skills through structured, short, and success-based '
    'activities, emphasizing heavy-work movement before seated tasks and '
    'consistent use of predictable routines to support the child\'s '
    'ongoing development at home and in daily caregiving.';

const _longTaskTitle = 'Heavy Work: Animal Walks, Pushing, and Pulling Games';

const _longTaskDescription =
    'Engage in 15-20 minutes of heavy-work movement activities such as '
    'animal walks, pushing a laundry basket, and pulling a small wagon '
    'to calm hyperactivity and prime the nervous system for focus before '
    'any seated learning task begins.';

final _child = ChildModel(
  id: 'c1',
  name: 'Aarav',
  ageYears: 5,
  diagnosis: const ['ASD'],
  severity: 'moderate',
  centerId: 'center1',
  therapists: const [
    TherapistAssignmentModel(
      therapistId: 't1',
      therapyType: 'speech',
      therapistName: _longTherapistName,
    ),
  ],
  parentId: 'parent1',
);

final _session = SessionModel(
  id: 's1',
  childId: 'c1',
  therapistId: 't1',
  scheduledAt: DateTime.now().subtract(const Duration(hours: 2)),
  endAt: DateTime.now().subtract(const Duration(hours: 1)),
  durationMin: 45,
  type: 'speech',
  mode: 'online',
  status: 'scheduled',
  hasPendingAttendance: true,
  meetingLink: 'https://meet.google.com/abc-defg-hij',
);

final _plan = HomePlanModel(
  id: 'p1',
  childId: 'c1',
  therapistId: 't1',
  title: _longPlanTitle,
  description: _longPlanDescription,
  generalGuidelines: const [],
  dos: const [],
  donts: const [],
  caregiverInstructions: null,
  safety: const [],
  notes: '',
  startDate: DateTime.now().subtract(const Duration(days: 1)),
  endDate: DateTime.now().add(const Duration(days: 1)),
  tasks: [
    HomePlanTask(
      taskId: 't1',
      title: _longTaskTitle,
      description: _longTaskDescription,
      icon: '🏃',
      timeOfDay: 'morning',
      scheduledTime: null,
      durationMin: 20,
      frequency: 'daily',
      daysOfWeek: const [
        'monday',
        'tuesday',
        'wednesday',
        'thursday',
        'friday',
        'saturday',
        'sunday',
      ],
      goals: const [],
      benefits: const [],
      materials: const [],
      instructions: const [],
      targetCount: 1,
      notes: '',
    ),
  ],
  aiDraftDiff: null,
  isActive: true,
);

Future<void> _pumpAt(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        parentTodayClockProvider.overrideWith(
          (ref) => Stream.value(DateTime(2026, 10, 5)),
        ),
        parentTaskLogsProvider('c1').overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ChildDetailTodayTab(
              child: _child,
              pendingAttendance: AsyncValue.data([_session]),
              upcomingSessions: const AsyncValue.data([]),
              alerts: const AsyncValue<List<AlertModel>>.data([]),
              plan: AsyncValue.data(_plan),
            ),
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
      'ChildDetailTodayTab renders long content without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width);
        expect(tester.takeException(), isNull);

        // The long therapist name, task title/description, and plan title
        // must be present verbatim — no ellipsis-truncated substring.
        expect(find.textContaining(_longTherapistName), findsOneWidget);
        expect(find.textContaining(_longTaskTitle), findsOneWidget);
        expect(find.textContaining(_longTaskDescription), findsOneWidget);
        expect(find.textContaining(_longPlanTitle), findsOneWidget);
      },
    );
  }
}
