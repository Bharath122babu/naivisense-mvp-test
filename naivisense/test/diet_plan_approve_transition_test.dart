import 'package:naivisense/data/services/error_handler_service.dart';
// Diet Plan counterpart of home_plan_approve_transition_test.dart — same
// real end-to-end verification through the actual Riverpod provider
// graph (not a static DietPlanState/approvedPlan snapshot), including
// the core fix: a lost-response retry reconciling instead of leaving
// the UI stuck showing Pending after the backend already approved.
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

class _FakeDietPlansRepository extends DietPlansRepository {
  _FakeDietPlansRepository() : super(ApiService());

  DietPlanModel? activePlan;
  bool approveShouldFail = false;
  bool simulateLostResponseOnce = false;
  int approveCallCount = 0;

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
    approveCallCount++;

    await Future.delayed(const Duration(milliseconds: 30));

    if (approveShouldFail) {
      throw const AppException('Approval failed');
    }

    if (simulateLostResponseOnce) {
      simulateLostResponseOnce = false;
      activePlan = _plan(draftId: draftId);
      throw const AppException('Connection timed out. Please try again.');
    }

    if (activePlan != null) {
      // Mirrors the real backend's ALREADY_APPROVED rejection exactly
      // (see diet-plans.service.ts::approveDietPlanDraft).
      throw const AppException('This plan has already been approved.');
    }

    activePlan = _plan(draftId: draftId);
    return activePlan!;
  }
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
  late _FakeDietPlansRepository fakeRepo;

  Future<void> pumpHarness(WidgetTester tester) async {
    fakeRepo = _FakeDietPlansRepository();

    tester.view.physicalSize = const Size(390, 1800);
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
  }

  testWidgets(
    'Real end-to-end: Generate -> Pending -> tap Approve -> loading -> Approved (Edit appears, Approve gone)',
    (tester) async {
      await pumpHarness(tester);

      expect(find.text('Generate AI Diet Plan'), findsOneWidget);

      await tester.tap(find.text('Generate AI Diet Plan'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.byType(TextField), findsNothing);

      await tester.ensureVisible(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve'));

      await tester.pump(const Duration(milliseconds: 5));
      expect(find.text('Approving...'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);

      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(fakeRepo.approveCallCount, 1);
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Approving...'), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    },
  );

  testWidgets(
    'Real end-to-end: failed Approve keeps Pending state, Approve stays, Edit never appears, error shown',
    (tester) async {
      await pumpHarness(tester);

      await tester.tap(find.text('Generate AI Diet Plan'));
      await tester.pumpAndSettle();

      fakeRepo.approveShouldFail = true;

      await tester.ensureVisible(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve'));
      // Not pumpAndSettle: the error is now shown via AppToast, which
      // stays up for a real 5 seconds before auto-dismissing — settling
      // fully here would run straight past it. A short, bounded pump is
      // enough for the fake repo's delay and the toast's entrance.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      expect(fakeRepo.approveCallCount, 1);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      // An AppToast error is shown (replaces the old ScaffoldMessenger
      // SnackBar as of the app-wide error-handling audit).
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);

      fakeRepo.approveShouldFail = false;
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();

      expect(fakeRepo.approveCallCount, 2);
      expect(find.text('Approve'), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    },
  );

  testWidgets(
    'THE core fix: a lost-response retry (backend already approved, client thinks it failed) reconciles instead of getting stuck',
    (tester) async {
      await pumpHarness(tester);

      await tester.tap(find.text('Generate AI Diet Plan'));
      await tester.pumpAndSettle();

      fakeRepo.simulateLostResponseOnce = true;

      await tester.ensureVisible(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(fakeRepo.approveCallCount, 1);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);

      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(fakeRepo.approveCallCount, 2);
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Pending Approval'), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.text('Approved'), findsOneWidget);
    },
  );

  testWidgets('A fresh load with no in-session state also resolves to the approved read-only view', (
    tester,
  ) async {
    fakeRepo = _FakeDietPlansRepository();
    fakeRepo.activePlan = _plan();

    tester.view.physicalSize = const Size(390, 1800);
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

    expect(tester.takeException(), isNull);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
  });
}
