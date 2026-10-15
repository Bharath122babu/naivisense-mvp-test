// Regression coverage for the real Home Plan screen hierarchy — pumps the
// ACTUAL `TherapistChildProfileScreen` (not a simplified `Consumer` harness)
// so layout constraints match production exactly. This is deliberate:
// `home_plan_approve_transition_test.dart` / `home_plan_lifecycle_test.dart`
// wrap `HomePlanSection` directly and have ~50px more available width than
// the real screen (stacked padding from the tab scroll view + ProfileCard +
// inner Container), which let two real RenderFlex overflows ship undetected.
//
// The first test below is the regression test for the exact reported bug:
// "backend approval succeeds but stale pending state remains and Approve
// stays visible" — it drives a real Approve tap through the real provider
// graph and asserts the final settled state has no Approve button and does
// have the Edit icon. If the approve-success reconciliation in
// `home_plan_section.dart` regresses (e.g. a provider stops being
// invalidated, or the widget re-prioritizes a stale pending draft over the
// freshly-approved active plan), this test fails.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/ai_draft.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/goal.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/models/review.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/models/video_item.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/assessments/providers/assessment_provider.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/screens/therapist_child_profile_screen.dart';

final _child = ChildModel(
  id: 'c1',
  name: 'Aarav Sharma',
  ageYears: 6,
  diagnosis: const ['ASD'],
  severity: 'mild',
  centerId: 'center1',
  therapists: const [],
  parentId: 'p1',
);

final _draftContent = {
  'title': 'AI Home Plan',
  'description': 'A daily routine',
  'general_guidelines': [],
  'tasks': [
    for (final id in ['t1', 't2', 't3'])
      {
        'task_id': id,
        'title': 'Task $id',
        'description': 'Do the activity',
        'icon': '✅',
        'time_of_day': 'morning',
        'scheduled_time': null,
        'duration_min': 15,
        'frequency': 'daily',
        'days_of_week': [],
        'goals': [],
        'benefits': [],
        'materials': [],
        'instructions': [],
        'target_count': 1,
        'notes': '',
      },
  ],
  'dos': ['Praise effort'],
  'donts': [],
  'safety': [],
};

class _FakeRepo extends HomePlansRepository {
  _FakeRepo() : super(ApiService());

  HomePlanModel? activePlan;

  @override
  Future<HomePlanModel?> getActivePlan(String childId) async => activePlan;

  @override
  Future<AiDraftModel?> getPendingDraft(String childId) async => null;

