// Coverage for the Home Plan generate → read-only pending → approve →
// read-only approved (+ Edit icon) → edit → save lifecycle. The
// therapist must never see editable fields before approval, and the
// Edit icon must never appear before approval — that's the exact bug
// this turn fixes (both `EditableHomePlan` and `EditableDietPlan`
// previously opened directly into a fully-editable form the instant a
// plan was generated, with no read-only gate at all).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/ai_draft.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/home_plan.dart';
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

HomePlanModel _plan({
  String draftId = 'draft1',
  String title = 'Home Activity Plan',
}) {
  return HomePlanModel(
    id: 'p1',
    childId: _child.id,
    therapistId: 't1',
    title: title,
    description: 'A daily routine plan',
    generalGuidelines: const [],
    dos: const ['Praise small wins'],
    donts: const ['Force eye contact'],
    caregiverInstructions: null,
    safety: const [],
    notes: '',
    startDate: DateTime(2026, 1, 1),
    endDate: DateTime(2026, 2, 1),
    tasks: [
      HomePlanTask(
        taskId: 't1',
        title: 'Sorting shapes',
        description: 'Sort blocks by shape',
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
      ),
      HomePlanTask(
        taskId: 't2',
        title: 'Story time',
        description: 'Read a picture book together',
        icon: '✅',
        timeOfDay: 'evening',
        scheduledTime: null,
        durationMin: 20,
        frequency: 'daily',
        daysOfWeek: const [],
        goals: const [],
        benefits: const [],
        materials: const [],
        instructions: const [],
        targetCount: 1,
        notes: '',
      ),
      HomePlanTask(
        taskId: 't3',
        title: 'Outdoor play',
        description: 'Free play in the yard',
        icon: '✅',
        timeOfDay: 'afternoon',
        scheduledTime: null,
        durationMin: 30,
        frequency: 'daily',
        daysOfWeek: const [],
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
    draftId: draftId,
  );
}

Future<void> _pumpAt(
  WidgetTester tester,
  double width, {
  required AsyncValue<HomePlanModel?> activePlan,
  HomePlanState generatedPlan = const HomePlanState(),
  AsyncValue<AiDraftModel?> pendingDraft = const AsyncValue.data(null),
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        therapistChildPendingHomePlanDraftProvider(
          _child.id,
        ).overrideWith((ref) async => pendingDraft.valueOrNull),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomePlanSection(
              child: _child,
              activePlan: activePlan,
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
      await _pumpAt(tester, width, activePlan: AsyncValue.data(_plan()));
      expect(tester.takeException(), isNull);
      expect(find.text('Home Activity Plan'), findsOneWidget);
    });
  }

  testWidgets(
    'Pending draft (just generated) is read-only: no Edit icon, Approve visible',
    (tester) async {
      final plan = _plan(title: 'Draft Plan');

      await _pumpAt(
        tester,
        390,
        activePlan: const AsyncValue.data(null),
        generatedPlan: HomePlanState(
          plan: plan,
          draftId: 'draft1',
          approved: false,
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      // Nothing editable — no TextField/TextFormField anywhere in the tree.
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
    },
  );

  testWidgets(
    'Approved plan is read-only: Edit icon visible, no Approve button',
    (tester) async {
      await _pumpAt(tester, 390, activePlan: AsyncValue.data(_plan()));

      expect(tester.takeException(), isNull);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.text('Approve'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    },
  );

  testWidgets('A manually created approved plan remains editable without a draftId', (
    tester,
  ) async {
    await _pumpAt(tester, 390, activePlan: AsyncValue.data(_plan(draftId: '')));

    expect(tester.takeException(), isNull);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
  });

  testWidgets(
    'Tapping Edit enters edit mode with Save/Cancel and editable fields',
    (tester) async {
      await _pumpAt(tester, 390, activePlan: AsyncValue.data(_plan()));

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Save Changes'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'Home Activity Plan'),
        findsOneWidget,
      );
      // Approve is gone from edit mode entirely — approval happens only on
      // the pending read-only view now, not from inside the editor.
      expect(find.text('Approve'), findsNothing);
    },
  );

  testWidgets(
    'Tapping Cancel from edit mode returns to the read-only approved view',
    (tester) async {
      await _pumpAt(tester, 390, activePlan: AsyncValue.data(_plan()));

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Cancel'), findsOneWidget);

      await tester.ensureVisible(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    },
  );

  testWidgets(
    'A fresh load (no in-session generate/approve) still renders the approved read-only view correctly',
    (tester) async {
      // Simulates scenario E/F: navigating back or restarting the app —
      // `generatedPlan` is whatever the default provider state is
      // (nothing ever generated this session), only `activePlan` (a real
      // backend GET) is populated.
      await _pumpAt(
        tester,
        390,
        activePlan: AsyncValue.data(_plan()),
        generatedPlan: const HomePlanState(),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.text('Approve'), findsNothing);
    },
  );

  testWidgets(
    'Empty state shows the Generate button, not a broken read-only card',
    (tester) async {
      await _pumpAt(tester, 390, activePlan: const AsyncValue.data(null));

      expect(tester.takeException(), isNull);
      expect(find.text('Generate AI Home Plan'), findsOneWidget);
      expect(find.text('No active home plan.'), findsOneWidget);
    },
  );

  testWidgets(
    'A recovered pending draft (no in-session generate) is also read-only with Approve',
    (tester) async {
      final draft = AiDraftModel(
        id: 'recovered1',
        childId: _child.id,
        generatedBy: 't1',
        type: 'home_plan',
        status: 'pending',
        content: '{}',
        structuredContent: _plan(title: 'Recovered Draft').toJson(),
        modelUsed: 'test',
        createdAt: DateTime.now(),
      );

      await _pumpAt(
        tester,
        390,
        activePlan: const AsyncValue.data(null),
        pendingDraft: AsyncValue.data(draft),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.byType(TextField), findsNothing);
    },
  );

  // ---------------------------------------------------------------------
  // Button placement — the exact thing this turn corrects: Regenerate
  // always at the TOP, Approve always at the BOTTOM (never grouped
  // together), Edit joins Regenerate at the top only once approved, and
  // Save Changes/Cancel stay at the BOTTOM while editing (with Regenerate
  // still visible at the top even then).
  // ---------------------------------------------------------------------

  testWidgets(
    'Pending: Regenerate sits above the plan content, Approve sits below it',
    (tester) async {
      await _pumpAt(
        tester,
        390,
        activePlan: const AsyncValue.data(null),
        generatedPlan: HomePlanState(
          plan: _plan(),
          draftId: 'draft1',
          approved: false,
        ),
      );

      final regenerateY = tester.getTopLeft(find.text('Regenerate')).dy;
      final tasksHeaderY = tester.getTopLeft(find.text('Home Activities')).dy;
      final approveY = tester.getTopLeft(find.text('Approve')).dy;

      expect(regenerateY, lessThan(tasksHeaderY));
      expect(approveY, greaterThan(tasksHeaderY));
    },
  );

  testWidgets(
    'Approved: Regenerate and Edit both sit above the plan content, nothing at the bottom',
    (tester) async {
      await _pumpAt(tester, 390, activePlan: AsyncValue.data(_plan()));

      final regenerateY = tester.getTopLeft(find.text('Regenerate')).dy;
      final editY = tester.getTopLeft(find.text('Edit')).dy;
      final tasksHeaderY = tester.getTopLeft(find.text('Home Activities')).dy;

      expect(regenerateY, lessThan(tasksHeaderY));
      expect(editY, lessThan(tasksHeaderY));
      expect(find.text('Approve'), findsNothing);
      expect(find.text('Save Changes'), findsNothing);
      expect(find.text('Cancel'), findsNothing);
    },
  );

  testWidgets(
    'Editing: Regenerate stays at the top (no Edit alongside it); Save Changes/Cancel sit at the bottom',
    (tester) async {
      await _pumpAt(tester, 390, activePlan: AsyncValue.data(_plan()));

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();

      final regenerateY = tester.getTopLeft(find.text('Regenerate')).dy;
      final titleFieldY = tester
          .getTopLeft(find.widgetWithText(TextField, 'Home Activity Plan'))
          .dy;

      expect(regenerateY, lessThan(titleFieldY));
      // No Edit button while already editing.
      expect(find.text('Edit'), findsNothing);

      await tester.ensureVisible(find.text('Save Changes'));
      await tester.pumpAndSettle();
      final saveY = tester.getTopLeft(find.text('Save Changes')).dy;
      final cancelY = tester.getTopLeft(find.text('Cancel')).dy;

      expect(saveY, greaterThan(titleFieldY));
      expect(cancelY, greaterThan(titleFieldY));
    },
  );

  testWidgets('Loading state renders a skeleton, not a lone spinner', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      activePlan: const AsyncValue.data(null),
      generatedPlan: const HomePlanState(loading: true),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Home Plan'), findsOneWidget);
    // No spinner — the skeleton is static placeholder bars/blocks.
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      'Loading skeleton renders without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(
          tester,
          width,
          activePlan: const AsyncValue.data(null),
          generatedPlan: const HomePlanState(loading: true),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
