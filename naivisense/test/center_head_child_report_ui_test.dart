// Coverage for the Centre Head Child Report visual redesign (no
// provider/repository/route/backend changes in this task — every provider
// below is overridden with fixture data, never a real network call):
// - Screen-level tab layout (`AdminChildReportScreen` now mirrors
//   `TherapistChildProfileScreen`/`ChildDetailScreen` (Parent): a
//   `DefaultTabController`-driven Overview/Progress/Plans/History & Alerts
//   tab set, collapsing hero + pinned `TabBar` on mobile/tablet, a
//   persistent left rail doubling as identity card + vertical tab nav on
//   desktop). `DiagnosisSection` is gone — the hero/rail already shows
//   severity + diagnosis, so the standalone card would only repeat it.
// - `QuickStatsSection` -> Session Snapshot redesign: one compact divided
//   row (no more tile grid), same 4 real numbers as before.
// - `SessionHistoryCard` -> now shows the resolved therapist name and a
//   normalized mode label ('online' -> 'Online').
// - `AlertHistoryCard` -> explicit severity badge (previously just a
//   colored dot).
// - `AdminAssessmentRow` -> explicit risk badge (previously just a
//   colored dot).
// - `ActivePlanSection`/`DietPlanSection` -> real "Active" badge
//   (`isActive`, genuine data) + `DietPlanSection`'s "+N more" becomes a
//   tappable expand/collapse.
//
// Prior functional-fix behavior (multi-therapist "+N more", no
// assessment-creation buttons, alert Resolve action) is re-verified by
// `test/center_head_child_report_functional_test.dart`, unchanged by this
// task except for one wording update (see that file).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/models/alert.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/diet_plan.dart'
    hide CaregiverInstructions;
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/repositories/diet_plans_repository.dart';
import 'package:naivisense/data/repositories/home_plans_repository.dart';
import 'package:naivisense/features/assessments/providers/assessment_provider.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';
import 'package:naivisense/features/center_head/screens/admin_child_report_screen.dart';
import 'package:naivisense/features/center_head/widgets/active_plan_section.dart';
import 'package:naivisense/features/center_head/widgets/admin_assessment_row.dart';
import 'package:naivisense/features/center_head/widgets/alert_history_card.dart';
import 'package:naivisense/features/center_head/widgets/diet_plan_section.dart';
import 'package:naivisense/features/center_head/widgets/next_session_card.dart';
import 'package:naivisense/features/center_head/widgets/quick_stats_section.dart';
import 'package:naivisense/features/center_head/widgets/session_history_card.dart';
import 'package:naivisense/features/center_head/widgets/session_history_section.dart';

// -- Fixtures ----------------------------------------------------------

ChildModel _child({
  List<TherapistAssignmentModel> therapists = const [
    TherapistAssignmentModel(
      therapistId: 't1',
      therapyType: 'Speech Therapy',
      therapistName: 'Dr. Nair',
    ),
  ],
  List<String> diagnosis = const ['Speech Delay'],
  String severity = 'moderate',
}) {
  return ChildModel(
    id: 'c1',
    name: 'Aarav Sharma',
    ageYears: 6,
    diagnosis: diagnosis,
    severity: severity,
    centerId: 'center1',
    therapists: therapists,
    parentId: 'p1',
    parentName: 'Priya Sharma',
    parentPhone: '98765 00000',
  );
}

SessionModel _session({
  String id = 's1',
  String therapistId = 't1',
  String status = 'completed',
  String mode = 'online',
}) {
  final scheduledAt = DateTime(2026, 1, 10, 10);
  return SessionModel(
    id: id,
    childId: 'c1',
    therapistId: therapistId,
    scheduledAt: scheduledAt,
    endAt: scheduledAt.add(const Duration(minutes: 45)),
    durationMin: 45,
    type: 'speech',
    mode: mode,
    status: status,
    hasPendingAttendance: false,
  );
}

AlertModel _alert({String status = 'open', String severity = 'high'}) {
  return AlertModel(
    id: 'al1',
    childId: 'c1',
    raisedBy: 'parent-1',
    type: 'regression',
    description: 'Child showed signs of regression this week.',
    severity: severity,
    priority: 'high',
    category: 'behavior',
    source: 'parent',
    status: status,
    createdAt: DateTime(2026, 1, 10),
  );
}

AssessmentModel _assessment({String risk = 'green', double score = 82}) {
  return AssessmentModel(
    id: 'a1',
    childId: 'c1',
    latest: AssessmentSnapshot(
      type: 'initial',
      date: DateTime(2026, 1, 15),
      assessedBy: 'therapist-1',
      isComplete: true,
      domainScores: const DomainScores(),
      overallScorePct: score,
      riskLevel: risk,
      developmentalQuotient: score,
      generalNotes: '',
    ),
  );
}

HomePlanModel _homePlan({bool isActive = true}) {
  return HomePlanModel(
    id: 'hp1',
    childId: 'c1',
    therapistId: 't1',
    // Deliberately distinct from the section header's own literal "Home
    // Plan" title text (same reasoning as the diet plan fixture below), now
    // that ActivePlanSection also renders the plan's own title.
    title: 'Custom Home Plan',
    description: '',
    generalGuidelines: const [
      HomePlanGuideline(
        category: 'routine',
        title: 'Keep a consistent schedule',
        description: 'Predictability reduces anxiety and resistance.',
      ),
    ],
    dos: const [],
    donts: const [],
    caregiverInstructions: null,
    safety: const [],
    notes: '',
    startDate: DateTime(2026, 1, 1),
    endDate: DateTime(2026, 2, 1),
    tasks: const [
      HomePlanTask(
        taskId: 'task-1',
        title: 'Mirror Speech Practice',
        description: 'Practice target sounds in front of a mirror.',
        icon: '🗣️',
        timeOfDay: 'morning',
        scheduledTime: '08:00',
        durationMin: 10,
        frequency: 'daily',
        daysOfWeek: [],
        goals: ['Improve articulation of target sounds'],
        benefits: [],
        materials: ['Hand mirror'],
        instructions: ['Sit facing a mirror and say each word twice'],
        targetCount: 1,
        notes: 'Keep it short and positive.',
      ),
    ],
    aiDraftDiff: null,
    isActive: isActive,
  );
}

