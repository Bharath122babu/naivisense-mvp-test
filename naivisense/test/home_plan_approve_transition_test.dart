import 'package:naivisense/data/services/error_handler_service.dart';
// Drives the REAL Generate → Pending → Approve → Approved transition
// through the actual Riverpod provider graph (homePlanProvider +
// therapistChildPlanProvider watched by an ancestor and passed down via
// constructor params, exactly like TherapistPlanTab/
// TherapistChildProfileScreen do) — not a static HomePlanState/activePlan
// snapshot per test case, which is what every other test in this suite
// uses. Only the HTTP layer (HomePlansRepository) is faked; every bit of
// state propagation, invalidation, and rebuild logic in
// HomePlanNotifier/HomePlanSection runs for real. This is the only way
// to actually catch (or rule out) an async/race bug in the
// approve-success transition, as opposed to just testing that each
// state's UI looks right in isolation.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/ai_draft.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/widgets/child/home_plan_section.dart';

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

class _FakeHomePlansRepository extends HomePlansRepository {
  _FakeHomePlansRepository() : super(ApiService());

  HomePlanModel? activePlan;
  bool approveShouldFail = false;
  int approveCallCount = 0;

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

  /// Simulates a request that actually SUCCEEDS on the backend but whose
  /// response never reaches the client (timeout/dropped connection) —
  /// the real-world scenario behind this turn's actual bug. The very
  /// next `approveDraft` call (the therapist's retry) then behaves like
  /// the real backend does for an already-processed draft.
  bool simulateLostResponseOnce = false;

  HomePlanModel _buildApprovedPlan(String draftId) {
    return HomePlanModel(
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
  }

  @override
  Future<HomePlanModel> approveDraft(String draftId) async {
    approveCallCount++;

    // A small artificial delay — without it, this fake resolves within
    // the same microtask/frame `tester.pump()` processes, making the
    // intermediate "Approving..." state impossible to observe (a test
    // artifact, not a reflection of real network latency).
    await Future.delayed(const Duration(milliseconds: 30));

    if (approveShouldFail) {
      throw const AppException('Approval failed');
    }

    if (simulateLostResponseOnce) {
      simulateLostResponseOnce = false;
      // The backend really does persist this — activePlan is set — but
      // the client never sees a successful response.
      activePlan = _buildApprovedPlan(draftId);
      throw const AppException('Connection timed out. Please try again.');
    }

    if (activePlan != null) {
      // Mirrors the real backend's ALREADY_APPROVED rejection exactly
      // (see home-plans.service.ts::approveHomePlanDraft).
      throw const AppException('This plan has already been approved.');
    }

    activePlan = _buildApprovedPlan(draftId);
    return activePlan!;
  }
}

/// Mirrors TherapistPlanTab's real wiring: an ancestor watches the
/// providers and passes the results down as constructor params — the
/// same indirection the real app has between HomePlanSection and its
/// screen-level ancestor.
Widget _harness(String childId) {
  return Consumer(
    builder: (context, ref, _) {
      final activePlan = ref.watch(therapistChildPlanProvider(childId));
      final generatedPlan = ref.watch(homePlanProvider(_child.id));

      return HomePlanSection(
        child: _child,
        activePlan: activePlan,
        generatedPlan: generatedPlan,
      );
    },
  );
}

void main() {
  late _FakeHomePlansRepository fakeRepo;

  Future<void> pumpHarness(WidgetTester tester) async {
    fakeRepo = _FakeHomePlansRepository();

    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [homePlansRepositoryProvider.overrideWithValue(fakeRepo)],
        child: MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: _harness(_child.id))),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Real end-to-end: Generate -> Pending -> tap Approve -> loading -> Approved (Edit appears, Approve gone)',
    (tester) async {
      await pumpHarness(tester);

      // Empty state.
      expect(find.text('Generate AI Home Plan'), findsOneWidget);

      await tester.tap(find.text('Generate AI Home Plan'));
      await tester.pumpAndSettle();

      // Pending, read-only.
      expect(tester.takeException(), isNull);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.byType(TextField), findsNothing);

      await tester.ensureVisible(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve'));

      // Intermediate: mid-flight, before the fake network call resolves
      // (it has an artificial 30ms delay) — Approve must show a loading
      // state and be disabled, and must NOT have already flipped to
      // Approved.
      await tester.pump(const Duration(milliseconds: 5));
      expect(find.text('Approving...'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);

      // Let the fake network call resolve and every triggered
      // provider invalidation/refetch settle.
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(fakeRepo.approveCallCount, 1);
      // The exact bug this turn is about: Approve must be gone and Edit
      // must be visible, reliably, after a real successful approval —
      // not just "eventually maybe".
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

      await tester.tap(find.text('Generate AI Home Plan'));
      await tester.pumpAndSettle();

      fakeRepo.approveShouldFail = true;

      await tester.ensureVisible(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve'));
      // Not pumpAndSettle: the error is now shown via AppToast, which
      // stays up for a real 5 seconds before auto-dismissing — settling
      // fully here would run straight past it. A short, bounded pump is
      // enough for the fake repo's 30ms delay and the toast's entrance.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      expect(fakeRepo.approveCallCount, 1);
      // Still pending — the failure must not be treated as success.
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      // An AppToast error is shown (replaces the old ScaffoldMessenger
      // SnackBar as of the app-wide error-handling audit).
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);

      // Retry is possible: the button isn't left permanently disabled.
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

      await tester.tap(find.text('Generate AI Home Plan'));
      await tester.pumpAndSettle();

      // First tap: the backend actually persists the approval, but the
      // client never receives the response (simulated timeout).
      fakeRepo.simulateLostResponseOnce = true;

      await tester.ensureVisible(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(fakeRepo.approveCallCount, 1);
      // The client still (correctly, from its own point of view) shows
      // Pending — it never received confirmation.
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);

      // Therapist retries — hits the real backend's ALREADY_APPROVED
      // rejection. Before this turn's fix, the dispatch would show a
      // generic failure and stay stuck on the stale in-memory pending
      // draft forever, regardless of the backend's actual state.
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(fakeRepo.approveCallCount, 2);
      // Reconciled to the real (already-approved) backend state.
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Pending Approval'), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.text('Approved'), findsOneWidget);
    },
  );

  testWidgets('A fresh load with no in-session state also resolves to the approved read-only view', (
    tester,
  ) async {
    // Simulates the exact concern in the task: "a fresh load still
    // recognizes the plan as approved" — the fake repo already has an
    // active plan (as if approved in a previous session), and this pump
    // never calls generate()/approve() at all in this session.
    fakeRepo = _FakeHomePlansRepository();
    fakeRepo.activePlan = HomePlanModel(
      id: 'plan1',
      childId: _child.id,
      therapistId: 't1',
      title: 'Existing Approved Plan',
      description: '',
      generalGuidelines: const [],
      dos: const [],
      donts: const [],
      caregiverInstructions: null,
      safety: const [],
      notes: '',
      startDate: DateTime.now(),
      endDate: DateTime.now(),
      tasks: const [],
      aiDraftDiff: null,
      isActive: true,
      draftId: 'draft1',
    );

    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [homePlansRepositoryProvider.overrideWithValue(fakeRepo)],
        child: MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: _harness(_child.id))),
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
