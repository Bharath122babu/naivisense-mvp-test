// Diet Plan counterpart of home_plan_real_screen_test.dart — see that
// file's header comment for why these tests pump the REAL
// `TherapistChildProfileScreen` instead of a simplified harness (it's how
// two real RenderFlex overflows in `_InfoPill`/the date-range Row were
// caught, and it's the regression test for "backend approval succeeds but
// stale pending state remains and Approve stays visible").
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/ai_draft.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/diet_plan.dart';
import 'package:naivisense/data/models/goal.dart';
import 'package:naivisense/data/models/review.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/models/video_item.dart';
import 'package:naivisense/data/repositories/diet_plans_repository.dart';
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

DietPlanModel _plan({String draftId = 'draft1'}) {
  return DietPlanModel(
    id: 'dp1',
    childId: _child.id,
    draftId: draftId,
    therapistId: 't1',
    startDate: DateTime.now(),
    endDate: DateTime.now(),
    isActive: true,
    title: 'AI Diet Plan',
    timezone: 'Asia/Kolkata',
    meals: [
      const Meal(
        mealId: 'm1',
        name: 'Oatmeal bowl',
        mealTime: 'breakfast',
        scheduledTime: '08:00',
        foods: [Food(name: 'Oats', quantity: '1 cup')],
        caloriesApprox: 250,
        frequency: 'daily',
        daysOfWeek: [],
      ),
      const Meal(
        mealId: 'm2',
        name: 'Grilled chicken',
        mealTime: 'lunch',
        scheduledTime: '13:00',
        foods: [Food(name: 'Chicken', quantity: '100g')],
        caloriesApprox: 400,
        frequency: 'daily',
        daysOfWeek: [],
      ),
      const Meal(
        mealId: 'm3',
        name: 'Fruit salad',
        mealTime: 'snack',
        scheduledTime: '17:00',
        foods: [Food(name: 'Apple')],
        caloriesApprox: 120,
        frequency: 'daily',
        daysOfWeek: [],
      ),
    ],
    generalGuidelines: const [],
    dos: const [],
    donts: const [],
    caregiverInstructions: null,
    safety: const [],
  );
}

class _FakeRepo extends DietPlansRepository {
  _FakeRepo() : super(ApiService());

  DietPlanModel? activePlan;

  @override
  Future<DietPlanModel?> getActivePlan(String childId) async => activePlan;

  @override
  Future<GeneratedDietPlan?> getPendingDraft(String childId) async => null;

  @override
  Future<GeneratedDietPlan> generatePlan({required String childId}) async {
    return GeneratedDietPlan(draftId: 'draft1', plan: _plan());
  }

  @override
  Future<DietPlanModel> approvePlan({required String draftId}) async {
    await Future.delayed(const Duration(milliseconds: 60));
    activePlan = _plan(draftId: draftId);
    return activePlan!;
  }
}

void main() {
  testWidgets('REAL screen: full TherapistChildProfileScreen -> Plan tab -> Diet Generate -> Approve', (
    tester,
  ) async {
    final fakeRepo = _FakeRepo();

    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dietPlansRepositoryProvider.overrideWithValue(fakeRepo),
          therapistChildSessionsProvider(_child.id).overrideWith((ref) async => <SessionModel>[]),
          therapistChildNextSessionProvider(_child.id).overrideWith((ref) async => null),
          therapistChildPlanProvider(_child.id).overrideWith((ref) async => null),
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

    expect(find.text('Generate AI Diet Plan'), findsOneWidget);

    await tester.tap(find.text('Generate AI Diet Plan'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Pending Approval'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);

    await tester.ensureVisible(find.text('Approve'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve'));

    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();

    debugPrint('=== FINAL settled state (Diet) ===');
    debugPrint('Approve found: ${find.text('Approve').evaluate().length}');
    debugPrint('Approved badge found: ${find.text('Approved').evaluate().length}');
    debugPrint('Edit icon found: ${find.byIcon(Icons.edit_outlined).evaluate().length}');

    expect(tester.takeException(), isNull);
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('REAL screen at ${width.toInt()}px: approved diet plan renders without overflow', (
      tester,
    ) async {
      final fakeRepo = _FakeRepo();
      fakeRepo.activePlan = _plan();

      tester.view.physicalSize = Size(width, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dietPlansRepositoryProvider.overrideWithValue(fakeRepo),
            therapistChildSessionsProvider(_child.id).overrideWith((ref) async => <SessionModel>[]),
            therapistChildNextSessionProvider(_child.id).overrideWith((ref) async => null),
            therapistChildPlanProvider(_child.id).overrideWith((ref) async => null),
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
    });
  }
}