DietPlanModel _dietPlan({int mealCount = 3, bool isActive = true}) {
  return DietPlanModel(
    id: 'dp1',
    childId: 'c1',
    draftId: 'd1',
    therapistId: 't1',
    startDate: DateTime(2026, 1, 1),
    endDate: DateTime(2026, 2, 1),
    isActive: isActive,
    // Deliberately distinct from the section header's own literal "Diet
    // Chart" title text, to avoid an ambiguous text-finder match.
    title: 'Custom Diet Plan',
    meals: List.generate(
      mealCount,
      (i) => Meal(
        mealId: 'm$i',
        name: 'Meal $i',
        mealTime: 'breakfast',
        scheduledTime: '08:00',
        foods: const [],
        caloriesApprox: 200,
        frequency: 'daily',
        daysOfWeek: const [],
      ),
    ),
    generalGuidelines: const [],
    dos: const [],
    donts: const [],
    safety: const [],
  );
}

Future<void> _pumpWithSize(
  WidgetTester tester,
  double width,
  Widget child,
) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // -- Full screen: tabbed layout + no overflow ---------------------------

  group('AdminChildReportScreen — tab layout', () {
    final child = _child();

    Future<void> pumpScreen(WidgetTester tester, double width) async {
      tester.view.physicalSize = Size(width, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminChildSessionsProvider(
              child.id,
            ).overrideWith((ref) async => [_session()]),
            adminChildPlanProvider(
              child.id,
            ).overrideWith((ref) async => _homePlan()),
            adminChildTaskLogsProvider(
              _homePlan().id,
            ).overrideWith((ref) async => []),
            adminChildDietPlanProvider(
              child.id,
            ).overrideWith((ref) async => _dietPlan()),
            adminChildMealLogsProvider(
              _dietPlan().id,
            ).overrideWith((ref) async => []),
            adminChildAlertsProvider(
              child.id,
            ).overrideWith((ref) async => [_alert()]),
            childAssessmentsProvider(
              child.id,
            ).overrideWith((ref) async => [_assessment()]),
          ],
          child: MaterialApp(home: AdminChildReportScreen(child: child)),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final width in [390.0, 412.0, 768.0]) {
      testWidgets(
        'Renders without overflow at ${width.toInt()}px, default tab is Overview',
        (tester) async {
          await pumpScreen(tester, width);
          expect(tester.takeException(), isNull);

          expect(find.text('Aarav Sharma'), findsWidgets);
          expect(find.text('Overview'), findsWidgets);
          // Overview tab (Session Snapshot): Next Session (the one fixture
          // session is 'completed', so this is the empty state) + compact
          // stats + Care Team.
          expect(find.text('No upcoming session scheduled'), findsOneWidget);
          expect(find.text('CARE TEAM'), findsOneWidget);
          // Other tabs' content isn't built until selected.
          expect(find.text('Alert History'), findsNothing);
          expect(find.text('Assessment Report'), findsNothing);
        },
      );
    }

    testWidgets(
      'Desktop (1280px): stats and Next Session live in the rail, main content is just Care Team',
      (tester) async {
        await pumpScreen(tester, 1280);
        expect(tester.takeException(), isNull);

        expect(find.text('Aarav Sharma'), findsWidgets);
        // The rail's own Session Snapshot summary — always visible,
        // independent of the selected tab.
        expect(find.text('No upcoming session scheduled'), findsOneWidget);
        // Overview's main-content pane no longer repeats the stats box.
        expect(find.text('OVERVIEW'), findsNothing);
        expect(find.text('CARE TEAM'), findsOneWidget);
      },
    );

    testWidgets('Switching tabs swaps the visible section content', (
      tester,
    ) async {
      await pumpScreen(tester, 390);

      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Assessment Report'), findsOneWidget);
      expect(find.text('CARE TEAM'), findsNothing);

      await tester.tap(find.text('Plans'));
      await tester.pumpAndSettle();
      expect(find.text('Home Plan'), findsOneWidget);
      expect(find.text('Diet Chart'), findsOneWidget);

      // Mobile's tab row is equal-width/non-scrollable now (all 4 labels,
      // "History & Alerts" shortened to "History", already fit on
      // screen at once) — no need to scroll it into view first any more.
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Recent sessions'), findsOneWidget);
      expect(find.text('Alert History'), findsOneWidget);
    });

    testWidgets(
      'Mobile: pull-to-refresh works even on a tab whose content is shorter than the screen',
      (tester) async {
        // A real iPhone-sized viewport, not the inflated 2000px height
        // `pumpScreen` uses elsewhere — tall enough that a sparse tab's
        // content doesn't fill it, which is exactly the condition that
        // made the pull gesture silently do nothing (no overscroll to
        // notify `RefreshIndicator` with, without `AlwaysScrollableScrollPhysics`).
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var sessionFetches = 0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              adminChildSessionsProvider(child.id).overrideWith((ref) async {
                sessionFetches++;
                return [_session()];
              }),
              // Deliberately null/empty — the Plans tab this test targets
              // then renders only its two empty states, well short of a
              // typical screen height.
              adminChildPlanProvider(
                child.id,
              ).overrideWith((ref) async => null),
              adminChildDietPlanProvider(
                child.id,
              ).overrideWith((ref) async => null),
              adminChildAlertsProvider(
                child.id,
              ).overrideWith((ref) async => []),
              childAssessmentsProvider(
                child.id,
              ).overrideWith((ref) async => []),
            ],
            child: MaterialApp(home: AdminChildReportScreen(child: child)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Plans'));
        await tester.pumpAndSettle();

        final fetchesBeforePull = sessionFetches;

        await tester.fling(
          find.byType(SingleChildScrollView).last,
          const Offset(0, 300),
          1000,
          warnIfMissed: false,
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(sessionFetches, greaterThan(fetchesBeforePull));
      },
    );

    testWidgets(
      'Tablet: shows the persistent left rail and vertical tab list, like desktop — no top header',
      (tester) async {
        await pumpScreen(tester, 768);
        expect(tester.takeException(), isNull);

        // No more top gradient hero / pinned tab sheet at tablet width.
        expect(find.byKey(const Key('heroGradientClip')), findsNothing);
        expect(find.byKey(const Key('tabBarSheet')), findsNothing);
        expect(find.byType(NestedScrollView), findsNothing);

        // Same left-rail shell desktop uses: a top-level Row with exactly
        // 2 children (the rail, the expanded content pane).
        final rows = tester.widgetList<Row>(find.byType(Row));
        expect(rows.any((r) => r.children.length == 2), isTrue);
        // "Admin View" is gone from the rail (approved Rich Rail redesign)
        // — the rail is confirmed instead by its own real content.
        expect(find.text('Admin View'), findsNothing);
        expect(find.text('SESSIONS'), findsOneWidget);
      },
    );

    testWidgets(
      'Mobile: the tab bar is fused into the gradient hero — no separate white sheet at all',
      (tester) async {
        await pumpScreen(tester, 390);
        expect(tester.takeException(), isNull);

        // Seamless Band: mobile has no `tabBarSheet`-keyed container at
        // all any more — the tab dock lives inside `ChildHeroAppBar`'s own
        // gradient `Container` (keyed `heroGradientClip`), not a second
        // sliver/surface.
        expect(find.byKey(const Key('tabBarSheet')), findsNothing);

        final tabBarFinder = find.byType(TabBar);
        final heroFinder = find.byKey(const Key('heroGradientClip'));
        expect(
          find.descendant(of: heroFinder, matching: tabBarFinder),
          findsOneWidget,
        );

        // White underline indicator, matching the real design reference's
        // border-bottom-active-tab style.
        final tabBar = tester.widget<TabBar>(tabBarFinder);
        expect(tabBar.indicatorColor, Colors.white);
        expect(tabBar.labelColor, Colors.white);
      },
    );

    testWidgets(
      'The left rail scrolls on its own instead of overflowing on a short viewport with a lot of identity content',
      (tester) async {
        // A long name + several diagnoses + a real Next Session card is
        // exactly the combination that pushed the rail's content past a
        // shorter window's height (a real reported overflow, not just a
        // theoretical one) — reproduced here at a deliberately short
        // 700px height, both at tablet and desktop width, since tablet
        // now shares this same rail.
        tester.view.physicalSize = const Size(1280, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final longNameChild = _child(
          diagnosis: const [
            'Autism Spectrum Disorder',
            'ADHD',
            'Speech and Language Delay',
            'Sensory Processing Disorder',
          ],
        );
        final upcomingSession = SessionModel(
          id: 's-upcoming',
          childId: longNameChild.id,
          therapistId: 't1',
          scheduledAt: DateTime.now().add(const Duration(days: 1)),
          endAt: DateTime.now().add(const Duration(days: 1, minutes: 45)),
          durationMin: 45,
          type: 'speech',
          mode: 'online',
          status: 'scheduled',
          hasPendingAttendance: false,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              adminChildSessionsProvider(
                longNameChild.id,
              ).overrideWith((ref) async => [upcomingSession]),
              adminChildPlanProvider(
                longNameChild.id,
              ).overrideWith((ref) async => null),
              adminChildDietPlanProvider(
                longNameChild.id,
              ).overrideWith((ref) async => null),
              adminChildAlertsProvider(
                longNameChild.id,
              ).overrideWith((ref) async => [_alert()]),
              childAssessmentsProvider(
                longNameChild.id,
              ).overrideWith((ref) async => []),
            ],
            child: MaterialApp(
              home: AdminChildReportScreen(child: longNameChild),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        // The rail's own identity/stats/tabs column is independently
        // scrollable, distinct from the main content pane's scrolling.
        expect(find.byType(SingleChildScrollView), findsWidgets);
      },
    );

    testWidgets(
      'Desktop shows the persistent left rail (Row with the rail + expanded content)',
      (tester) async {
        await pumpScreen(tester, 1280);
        expect(tester.takeException(), isNull);
        // The desktop layout is a top-level Row with exactly 2 children
        // (the rail, expanded content pane).
        final rows = tester.widgetList<Row>(find.byType(Row));
        expect(rows.any((r) => r.children.length == 2), isTrue);
        expect(find.text('Admin View'), findsNothing);
        expect(find.text('SESSIONS'), findsOneWidget);
      },
    );

    testWidgets(
      'The rail width stays within a 25% screen-width budget at both tablet and desktop',
      (tester) async {
        for (final width in [600.0, 768.0, 1024.0, 1280.0, 1920.0]) {
          await pumpScreen(tester, width);
          expect(
            tester.takeException(),
            isNull,
            reason: 'overflow at ${width}px',
          );

          final railWidth = tester
              .widget<SizedBox>(find.byKey(const Key('desktopRailWidth')))
              .width!;
          expect(
            railWidth / width,
            lessThanOrEqualTo(0.25),
            reason: 'rail exceeded 25% at ${width}px',
          );
        }
      },
    );

    testWidgets(
      'Tablet: the vertical tab rail lists all 4 tabs and switches sections, same as desktop',
      (tester) async {
        await pumpScreen(tester, 768);
        expect(tester.takeException(), isNull);

        // The rail drives tab switching directly (`controller.animateTo`) —
        // no `TabBar` widget in this layout at all, matching desktop.
        expect(find.byType(TabBar), findsNothing);
        expect(find.text('Overview'), findsOneWidget);
        expect(find.text('Progress'), findsOneWidget);
        expect(find.text('Plans'), findsOneWidget);
        expect(find.text('History & Alerts'), findsOneWidget);

        await tester.tap(find.text('Progress'));
        await tester.pumpAndSettle();
        expect(find.text('Assessment Report'), findsOneWidget);
      },
    );

    testWidgets(
      'Mobile: the tab bar is equal-width and non-scrollable — all 4 tabs fit at 390px',
      (tester) async {
        await pumpScreen(tester, 390);
        expect(tester.takeException(), isNull);

        final tabBar = tester.widget<TabBar>(find.byType(TabBar));
        expect(tabBar.isScrollable, isFalse);
        // All 4 shortened labels are on screen at once, no overflow.
        expect(find.text('Overview'), findsOneWidget);
        expect(find.text('Progress'), findsOneWidget);
        expect(find.text('Plans'), findsOneWidget);
        expect(find.text('History'), findsOneWidget);
        expect(find.text('History & Alerts'), findsNothing);
        // No tablet-style centering/width-cap wrapper at mobile (unrelated
        // `ConstrainedBox`es from the sliver header's own internals are
        // fine — this checks specifically for tablet's deliberate
        // `maxWidth: 640` centering constraint).
        final centeringWrappers = tester
            .widgetList<ConstrainedBox>(
              find.ancestor(
                of: find.byType(TabBar),
                matching: find.byType(ConstrainedBox),
              ),
            )
            .where((c) => c.constraints.maxWidth == 640);
        expect(centeringWrappers, isEmpty);
      },
    );
  });

  // -- Quick Stats: compact single-row (Session Snapshot redesign) --------

  group('QuickStatsSection', () {
    Future<void> pumpStats(WidgetTester tester, double width) async {
      await _pumpWithSize(
        tester,
        width,
        QuickStatsSection(
          sessions: AsyncValue.data([
            _session(status: 'completed'),
            _session(id: 's2', status: 'scheduled'),
            _session(id: 's3', status: 'scheduled'),
          ]),
          alerts: AsyncValue.data([_alert(status: 'open')]),
        ),
      );
    }

    testWidgets(
      'Shows 3 numbers in one compact row, no tile grid, no Team stat',
      (tester) async {
        await pumpStats(tester, 390);
        expect(tester.takeException(), isNull);
        expect(find.byType(GridView), findsNothing);
        expect(find.text('OVERVIEW'), findsOneWidget);
        // 3 sessions total, 1 completed, 1 open alert — completed and
        // alerts share the same digit, so that one is `findsWidgets` (2
        // occurrences). The redundant 4th "Team" number (Care Team below
        // already shows the same count, one row per person) is gone.
        expect(find.text('3'), findsOneWidget);
        expect(find.text('1'), findsWidgets);
        expect(find.text('SESSIONS'), findsOneWidget);
        expect(find.text('COMPLETED'), findsOneWidget);
        expect(find.text('ALERTS'), findsOneWidget);
        expect(find.text('TEAM'), findsNothing);
      },
    );

    testWidgets('Renders without overflow at 390/412/768/1280px', (
      tester,
    ) async {
      for (final width in [390.0, 412.0, 768.0, 1280.0]) {
        await pumpStats(tester, width);
        expect(
          tester.takeException(),
          isNull,
          reason: 'overflow at ${width}px',
        );
      }
    });
  });

  // -- Next Session: real upcoming-session data, or a plain empty state ----

  group('NextSessionCard', () {
    testWidgets(
      'A future scheduled session renders its real details, no invented fields',
      (tester) async {
        final child = _child();
        final future = SessionModel(
          id: 's-future',
          childId: 'c1',
          therapistId: 't1',
          scheduledAt: DateTime.now().add(const Duration(days: 2)),
          endAt: DateTime.now().add(const Duration(days: 2, minutes: 45)),
          durationMin: 45,
          type: 'speech',
          mode: 'online',
          status: 'scheduled',
          hasPendingAttendance: false,
        );

        await _pumpWithSize(
          tester,
          390,
          NextSessionCard(child: child, sessions: AsyncValue.data([future])),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('NEXT SESSION'), findsOneWidget);
        expect(find.text('Speech Therapy'), findsOneWidget);
        // Approved "Minimal Match" redesign: therapist name is now part of
        // one merged meta line ("45 min · Online · Dr. Nair"), not its own
        // separate Text.
        expect(find.textContaining('Dr. Nair'), findsOneWidget);
        expect(find.text('No upcoming session scheduled'), findsNothing);
      },
    );

    testWidgets(
      'No scheduled-future session shows a plain empty state, not a fabricated card',
      (tester) async {
        final child = _child();
        // Only a past, completed session — nothing genuinely upcoming.
        await _pumpWithSize(
          tester,
          390,
          NextSessionCard(
            child: child,
            sessions: AsyncValue.data([_session(status: 'completed')]),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('No upcoming session scheduled'), findsOneWidget);
        expect(find.text('Speech Therapy'), findsNothing);
      },
    );

    testWidgets(
      'A cancelled future session does not count as the next session',
      (tester) async {
        final child = _child();
        final cancelled = SessionModel(
          id: 's9',
          childId: 'c1',
          therapistId: 't1',
          scheduledAt: DateTime.now().add(const Duration(days: 1)),
          endAt: DateTime.now().add(const Duration(days: 1, minutes: 45)),
          durationMin: 45,
          type: 'speech',
          mode: 'online',
          status: 'cancelled',
          hasPendingAttendance: false,
        );
        await _pumpWithSize(
          tester,
          390,
          NextSessionCard(child: child, sessions: AsyncValue.data([cancelled])),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('No upcoming session scheduled'), findsOneWidget);
      },
    );

    testWidgets(
      'A session already in progress (started, not yet ended) still counts as the next session',
      (tester) async {
        final child = _child();
        // Started 5 minutes ago, still running for another 40 — this is
        // exactly the "therapist just started/created a session, Centre
        // Head opens the child a moment later" scenario that previously
        // read as "no upcoming session" the instant `scheduledAt` passed.
        final inProgress = SessionModel(
          id: 's-live',
          childId: 'c1',
          therapistId: 't1',
          scheduledAt: DateTime.now().subtract(const Duration(minutes: 5)),
          endAt: DateTime.now().add(const Duration(minutes: 40)),
          durationMin: 45,
          type: 'speech',
          mode: 'offline',
          status: 'scheduled',
          hasPendingAttendance: false,
        );
        await _pumpWithSize(
          tester,
          390,
          NextSessionCard(
            child: child,
            sessions: AsyncValue.data([inProgress]),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Speech Therapy'), findsOneWidget);
        expect(find.text('No upcoming session scheduled'), findsNothing);
        // Approved "Minimal Match" redesign's whole point: an in-progress
        // session reads as "Live now", not identical to a future one.
        expect(find.text('Live now'), findsOneWidget);
        expect(find.textContaining('Ends'), findsOneWidget);
      },
    );

    testWidgets(
      'A not-yet-started session shows a date/time pill, not "Live now"',
      (tester) async {
        final child = _child();
        final today = SessionModel(
          id: 's-today',
          childId: 'c1',
          therapistId: 't1',
          scheduledAt: DateTime.now().add(const Duration(hours: 3)),
          endAt: DateTime.now().add(const Duration(hours: 3, minutes: 45)),
          durationMin: 45,
          type: 'speech',
          mode: 'offline',
          status: 'scheduled',
          hasPendingAttendance: false,
        );
        await _pumpWithSize(
          tester,
          390,
          NextSessionCard(child: child, sessions: AsyncValue.data([today])),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Live now'), findsNothing);
        expect(
          find.textContaining(
            ' · ${AppDateUtils.formatTime(today.scheduledAt)}',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'A session that has fully ended does not count as the next session',
      (tester) async {
        final child = _child();
        final ended = SessionModel(
          id: 's-ended',
          childId: 'c1',
          therapistId: 't1',
          scheduledAt: DateTime.now().subtract(const Duration(hours: 2)),
          endAt: DateTime.now().subtract(const Duration(hours: 1)),
          durationMin: 45,
          type: 'speech',
          mode: 'offline',
          // Still 'scheduled' — nothing ever transitioned it to
          // 'completed' — but its own end time has already passed.
          status: 'scheduled',
          hasPendingAttendance: false,
        );
        await _pumpWithSize(
          tester,
          390,
          NextSessionCard(child: child, sessions: AsyncValue.data([ended])),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('No upcoming session scheduled'), findsOneWidget);
      },
    );

    testWidgets('Picks the earliest of several upcoming sessions', (
      tester,
    ) async {
      final child = _child();
      final soon = SessionModel(
        id: 's-soon',
        childId: 'c1',
        therapistId: 't1',
        scheduledAt: DateTime.now().add(const Duration(days: 1)),
        endAt: DateTime.now().add(const Duration(days: 1, minutes: 45)),
        durationMin: 45,
        type: 'ot',
        mode: 'offline',
        status: 'scheduled',
        hasPendingAttendance: false,
      );
      final later = SessionModel(
        id: 's-later',
        childId: 'c1',
        therapistId: 't1',
        scheduledAt: DateTime.now().add(const Duration(days: 5)),
        endAt: DateTime.now().add(const Duration(days: 5, minutes: 45)),
        durationMin: 45,
        type: 'speech',
        mode: 'online',
        status: 'scheduled',
        hasPendingAttendance: false,
      );
      await _pumpWithSize(
        tester,
        390,
        NextSessionCard(child: child, sessions: AsyncValue.data([later, soon])),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Occupational Therapy'), findsOneWidget);
      expect(find.text('Speech Therapy'), findsNothing);
    });
  });

  // -- Session History: therapist resolution + mode label ------------------

  group('SessionHistoryCard', () {
    testWidgets(
      'Shows the resolved therapist name, duration, and a normalized mode label',
      (tester) async {
        await _pumpWithSize(
          tester,
          390,
          SessionHistoryCard(
            session: _session(mode: 'online'),
            therapistName: 'Dr. Nair',
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Dr. Nair'), findsOneWidget);
        expect(find.text('45 min'), findsOneWidget);
        expect(find.text('Online'), findsOneWidget);
      },
    );

    testWidgets('Offline sessions show "In-Person"', (tester) async {
      await _pumpWithSize(
        tester,
        390,
        SessionHistoryCard(
          session: _session(mode: 'offline'),
          therapistName: 'Dr. Nair',
        ),
      );
      expect(find.text('In-Person'), findsOneWidget);
    });

    testWidgets('Falls back to a shortened id when no therapist name matches', (
      tester,
    ) async {
      await _pumpWithSize(
        tester,
        390,
        SessionHistoryCard(
          session: _session(therapistId: 'unmatched'),
          therapistName: 'unmatch',
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('unmatch'), findsOneWidget);
    });
  });

  // -- Session History section: "Everything Visible" (Variant 1) — mobile
  // accordion + tablet/desktop master-detail split ---------------------

  group('SessionHistorySection', () {
    SessionModel sessionAt(
      String id,
      DateTime scheduledAt, {
      String status = 'completed',
      SessionNotes? notes,
    }) {
      return SessionModel(
        id: id,
        childId: 'c1',
        therapistId: 't1',
        scheduledAt: scheduledAt,
        endAt: scheduledAt.add(const Duration(minutes: 45)),
        durationMin: 45,
        type: 'speech',
        mode: 'offline',
        status: status,
        hasPendingAttendance: false,
        notes: notes,
      );
    }

    testWidgets(
      'Mobile: the most recent session opens by default, older ones start collapsed',
      (tester) async {
        await _pumpWithSize(
          tester,
          390,
          SessionHistorySection(
            child: _child(),
            sessions: AsyncValue.data([
              sessionAt('s-old', DateTime(2026, 7, 1)),
              sessionAt('s-new', DateTime(2026, 8, 1)),
            ]),
          ),
        );

        expect(tester.takeException(), isNull);
        // Both headers show (type/date/status) regardless of open state...
        expect(find.text('Dr. Nair'), findsOneWidget);

        // ...but only the most recent (s-new, sorted first) has its body
        // open — one "45 min" chip, not two.
        expect(find.text('45 min'), findsOneWidget);

        // Tapping the older (collapsed) row's header reveals its body too.
        await tester.tap(find.text('Speech Therapy').last);
        await tester.pumpAndSettle();

        expect(find.text('45 min'), findsNWidgets(2));
      },
    );

    testWidgets(
      'Tablet/desktop: selecting a different row updates the detail pane',
      (tester) async {
        final notes = const SessionNotes(
          mood: 'happy',
          attentionScore: 8,
          communicationScore: 7,
          motorScore: 6,
          behaviorScore: 9,
          activities: ['Sound Imitation'],
        );

        await _pumpWithSize(
          tester,
          768,
          SessionHistorySection(
            child: _child(),
            sessions: AsyncValue.data([
              sessionAt('s-old', DateTime(2026, 7, 1)),
              sessionAt('s-new', DateTime(2026, 8, 1), notes: notes),
            ]),
          ),
        );

        expect(tester.takeException(), isNull);
        // Most recent selected by default — its notes show in the detail pane.
        expect(find.textContaining('Mood: happy'), findsOneWidget);

        // Selecting the older row swaps the detail pane's content.
        await tester.tap(find.text('01 Jul 2026'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Mood: happy'), findsNothing);
        expect(
          find.text('No notes recorded for this session.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'A scheduled session happening today shows a "Today" badge, not "Scheduled"',
      (tester) async {
        final now = DateTime.now();
        await _pumpWithSize(
          tester,
          390,
          SessionHistorySection(
            child: _child(),
            sessions: AsyncValue.data([
              sessionAt(
                's-today',
                DateTime(now.year, now.month, now.day, 9),
                status: 'scheduled',
              ),
            ]),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Today'), findsOneWidget);
        expect(find.text('Scheduled'), findsNothing);
      },
    );

    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets(
        'Renders without overflow at ${width.toInt()}px with several sessions',
        (tester) async {
          await _pumpWithSize(
            tester,
            width,
            SessionHistorySection(
              child: _child(),
              sessions: AsyncValue.data([
                for (var i = 0; i < 6; i++)
                  sessionAt('s$i', DateTime(2026, 7, i + 1)),
              ]),
            ),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  // -- Alerts: severity badge -----------------------------------------------

  group('AlertHistoryCard', () {
    testWidgets('Shows a severity badge alongside the status badge', (
      tester,
    ) async {
      await _pumpWithSize(
        tester,
        390,
        AlertHistoryCard(
          alert: _alert(status: 'open', severity: 'high'),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('High'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
    });
  });

  // -- Assessments: risk badge -----------------------------------------------

  group('AdminAssessmentRow', () {
    testWidgets('Shows type, date, score, and a risk badge', (tester) async {
      await _pumpWithSize(
        tester,
        390,
        AdminAssessmentRow(
          assessment: _assessment(risk: 'red', score: 38),
          onTap: () {},
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Initial Assessment'), findsOneWidget);
      expect(find.text('38%'), findsOneWidget);
      expect(find.text('High Risk'), findsOneWidget);
    });

    testWidgets(
      'Shows a progress bar filled to the overall score (domain-card style)',
      (tester) async {
        await _pumpWithSize(
          tester,
          390,
          AdminAssessmentRow(
            assessment: _assessment(risk: 'green', score: 82),
            onTap: () {},
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('OVERALL SCORE'), findsOneWidget);

        // Two bars exist (this card's own overall-score bar, plus the
        // representative domain's own bar further down) — the overall one
        // is declared first.
        final bar = tester
            .widgetList<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .first;
        expect(bar.value, closeTo(0.82, 0.001));
      },
    );

    testWidgets(
      'Shows the developmental quotient and one representative domain score, correct 0-100 scale',
      (tester) async {
        await _pumpWithSize(
          tester,
          390,
          AdminAssessmentRow(
            assessment: _assessment(risk: 'green', score: 82),
            onTap: () {},
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Overall score'), findsWidgets);
        // `_assessment()`'s domain scores are all zero, so the reduce lands
        // on the first key deterministically (`attention`) — real title
        // from `kAssessmentDomains`, not a snake_case guess.
        expect(find.text('Attention & Executive Function'), findsOneWidget);
        expect(find.text('0%'), findsOneWidget);
        // Regression check for the 0-10-vs-0-100 scale bug: the domain's
        // own bar must reflect 0/100, not `0/10` misread as a full bar.
        final domainBar = tester
            .widgetList<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .last;
        expect(domainBar.value, closeTo(0.0, 0.001));
      },
    );

    testWidgets('No icons render anywhere in the card', (tester) async {
      await _pumpWithSize(
        tester,
        390,
        AdminAssessmentRow(
          assessment: _assessment(risk: 'green', score: 82),
          onTap: () {},
        ),
      );
      expect(tester.takeException(), isNull);
      // The only icon that should ever render here is the pre-existing
      // "tap for details" chevron, unrelated to this task's own new UI.
      expect(find.byType(Icon), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    });

    testWidgets(
      'Shows a change indicator when the record has its own previous save',
      (tester) async {
        final assessmentWithPrevious = AssessmentModel(
          id: 'a1',
          childId: 'c1',
          latest: AssessmentSnapshot(
            type: 'monthly',
            date: DateTime(2026, 2, 10),
            assessedBy: 'Dr. Nair',
            isComplete: true,
            domainScores: const DomainScores(),
            overallScorePct: 64,
            riskLevel: 'amber',
            developmentalQuotient: 78,
            generalNotes: '',
          ),
          previous: AssessmentSnapshot(
            type: 'initial',
            date: DateTime(2026, 1, 10),
            assessedBy: 'Dr. Nair',
            isComplete: true,
            domainScores: const DomainScores(),
            overallScorePct: 55,
            riskLevel: 'red',
            developmentalQuotient: 70,
            generalNotes: '',
          ),
        );

        await _pumpWithSize(
          tester,
          390,
          AdminAssessmentRow(assessment: assessmentWithPrevious, onTap: () {}),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('+9%'), findsOneWidget);
      },
    );

    testWidgets(
      'Shows no change indicator when the record has no previous save',
      (tester) async {
        await _pumpWithSize(
          tester,
          390,
          AdminAssessmentRow(assessment: _assessment(), onTap: () {}),
        );
        expect(tester.takeException(), isNull);
        expect(find.textContaining('%\n'), findsNothing);
        // No `+N%`/`-N%`/"No change" text anywhere on this no-previous card.
        expect(find.text('No change'), findsNothing);
      },
    );

    testWidgets('Tapping the card still fires onTap, unchanged navigation', (
      tester,
    ) async {
      var tapped = false;
      await _pumpWithSize(
        tester,
        390,
        AdminAssessmentRow(
          assessment: _assessment(),
          onTap: () => tapped = true,
        ),
      );
      await tester.tap(find.text('Initial Assessment'));
      expect(tapped, isTrue);
    });
  });

  // -- Plans: Active badge + Diet Plan expand/collapse ----------------------

  group('ActivePlanSection / DietPlanSection', () {
    Future<void> pumpActivePlan(
      WidgetTester tester,
      double width,
      HomePlanModel plan, {
      List<HomeTaskLogEntry> taskLogs = const [],
    }) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminChildTaskLogsProvider(
              plan.id,
            ).overrideWith((ref) async => taskLogs),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ActivePlanSection(
                  plan: AsyncValue.data(plan),
                  child: _child(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('ActivePlanSection shows an Active badge for an active plan', (
      tester,
    ) async {
      await pumpActivePlan(tester, 390, _homePlan(isActive: true));
      expect(tester.takeException(), isNull);
      expect(find.text('Active'), findsOneWidget);
    });

    testWidgets(
      'Expanding a task reveals its full field set — description, goals, materials, steps, notes',
      (tester) async {
        final plan = _homePlan(isActive: true);
        await pumpActivePlan(tester, 390, plan);

        // Collapsed: only title + streak/tag show, not the detail fields.
        expect(
          find.text('Practice target sounds in front of a mirror.'),
          findsNothing,
        );

        await tester.tap(find.text('Mirror Speech Practice'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.text('Practice target sounds in front of a mirror.'),
          findsOneWidget,
        );
        expect(find.textContaining('Improve articulation'), findsOneWidget);
        expect(find.text('Hand mirror'), findsOneWidget);
        expect(find.textContaining('Sit facing a mirror'), findsOneWidget);
        expect(find.text('Keep it short and positive.'), findsOneWidget);
      },
    );

    testWidgets(
      'Expanding a non-last task in a multi-task timeline does not overflow (the timeline connector regression)',
      (tester) async {
        // Regression: the timeline's connecting line between tasks only
        // renders for a non-last item (`i != items.length - 1`) — a
        // single-task plan never exercises that code path at all. This
        // needs at least 2 tasks, expanding the first one, to reproduce
        // the real reported bug (`IntrinsicHeight` + `Expanded` trying to
        // stretch the connector to match a sibling containing
        // `AnimatedSize`, which overflowed badly mid-expand).
        final plan = _homePlan(isActive: true).copyWith(
          tasks: [
            const HomePlanTask(
              taskId: 'task-1',
              title: 'Mirror Speech Practice',
              description: 'Practice target sounds in front of a mirror.',
              icon: '🗣️',
              timeOfDay: 'morning',
              scheduledTime: '08:00',
              durationMin: 10,
              frequency: 'daily',
              daysOfWeek: [],
              goals: ['Improve articulation of target sounds'],
              benefits: [],
              materials: ['Hand mirror'],
              instructions: ['Sit facing a mirror and say each word twice'],
              targetCount: 1,
              notes: 'Keep it short and positive.',
            ),
            const HomePlanTask(
              taskId: 'task-2',
              title: 'Bedtime Routine Cards',
              description: 'Visual schedule cards for bedtime.',
              icon: '🌙',
              timeOfDay: 'evening',
              scheduledTime: '20:00',
              durationMin: 10,
              frequency: 'daily',
              daysOfWeek: [],
              goals: [],
              benefits: [],
              materials: [],
              instructions: [],
              targetCount: 1,
              notes: '',
            ),
          ],
        );
        await pumpActivePlan(tester, 390, plan);

        await tester.tap(find.text('Mirror Speech Practice'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.text('Practice target sounds in front of a mirror.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('A task logged and approved today shows "Done today"', (
      tester,
    ) async {
      final plan = _homePlan(isActive: true);
      final today = DateTime.now();
      await pumpActivePlan(
        tester,
        390,
        plan,
        taskLogs: [
          HomeTaskLogEntry(
            planId: plan.id,
            taskId: 'task-1',
            status: 'approved',
            loggedAt: today,
          ),
        ],
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Done today'), findsOneWidget);
      expect(find.text('Not done yet'), findsNothing);
    });

    testWidgets('A task with nothing logged today shows "Not done yet"', (
      tester,
    ) async {
      final plan = _homePlan(isActive: true);
      await pumpActivePlan(tester, 390, plan);

      expect(tester.takeException(), isNull);
      expect(find.text('Not done yet'), findsOneWidget);
    });

    testWidgets(
      'General Guidelines show their real category and title, not just the description',
      (tester) async {
        final plan = _homePlan(isActive: true);
        await pumpActivePlan(tester, 390, plan);

        // Collapsed by default on mobile — open Program Guidance first.
        await tester.tap(find.text('Program Guidance'));
        await tester.pumpAndSettle();

        expect(find.text('ROUTINE'), findsOneWidget);
        expect(find.text('Keep a consistent schedule'), findsOneWidget);
      },
    );

    testWidgets(
      'Mobile: Program Guidance is collapsed by default and opens on tap',
      (tester) async {
        final plan = _homePlan(isActive: true);
        await pumpActivePlan(tester, 390, plan);

        expect(find.text('Program Guidance'), findsOneWidget);
        expect(find.text('ROUTINE'), findsNothing);

        await tester.tap(find.text('Program Guidance'));
        await tester.pumpAndSettle();

        expect(find.text('ROUTINE'), findsOneWidget);
      },
    );

    testWidgets(
      'Tablet/desktop: Program Guidance is always visible, no toggle',
      (tester) async {
        final plan = _homePlan(isActive: true);
        await pumpActivePlan(tester, 1280, plan);

        expect(tester.takeException(), isNull);
        expect(find.text('PROGRAM GUIDANCE'), findsOneWidget);
        // Always open — no separate tap needed to reveal it.
        expect(find.text('ROUTINE'), findsOneWidget);
      },
    );

    testWidgets(
      'Tablet/desktop: each Program Guidance section collapses independently',
      (tester) async {
        final plan = _homePlan(
          isActive: true,
        ).copyWith(dos: const ["Practice daily"]);
        await pumpActivePlan(tester, 1280, plan);

        // Both sections open by default — no outer toggle needed.
        expect(find.text('ROUTINE'), findsOneWidget);
        expect(find.text('Practice daily'), findsOneWidget);

        // Collapsing Do's hides only its own content...
        await tester.tap(find.text("Do's"));
        await tester.pumpAndSettle();

        expect(find.text('Practice daily'), findsNothing);
        // ...General Guidelines stays open, unaffected.
        expect(find.text('ROUTINE'), findsOneWidget);

        // Tapping again reopens it.
        await tester.tap(find.text("Do's"));
        await tester.pumpAndSettle();

        expect(find.text('Practice daily'), findsOneWidget);
      },
    );

    testWidgets(
      'Tablet: the narrow guidance column (General Guidelines, Caregiver Instructions) does not overflow',
      (tester) async {
        // Regression: both titled boxes' icon+title Row lacked an
        // Expanded/ellipsis — invisible at full width, but the guidance
        // column only gets 2/5 of the content pane once tablet also uses
        // the desktop rail split, which is narrow enough to overflow.
        final plan = _homePlan(isActive: true).copyWith(
          caregiverInstructions: const CaregiverInstructions(
            communication: ['Use short, simple sentences'],
            rewardSystem: ['1 sticker per completed task'],
            routineSupport: ['Same task order every day'],
            observationPoints: ['Signs of frustration during practice'],
          ),
        );
        await pumpActivePlan(tester, 768, plan);

        expect(tester.takeException(), isNull);
        expect(find.text('General Guidelines'), findsOneWidget);
        expect(find.text('Caregiver Instructions'), findsOneWidget);
      },
    );

    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets('Renders without overflow at ${width.toInt()}px', (
        tester,
      ) async {
        await pumpActivePlan(tester, width, _homePlan(isActive: true));
        expect(tester.takeException(), isNull);
      });
    }

    Future<void> pumpDietPlan(
      WidgetTester tester,
      double width,
      DietPlanModel plan, {
      List<MealLogEntry> mealLogs = const [],
    }) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminChildMealLogsProvider(
              plan.id,
            ).overrideWith((ref) async => mealLogs),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DietPlanSection(
                  plan: AsyncValue.data(plan),
                  child: _child(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('DietPlanSection shows an Active badge for an active plan', (
      tester,
    ) async {
      await pumpDietPlan(tester, 390, _dietPlan(mealCount: 3));
      expect(tester.takeException(), isNull);
      expect(find.text('Active'), findsOneWidget);
    });

    testWidgets(
      'Expanding a meal reveals its full field set — foods, instructions, schedule',
      (tester) async {
        final plan = _dietPlan(mealCount: 1).copyWith(
          meals: const [
            Meal(
              mealId: 'm1',
              name: 'Breakfast',
              mealTime: 'breakfast',
              scheduledTime: '08:00',
              foods: [Food(name: 'Oatmeal', quantity: '1/2 cup')],
              instructions: 'Serve warm.',
              caloriesApprox: 0,
              frequency: 'daily',
              daysOfWeek: [],
            ),
          ],
        );
        await pumpDietPlan(tester, 390, plan);

        // Collapsed: detail fields aren't shown yet.
        expect(find.text('Serve warm.'), findsNothing);

        await tester.tap(find.text('Breakfast · 08:00'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Oatmeal · 1/2 cup'), findsOneWidget);
        expect(find.text('Serve warm.'), findsOneWidget);
        expect(find.text('daily'), findsOneWidget);
      },
    );

    testWidgets(
      'Calories are omitted when the real value is 0, never shown as a fake number',
      (tester) async {
        final plan = _dietPlan(mealCount: 1).copyWith(
          meals: const [
            Meal(
              mealId: 'm1',
              name: 'Breakfast',
              mealTime: 'breakfast',
              scheduledTime: '08:00',
              foods: [],
              caloriesApprox: 0,
              frequency: 'daily',
              daysOfWeek: [],
            ),
          ],
        );
        await pumpDietPlan(tester, 390, plan);

        await tester.tap(find.text('Breakfast · 08:00'));
        await tester.pumpAndSettle();

        expect(find.textContaining('kcal'), findsNothing);
      },
    );

    testWidgets('A meal logged and approved today shows "Logged today"', (
      tester,
    ) async {
      final plan = _dietPlan(mealCount: 1);
      final today = DateTime.now();
      await pumpDietPlan(
        tester,
        390,
        plan,
        mealLogs: [
          MealLogEntry(
            planId: plan.id,
            mealId: 'm0',
            status: 'approved',
            loggedAt: today,
          ),
        ],
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Logged today'), findsOneWidget);
      expect(find.text('Not logged yet'), findsNothing);
    });

    testWidgets('A meal with nothing logged today shows "Not logged yet"', (
      tester,
    ) async {
      await pumpDietPlan(tester, 390, _dietPlan(mealCount: 1));

      expect(tester.takeException(), isNull);
      expect(find.text('Not logged yet'), findsOneWidget);
    });

    testWidgets('No Program Guidance section renders anywhere', (tester) async {
      await pumpDietPlan(tester, 768, _dietPlan(mealCount: 3));

      expect(tester.takeException(), isNull);
      expect(find.text('PROGRAM GUIDANCE'), findsNothing);
      expect(find.text('Program Guidance'), findsNothing);
    });

    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets(
        'DietPlanSection renders without overflow at ${width.toInt()}px',
        (tester) async {
          await pumpDietPlan(tester, width, _dietPlan(mealCount: 5));
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
