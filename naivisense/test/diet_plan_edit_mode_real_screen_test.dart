// Regression coverage for the Diet Plan EDIT-mode form at real screen
// widths — specifically the DropdownButtonFormField overflow reported in
// `basic_information_section.dart` (Meal Type / Frequency dropdowns
// overflowing by a few pixels when their widest options, "Morning Snack" /
// "Evening Snack" / "Alternate Days", didn't fit the available width).
// Pumps the real `TherapistChildProfileScreen`, taps into an already
// approved plan's Edit mode, and checks for overflow across the whole
// edit form (meals/dropdowns, guidelines, dos/don'ts, caregiver, safety,
// Save/Cancel) at each breakpoint — not just the two dropdowns — so any
// other overflow in the edit form would also be caught here.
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

// Raw backend values: `mealTime` is just 'snack' (the widest display
// option, "Evening Snack", is derived from the meal *name* containing
// "evening" — see `EditableMeal.fromModel`'s `_normalizeMealType`);
// `frequency` is 'alternate_days', which normalizes to the widest
// Frequency option, "Alternate Days" — so a regressed overflow would
// reproduce reliably rather than depend on a short value happening to fit.
DietPlanModel _plan() {
  return DietPlanModel(
    id: 'dp1',
    childId: _child.id,
    draftId: 'draft1',
    therapistId: 't1',
    startDate: DateTime.now(),
    endDate: DateTime.now(),
    isActive: true,
    title: 'AI Diet Plan',
    timezone: 'Asia/Kolkata',
    meals: [
      const Meal(
        mealId: 'm1',
        name: 'Evening Snack — fruit bowl',
        mealTime: 'snack',
        scheduledTime: '08:00',
        foods: [Food(name: 'Oats', quantity: '1 cup')],
        caloriesApprox: 250,
        frequency: 'alternate_days',
        daysOfWeek: [],
      ),
    ],
    generalGuidelines: const [
      Guideline(
        category: 'Nutrition',
        title: 'Balanced meals',
        description: 'Ensure every meal has protein, carbs, and vegetables.',
      ),
    ],
    dos: const [
      Guideline(category: 'Feeding', title: 'Do', description: 'Encourage independent eating'),
    ],
    donts: const [
      Guideline(category: 'Feeding', title: "Don't", description: 'Do not force feed'),
    ],
    caregiverInstructions: const CaregiverInstructions(
      communication: ['Use simple, clear language during meals'],
      rewardSystem: ['Praise trying new foods'],
      routineSupport: ['Keep mealtimes consistent'],
      observationPoints: ['Watch for chewing difficulty'],
    ),
    safety: const [
      Guideline(
        category: 'Safety',
        title: 'Choking risk',
        description: 'Cut food into small pieces to prevent choking',
      ),
    ],
  );
}

class _FakeRepo extends DietPlansRepository {
  _FakeRepo() : super(ApiService());

  DietPlanModel? activePlan;

  @override
  Future<DietPlanModel?> getActivePlan(String childId) async => activePlan;

  @override
  Future<GeneratedDietPlan?> getPendingDraft(String childId) async => null;
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      'REAL screen at ${width.toInt()}px: Diet Plan Edit mode (dropdowns + full form) renders without overflow',
      (tester) async {
        final fakeRepo = _FakeRepo()..activePlan = _plan();

        tester.view.physicalSize = Size(width, 3400);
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

        var capturedCount = 0;
        final originalOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          capturedCount++;
          debugPrint('=== CAPTURED ERROR #$capturedCount (stringified immediately) ===');
          debugPrint(details.toString());
        };

        await tester.tap(find.text('Plan'));
        await tester.pumpAndSettle();

        debugPrint('=== after Plan tab, before Edit tap: $capturedCount captured ===');

        expect(find.text('Approved'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.edit_outlined));
        await tester.pumpAndSettle();

        debugPrint('=== after Edit tap: $capturedCount captured ===');

        FlutterError.onError = originalOnError;

        final exception = tester.takeException();
        expect(capturedCount, 0);
        expect(exception, isNull);
        expect(find.text('Meal Type'), findsOneWidget);
        expect(find.text('Frequency'), findsOneWidget);
        expect(find.text('Evening Snack'), findsOneWidget);
        expect(find.text('Alternate Days'), findsOneWidget);
        expect(find.text('Save Changes'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);
      },
    );
  }
}
