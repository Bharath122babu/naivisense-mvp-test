// Regression coverage for the DropdownButtonFormField overflow reported in
// `basic_information_section.dart` (Meal Type / Frequency dropdowns
// overflowing a few pixels when their widest options — "Evening Snack",
// "Alternate Days" — didn't fit the available width, particularly inside
// `ResponsiveFieldPair`'s half-width tablet columns). Drives the real
// `DietPlanSection` dispatch widget (same harness shape as
// `diet_plan_approve_transition_test.dart`) into Edit mode and checks for
// overflow at 390/768/1280px — the fix is `isExpanded: true` on both
// dropdowns plus ellipsis-protected item text.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/diet_plan.dart';
import 'package:naivisense/data/repositories/diet_plans_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/widgets/child/diet_plan_section.dart';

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

// Deliberately the widest Meal Type / Frequency options so a regressed
// overflow reproduces reliably rather than depending on a short value.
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
      // Raw backend values: `mealTime` is just 'snack' (the widest display
      // option, "Evening Snack", is derived from the meal *name* containing
      // "evening" — see `EditableMeal.fromModel`'s `_normalizeMealType`);
      // `frequency` is 'alternate_days', which normalizes to the widest
      // Frequency option, "Alternate Days".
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
    generalGuidelines: const [],
    dos: const [],
    donts: const [],
    caregiverInstructions: null,
    safety: const [],
  );
}

class _FakeDietPlansRepository extends DietPlansRepository {
  _FakeDietPlansRepository() : super(ApiService());

  DietPlanModel? activePlan;

  @override
  Future<DietPlanModel?> getActivePlan(String childId) async => activePlan;

  @override
  Future<GeneratedDietPlan?> getPendingDraft(String childId) async => null;
}

Widget _harness() {
  return Consumer(
    builder: (context, ref, _) {
      final approvedPlan = ref.watch(therapistChildDietPlanProvider(_child.id));
      final generatedPlan = ref.watch(dietPlanProvider(_child.id));

      return DietPlanSection(
        child: _child,
        approvedPlan: approvedPlan,
        generatedPlan: generatedPlan,
      );
    },
  );
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      '${width.toInt()}px: Diet Plan Edit mode dropdowns (Meal Type, Frequency) render without overflow',
      (tester) async {
        final fakeRepo = _FakeDietPlansRepository()..activePlan = _plan();

        tester.view.physicalSize = Size(width, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [dietPlansRepositoryProvider.overrideWithValue(fakeRepo)],
            child: MaterialApp(
              home: Scaffold(body: SingleChildScrollView(child: _harness())),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Approved'), findsOneWidget);
        expect(find.text('Edit'), findsOneWidget);

        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Meal Type'), findsOneWidget);
        expect(find.text('Frequency'), findsOneWidget);
        expect(find.textContaining('Evening Snack'), findsWidgets);
        expect(find.textContaining('Alternate Days'), findsWidgets);
        expect(find.text('Save Changes'), findsOneWidget);
      },
    );
  }
}