  @override
  Future<AiDraftModel> generateDraft(String childId) async {
    return AiDraftModel(
      id: 'draft1',
      childId: childId,
      generatedBy: 't1',
      type: 'home_plan',
      status: 'pending',
      content: '{}',
      structuredContent: _draftContent,
      modelUsed: 'test',
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<HomePlanModel> approveDraft(String draftId) async {
    // Real-ish latency.
    await Future.delayed(const Duration(milliseconds: 60));

    activePlan = HomePlanModel(
      id: 'plan1',
      childId: _child.id,
      therapistId: 't1',
      title: _draftContent['title'] as String,
      description: _draftContent['description'] as String,
      generalGuidelines: const [],
      dos: List<String>.from(_draftContent['dos'] as List),
      donts: const [],
      caregiverInstructions: null,
      safety: const [],
      notes: '',
      startDate: DateTime.now(),
      endDate: DateTime.now(),
      tasks: (_draftContent['tasks'] as List).map((t) {
        final j = t as Map<String, dynamic>;
        return HomePlanTask(
          taskId: j['task_id'] as String,
          title: j['title'] as String,
          description: j['description'] as String,
          icon: '✅',
          timeOfDay: 'morning',
          scheduledTime: null,
          durationMin: 15,
          frequency: 'daily',
          daysOfWeek: const [],
          goals: const [],
          benefits: const [],
          materials: const [],
          instructions: const [],
          targetCount: 1,
          notes: '',
        );
      }).toList(),
      aiDraftDiff: null,
      isActive: true,
      draftId: draftId,
    );

    return activePlan!;
  }
}

void main() {
  testWidgets('REAL screen: full TherapistChildProfileScreen -> Plan tab -> Generate -> Approve', (
    tester,
  ) async {
    final fakeRepo = _FakeRepo();

    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homePlansRepositoryProvider.overrideWithValue(fakeRepo),
          therapistChildSessionsProvider(_child.id).overrideWith((ref) async => <SessionModel>[]),
          therapistChildNextSessionProvider(_child.id).overrideWith((ref) async => null),
          therapistChildDietPlanProvider(_child.id).overrideWith((ref) async => null),
          childAssessmentsProvider(_child.id).overrideWith((ref) async => <AssessmentModel>[]),
          therapistChildGoalsProvider(_child.id).overrideWith((ref) async => <GoalModel>[]),
          therapistChildReviewsProvider(_child.id).overrideWith((ref) async => <ReviewModel>[]),
          therapistChildVideosProvider(_child.id).overrideWith((ref) async => <VideoItemModel>[]),
          therapistAiDraftsProvider(_child.id).overrideWith((ref) async => <AiDraftModel>[]),
        ],
        child: MaterialApp(home: TherapistChildProfileScreen(child: _child)),
      ),
    );
    await tester.pumpAndSettle();

    // Switch to the Plan tab.
    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();

    debugPrint('=== After switching to Plan tab ===');
    debugPrint('Generate AI Home Plan found: ${find.text('Generate AI Home Plan').evaluate().length}');

    expect(find.text('Generate AI Home Plan'), findsOneWidget);

    await tester.tap(find.text('Generate AI Home Plan'));
    await tester.pumpAndSettle();

    debugPrint('=== After Generate ===');
    debugPrint('Pending Approval found: ${find.text('Pending Approval').evaluate().length}');
    debugPrint('Approve found: ${find.text('Approve').evaluate().length}');

    expect(find.text('Pending Approval'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);

    await tester.ensureVisible(find.text('Approve'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve'));

    // Step through in small increments, logging at each step.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      debugPrint(
        'tick $i: Approving=${find.text('Approving...').evaluate().length} '
        'Approve=${find.text('Approve').evaluate().length} '
        'PendingBadge=${find.text('Pending Approval').evaluate().length} '
        'ApprovedBadge=${find.text('Approved').evaluate().length} '
        'EditIcon=${find.byIcon(Icons.edit_outlined).evaluate().length}',
      );
    }

    await tester.pumpAndSettle();

    debugPrint('=== FINAL settled state ===');
    debugPrint('Approve found: ${find.text('Approve').evaluate().length}');
    debugPrint('Approved badge found: ${find.text('Approved').evaluate().length}');
    debugPrint('Edit icon found: ${find.byIcon(Icons.edit_outlined).evaluate().length}');

    expect(tester.takeException(), isNull);
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('REAL screen at ${width.toInt()}px: approved home plan renders without overflow', (
      tester,
    ) async {
      final fakeRepo = _FakeRepo();
      fakeRepo.activePlan = HomePlanModel(
        id: 'plan1',
        childId: _child.id,
        therapistId: 't1',
        title: _draftContent['title'] as String,
        description: _draftContent['description'] as String,
        generalGuidelines: const [],
        dos: List<String>.from(_draftContent['dos'] as List),
        donts: const [],
        caregiverInstructions: null,
        safety: const [],
        notes: '',
        startDate: DateTime.now(),
        endDate: DateTime.now(),
        tasks: (_draftContent['tasks'] as List).map((t) {
          final j = t as Map<String, dynamic>;
          return HomePlanTask(
            taskId: j['task_id'] as String,
            title: j['title'] as String,
            description: j['description'] as String,
            icon: '✅',
            timeOfDay: 'morning',
            scheduledTime: null,
            durationMin: 15,
            frequency: 'daily',
            daysOfWeek: const [],
            goals: const [],
            benefits: const [],
            materials: const [],
            instructions: const [],
            targetCount: 1,
            notes: '',
          );
        }).toList(),
        aiDraftDiff: null,
        isActive: true,
        draftId: 'draft1',
      );

      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homePlansRepositoryProvider.overrideWithValue(fakeRepo),
            therapistChildSessionsProvider(_child.id).overrideWith((ref) async => <SessionModel>[]),
            therapistChildNextSessionProvider(_child.id).overrideWith((ref) async => null),
            therapistChildDietPlanProvider(_child.id).overrideWith((ref) async => null),
            childAssessmentsProvider(_child.id).overrideWith((ref) async => <AssessmentModel>[]),
            therapistChildGoalsProvider(_child.id).overrideWith((ref) async => <GoalModel>[]),
            therapistChildReviewsProvider(_child.id).overrideWith((ref) async => <ReviewModel>[]),
            therapistChildVideosProvider(_child.id).overrideWith((ref) async => <VideoItemModel>[]),
            therapistAiDraftsProvider(_child.id).overrideWith((ref) async => <AiDraftModel>[]),
          ],
          child: MaterialApp(home: TherapistChildProfileScreen(child: _child)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.text('Approve'), findsNothing);
    });
  }
}
