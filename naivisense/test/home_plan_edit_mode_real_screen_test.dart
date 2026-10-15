// Home Plan counterpart of diet_plan_edit_mode_real_screen_test.dart — see
// that file's header for why these tests pump the REAL
// `TherapistChildProfileScreen` and enter Edit mode through it. Checks the
// same class of bug (unprotected Text in a Row) across Home Plan's editor:
// the Time of Day / Frequency dropdowns (`editable_task_card.dart`,
// defensively hardened with `isExpanded: true` alongside Diet Plan's fix),
// the caregiver instructions / tasks headers, and long guideline content.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/ai_draft.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/diet_plan.dart' hide CaregiverInstructions;
import 'package:naivisense/data/models/goal.dart';
import 'package:naivisense/data/models/home_plan.dart';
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

HomePlanModel _plan() {
  return HomePlanModel(
    id: 'plan1',
    childId: _child.id,
    therapistId: 't1',
    title: 'AI Home Plan',
    description: 'A daily routine to build independence and communication.',
    generalGuidelines: const [
      HomePlanGuideline(
        category: 'Communication',
        title: 'Use visual cues',
        description: 'Pair spoken instructions with visual supports throughout the day.',
      ),
    ],
    dos: const ['Praise effort, not just results'],
    donts: const ['Do not raise your voice'],
    caregiverInstructions: const CaregiverInstructions(
      communication: ['Use short, simple sentences'],
      rewardSystem: ['Offer a favorite activity as a reward'],
      routineSupport: ['Keep the daily schedule visible and consistent'],
      observationPoints: ['Watch for signs of sensory overload'],
    ),
    safety: const ['Keep small objects out of reach'],
    notes: '',
    startDate: DateTime.now(),
    endDate: DateTime.now(),
    tasks: [
      HomePlanTask(
        taskId: 't1',
        title: 'Morning greeting routine',
        description: 'Practice greeting family members each morning.',
        icon: '👋',
        timeOfDay: 'morning',
        scheduledTime: null,
        durationMin: 15,
        frequency: 'weekly',
        daysOfWeek: const ['monday', 'wednesday', 'friday'],
        goals: const ['Improve social initiation'],
        benefits: const ['Builds confidence'],
        materials: const [],
        instructions: const ['Model the greeting first', 'Prompt if needed'],
        targetCount: 1,
        notes: '',
      ),
    ],
    aiDraftDiff: null,
    isActive: true,
    draftId: 'draft1',
  );
}

class _FakeHomePlansRepository extends HomePlansRepository {
  _FakeHomePlansRepository() : super(ApiService());

  HomePlanModel? activePlan;

  @override
  Future<HomePlanModel?> getActivePlan(String childId) async => activePlan;

  @override
  Future<AiDraftModel?> getPendingDraft(String childId) async => null;
}

class _NoDietPlanRepository extends DietPlansRepository {
  _NoDietPlanRepository() : super(ApiService());

  @override
  Future<DietPlanModel?> getActivePlan(String childId) async => null;

  @override
  Future<GeneratedDietPlan?> getPendingDraft(String childId) async => null;
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      'REAL screen at ${width.toInt()}px: Home Plan Edit mode renders without overflow',
      (tester) async {
        final fakeHomeRepo = _FakeHomePlansRepository()..activePlan = _plan();

        tester.view.physicalSize = Size(width, 3400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              homePlansRepositoryProvider.overrideWithValue(fakeHomeRepo),
              dietPlansRepositoryProvider.overrideWithValue(_NoDietPlanRepository()),
              therapistChildSessionsProvider(_child.id).overrideWith((ref) async => <SessionModel>[]),
              therapistChildNextSessionProvider(_child.id).overrideWith((ref) async => null),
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
          debugPrint('=== CAPTURED ERROR #$capturedCount ===');
          debugPrint(details.toString());
        };

        await tester.tap(find.text('Plan'));
        await tester.pumpAndSettle();

        expect(find.text('Approved'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.edit_outlined));
        await tester.pumpAndSettle();

        FlutterError.onError = originalOnError;

        expect(capturedCount, 0);
        expect(find.text('Time of Day'), findsOneWidget);
        expect(find.text('Frequency'), findsOneWidget);
        expect(find.text('Save Changes'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);
      },
    );
  }
}
