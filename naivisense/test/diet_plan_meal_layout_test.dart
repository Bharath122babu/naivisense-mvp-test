// Regression coverage for the Meal editor restructuring: Basic Information
// now always uses a 2-column layout (via `ResponsiveFieldPair`), Days of
// Week lives inside the same "Basic Information" card, and Foods always
// sits full-width below both — never side-by-side with Basic Information,
// which is what squeezed everything into narrow columns before. Drives the
// real `DietPlanSection` dispatch widget into Edit mode (same harness shape
// as `diet_plan_edit_mode_dropdown_test.dart`) with two meals — one with
// several long-named foods and every day selected, one with a single food
// and few days — and checks for overflow at 390/768/1280px.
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
      // Multiple long-named foods, every day selected, raw 'alternate_days'
      // frequency (normalizes to the widest Frequency option).
      const Meal(
        mealId: 'm1',
        name: 'Balanced whole-grain breakfast with protein and fruit',
        mealTime: 'breakfast',
        scheduledTime: '08:00',
        foods: [
          Food(name: 'Whole wheat multigrain bread, lightly toasted', quantity: '2 medium slices'),
          Food(name: 'Scrambled egg with a pinch of turmeric', quantity: '1 large egg'),
          Food(name: 'Fresh seasonal fruit bowl (banana, apple, papaya)', quantity: '1 medium bowl'),
          Food(name: 'Milk', quantity: '1 glass (200 ml), lukewarm'),
        ],
        caloriesApprox: 450,
        frequency: 'alternate_days',
        daysOfWeek: [
          'Monday',
          'Tuesday',
          'Wednesday',
          'Thursday',
          'Friday',
          'Saturday',
          'Sunday',
        ],
      ),
      // Single short food, few days selected — the other end of the range.
      const Meal(
        mealId: 'm2',
        name: 'Snack',
        mealTime: 'snack',
        scheduledTime: '17:00',
        foods: [Food(name: 'Apple', quantity: '1')],
        caloriesApprox: 80,
        frequency: 'daily',
        daysOfWeek: ['Monday', 'Wednesday'],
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
      '${width.toInt()}px: Meal editor (Basic Information 2-col, Days of Week, Foods below) renders without overflow',
      (tester) async {
        final fakeRepo = _FakeDietPlansRepository()..activePlan = _plan();

        tester.view.physicalSize = Size(width, 4000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var capturedCount = 0;
        final originalOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          capturedCount++;
          debugPrint('=== CAPTURED ERROR #$capturedCount ===');
          debugPrint(details.toString());
        };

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

        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();

        FlutterError.onError = originalOnError;
        expect(capturedCount, 0);

        // Structure: 2 meals, each with its own Basic Information (2-col
        // fields + Days of Week) and Foods sections below it.
        expect(find.text('Meal'), findsNWidgets(2));
        expect(find.text('Basic Information'), findsNWidgets(2));
        expect(find.text('Days of Week'), findsNWidgets(2));
        expect(find.text('Foods'), findsNWidgets(2));
        expect(find.text('Meal Type'), findsNWidgets(2));
        expect(find.text('Frequency'), findsNWidgets(2));
        expect(find.text('Scheduled Time'), findsNWidgets(2));

        // All 5 foods across both meals are present and editable.
        expect(find.text('Food Name'), findsNWidgets(5));
        expect(find.text('Quantity'), findsNWidgets(5));
        expect(find.byIcon(Icons.delete_outline), findsWidgets);
        expect(find.text('Add Food'), findsNWidgets(2));
        expect(find.text('Add Meal'), findsOneWidget);

        expect(find.text('Save Changes'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);
      },
    );
  }

  testWidgets('Add Meal / Delete Meal / Add Food / Delete Food still work after the restructure', (
    tester,
  ) async {
    final fakeRepo = _FakeDietPlansRepository()..activePlan = _plan();

    tester.view.physicalSize = const Size(768, 4000);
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

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    expect(find.text('Meal'), findsNWidgets(2));
    expect(find.text('Food Name'), findsNWidgets(5));

    // Add Meal.
    await tester.tap(find.text('Add Meal'));
    await tester.pumpAndSettle();
    expect(find.text('Meal'), findsNWidgets(3));

    // Delete the newly added (3rd) meal.
    await tester.tap(find.byIcon(Icons.delete_outline).last);
    await tester.pumpAndSettle();
    expect(find.text('Meal'), findsNWidgets(2));

    // Add Food to the first meal.
    await tester.tap(find.text('Add Food').first);
    await tester.pumpAndSettle();
    expect(find.text('Food Name'), findsNWidgets(6));

    // Delete a food (the delete icons include the 2 meal-delete icons, so
    // the first food-delete icon is after those two).
    final deleteIcons = find.byIcon(Icons.delete_outline);
    await tester.tap(deleteIcons.at(2));
    await tester.pumpAndSettle();
    expect(find.text('Food Name'), findsNWidgets(5));

    expect(tester.takeException(), isNull);
  });
}
