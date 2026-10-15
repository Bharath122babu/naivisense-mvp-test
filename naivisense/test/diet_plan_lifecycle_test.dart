// Diet Plan counterpart of home_plan_lifecycle_test.dart — same
// generate → read-only pending → approve → read-only approved (+ Edit
// icon) → edit → save lifecycle, same "must never be directly editable
// before approval" requirement.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/diet_plan.dart';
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

DietPlanModel _plan({String draftId = 'draft1', String title = 'Weekly Diet Chart'}) {
  return DietPlanModel(
    id: 'dp1',
    childId: _child.id,
    draftId: draftId,
    therapistId: 't1',
    startDate: DateTime(2026, 1, 1),
    endDate: DateTime(2026, 1, 8),
    isActive: true,
    title: title,
    timezone: 'Asia/Kolkata',
    description: 'Balanced meals for the week',
    meals: [
      const Meal(
        mealId: 'm1',
        name: 'Oatmeal bowl',
        mealTime: 'breakfast',
        scheduledTime: '08:00',
        description: 'Warm oatmeal with fruit',
        foods: [Food(name: 'Oats', quantity: '1 cup')],
        instructions: 'Serve warm',
        caloriesApprox: 250,
        frequency: 'daily',
        daysOfWeek: [],
      ),
      const Meal(
        mealId: 'm2',
        name: 'Grilled chicken',
        mealTime: 'lunch',
        scheduledTime: '13:00',
        description: 'Chicken with rice',
        foods: [Food(name: 'Chicken', quantity: '100g')],
        instructions: 'No spice',
        caloriesApprox: 400,
        frequency: 'daily',
        daysOfWeek: [],
      ),
      const Meal(
        mealId: 'm3',
        name: 'Fruit salad',
        mealTime: 'snack',
        scheduledTime: '17:00',
        description: 'Mixed seasonal fruit',
        foods: [Food(name: 'Apple')],
        instructions: null,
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

Future<void> _pumpAt(
  WidgetTester tester,
  double width, {
  required AsyncValue<DietPlanModel?> approvedPlan,
  DietPlanState generatedPlan = const DietPlanState(),
  AsyncValue<GeneratedDietPlan?> pendingDraft = const AsyncValue.data(null),
}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        therapistChildPendingDietPlanDraftProvider(
          _child.id,
        ).overrideWith((ref) async => pendingDraft.valueOrNull),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DietPlanSection(
              child: _child,
              approvedPlan: approvedPlan,
              generatedPlan: generatedPlan,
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
    testWidgets('Approved plan renders without error at ${width.toInt()}px', (
      tester,
    ) async {
      await _pumpAt(tester, width, approvedPlan: AsyncValue.data(_plan()));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Existing generated (pending) plan is read-only: no Edit icon, Approve visible', (
    tester,
  ) async {
    final plan = _plan(title: 'Draft Diet Plan');

    await _pumpAt(
      tester,
      390,
      approvedPlan: const AsyncValue.data(null),
      generatedPlan: DietPlanState(
        plan: GeneratedDietPlan(draftId: 'draft1', plan: plan),
        approved: false,
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Pending Approval'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('Edit icon is absent before approval, present after', (tester) async {
    // Before approval — no in-session draft, no approved plan yet either
    // (nothing to show but the empty state — Edit is never possible here).
    await _pumpAt(tester, 390, approvedPlan: const AsyncValue.data(null));
    expect(find.byIcon(Icons.edit_outlined), findsNothing);

    // After approval — an approved plan is now active.
    await _pumpAt(tester, 390, approvedPlan: AsyncValue.data(_plan()));
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
  });

  testWidgets('Edit mode works: tapping Edit shows Save/Cancel and editable meal fields', (
    tester,
  ) async {
    await _pumpAt(tester, 390, approvedPlan: AsyncValue.data(_plan()));

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Save Changes'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.byType(TextField), findsWidgets);
    expect(find.text('Approve'), findsNothing);
  });

  testWidgets('Cancel from edit mode returns to the read-only approved view', (
    tester,
  ) async {
    await _pumpAt(tester, 390, approvedPlan: AsyncValue.data(_plan()));

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('A recovered pending draft (no in-session generate) is read-only with Approve', (
    tester,
  ) async {
    final draft = GeneratedDietPlan(
      draftId: 'recovered1',
      plan: _plan(title: 'Recovered Diet Draft'),
    );

    await _pumpAt(
      tester,
      390,
      approvedPlan: const AsyncValue.data(null),
      pendingDraft: AsyncValue.data(draft),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Pending Approval'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
  });

  testWidgets('Empty state shows the Generate button', (tester) async {
    await _pumpAt(tester, 390, approvedPlan: const AsyncValue.data(null));

    expect(tester.takeException(), isNull);
    expect(find.text('Generate AI Diet Plan'), findsOneWidget);
    expect(find.text('No approved diet plan.'), findsOneWidget);
  });

  testWidgets('Caregiver Instructions section renders when the plan has one', (
    tester,
  ) async {
    final plan = DietPlanModel(
      id: 'dp2',
      childId: _child.id,
      draftId: 'draft2',
      therapistId: 't1',
      startDate: DateTime(2026, 1, 1),
      endDate: DateTime(2026, 1, 8),
      isActive: true,
      title: 'Plan with caregiver notes',
      meals: _plan().meals,
      generalGuidelines: const [],
      dos: const [],
      donts: const [],
      caregiverInstructions: const CaregiverInstructions(
        communication: ['Use short sentences'],
        rewardSystem: ['Sticker chart'],
        routineSupport: ['Same seat every meal'],
        observationPoints: ['Watch for food refusal'],
      ),
      safety: const [],
    );

    await _pumpAt(tester, 390, approvedPlan: AsyncValue.data(plan));

    expect(tester.takeException(), isNull);
    expect(find.text('Caregiver Instructions'), findsOneWidget);
  });

  testWidgets('Edit mode includes a title field — previously missing entirely', (
    tester,
  ) async {
    await _pumpAt(tester, 390, approvedPlan: AsyncValue.data(_plan()));

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(TextField, 'Weekly Diet Chart'), findsOneWidget);
  });

  // ---------------------------------------------------------------------
  // Button placement — same requirement as Home Plan: Regenerate always
  // at the TOP, Approve always at the BOTTOM, Edit joins Regenerate at
  // the top only once approved, Save Changes/Cancel stay at the BOTTOM
  // while editing (Regenerate still visible at the top even then).
  // ---------------------------------------------------------------------

  testWidgets('Pending: Regenerate sits above the plan content, Approve sits below it', (
    tester,
  ) async {
    final plan = _plan(title: 'Pending Diet Plan');

    await _pumpAt(
      tester,
      390,
      approvedPlan: const AsyncValue.data(null),
      generatedPlan: DietPlanState(
        plan: GeneratedDietPlan(draftId: 'draft1', plan: plan),
        approved: false,
      ),
    );

    final regenerateY = tester.getTopLeft(find.text('Regenerate')).dy;
    final mealsHeaderY = tester.getTopLeft(find.text('Daily Meal Plan')).dy;
    final approveY = tester.getTopLeft(find.text('Approve')).dy;

    expect(regenerateY, lessThan(mealsHeaderY));
    expect(approveY, greaterThan(mealsHeaderY));
  });

  testWidgets('Approved: Regenerate and Edit both sit above the plan content, nothing at the bottom', (
    tester,
  ) async {
    await _pumpAt(tester, 390, approvedPlan: AsyncValue.data(_plan()));

    final regenerateY = tester.getTopLeft(find.text('Regenerate')).dy;
    final editY = tester.getTopLeft(find.text('Edit')).dy;
    final mealsHeaderY = tester.getTopLeft(find.text('Daily Meal Plan')).dy;

    expect(regenerateY, lessThan(mealsHeaderY));
    expect(editY, lessThan(mealsHeaderY));
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Save Changes'), findsNothing);
    expect(find.text('Cancel'), findsNothing);
  });

  testWidgets('Editing: Regenerate stays at the top (no Edit alongside it); Save Changes/Cancel sit at the bottom', (
    tester,
  ) async {
    await _pumpAt(tester, 390, approvedPlan: AsyncValue.data(_plan()));

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    final regenerateY = tester.getTopLeft(find.text('Regenerate')).dy;
    final titleFieldY =
        tester.getTopLeft(find.widgetWithText(TextField, 'Weekly Diet Chart')).dy;

    expect(regenerateY, lessThan(titleFieldY));
    expect(find.text('Edit'), findsNothing);

    await tester.ensureVisible(find.text('Save Changes'));
    await tester.pumpAndSettle();
    final saveY = tester.getTopLeft(find.text('Save Changes')).dy;
    final cancelY = tester.getTopLeft(find.text('Cancel')).dy;

    expect(saveY, greaterThan(titleFieldY));
    expect(cancelY, greaterThan(titleFieldY));
  });

  testWidgets('Loading state renders a skeleton, not a lone spinner', (tester) async {
    await _pumpAt(
      tester,
      390,
      approvedPlan: const AsyncValue.data(null),
      generatedPlan: const DietPlanState(loading: true),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Diet Chart'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('Loading skeleton renders without error at ${width.toInt()}px', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        width,
        approvedPlan: const AsyncValue.data(null),
        generatedPlan: const DietPlanState(loading: true),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
