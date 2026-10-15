// Coverage for the Centre Head Child Report functional fixes (no visual
// redesign in this task):
// 1. `StaffSection` — was showing only `child.therapistName`/`.therapistId`
//    (the `.first`-only convenience getters); now iterates
//    `child.therapists` directly with the same "first 2 + N more" expand
//    interaction `ChildAdminCard`'s own "Assigned Therapists" block uses.
// 2. `AssessmentSection` — the "Start Initial Assessment"/"New Monthly
//    Assessment"/"Quarterly Review" buttons (which 403 for Centre Head
//    server-side) are removed; read-only history stays. Also covers the
//    `AdminAssessmentRow` regression fix (was reading nonexistent dynamic
//    getters — `overallScorePct`/`riskLevel`/`type`/`date` — on the real
//    `AssessmentModel`, which only exposes `display*`-prefixed ones; any
//    child with real assessment data would previously throw
//    `NoSuchMethodError` rendering this section).
// 3. `AlertsSection`/`AlertHistoryCard` — adds a Resolve action for
//    unresolved alerts, using the already-existing, already-correct
//    `AlertsRepository.resolveAlert()` (no repository/backend change).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/alert.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/repositories/alerts_repository.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';
import 'package:naivisense/features/center_head/widgets/alerts_section.dart';
import 'package:naivisense/features/center_head/widgets/assessment_section.dart';
import 'package:naivisense/features/center_head/widgets/staff_section.dart';

String _shortIdOrFallback(String id, String fallback) {
  if (id.isEmpty) return fallback;
  return id.length <= 8 ? id : id.substring(0, 8);
}

ChildModel _child({
  List<TherapistAssignmentModel> therapists = const [],
  String? parentName = 'Priya Sharma',
  String? parentPhone = '98765 00000',
}) {
  return ChildModel(
    id: 'c1',
    name: 'Aarav Sharma',
    ageYears: 6,
    diagnosis: const ['Speech Delay'],
    severity: 'moderate',
    centerId: 'center1',
    therapists: therapists,
    parentId: 'p1',
    parentName: parentName,
    parentPhone: parentPhone,
  );
}

Future<void> _pumpStaff(WidgetTester tester, double width, ChildModel child) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StaffSection(
              child: child,
              sessions: const AsyncValue.data([]),
              shortIdOrFallback: _shortIdOrFallback,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('StaffSection — show all assigned therapists', () {
    testWidgets('A single assigned therapist renders with no "+N more" toggle', (
      tester,
    ) async {
      await _pumpStaff(
        tester,
        390,
        _child(therapists: const [
          TherapistAssignmentModel(therapistId: 't1', therapyType: 'Speech Therapy', therapistName: 'Dr. Nair'),
        ]),
      );
      expect(tester.takeException(), isNull);

      expect(find.text('Dr. Nair'), findsOneWidget);
      expect(find.text('Speech Therapy'), findsOneWidget);
      expect(find.textContaining('more'), findsNothing);
    });

    testWidgets('Multiple therapists show the first 2, with a "+N more" toggle', (
      tester,
    ) async {
      await _pumpStaff(
        tester,
        390,
        _child(therapists: const [
          TherapistAssignmentModel(therapistId: 't1', therapyType: 'Speech Therapy', therapistName: 'Dr. Nair'),
          TherapistAssignmentModel(therapistId: 't2', therapyType: 'Occupational Therapy', therapistName: 'Ms. Rao'),
          TherapistAssignmentModel(therapistId: 't3', therapyType: 'Behavioral Therapy', therapistName: 'Mr. Iyer'),
        ]),
      );
      expect(tester.takeException(), isNull);

      expect(find.text('Dr. Nair'), findsOneWidget);
      expect(find.text('Ms. Rao'), findsOneWidget);
      expect(find.text('Mr. Iyer'), findsNothing);
      expect(find.text('+1 more'), findsOneWidget);
    });

    testWidgets('Expanding "+N more" reveals the remaining therapist(s)', (
      tester,
    ) async {
      await _pumpStaff(
        tester,
        390,
        _child(therapists: const [
          TherapistAssignmentModel(therapistId: 't1', therapyType: 'Speech Therapy', therapistName: 'Dr. Nair'),
          TherapistAssignmentModel(therapistId: 't2', therapyType: 'Occupational Therapy', therapistName: 'Ms. Rao'),
          TherapistAssignmentModel(therapistId: 't3', therapyType: 'Behavioral Therapy', therapistName: 'Mr. Iyer'),
        ]),
      );

      await tester.tap(find.text('+1 more'));
      await tester.pumpAndSettle();

      expect(find.text('Mr. Iyer'), findsOneWidget);
      expect(find.text('Show less'), findsOneWidget);

      await tester.tap(find.text('Show less'));
      await tester.pumpAndSettle();

      expect(find.text('Mr. Iyer'), findsNothing);
      expect(find.text('+1 more'), findsOneWidget);
    });

    testWidgets('No assigned therapists shows a fallback row, not a crash', (
      tester,
    ) async {
      await _pumpStaff(tester, 390, _child(therapists: const []));
      expect(tester.takeException(), isNull);
      // The redesigned Assigned Therapists panel shows a text-only empty
      // message (no fake "Not assigned" card) when the therapist list is
      // empty — the parent row below it is unaffected.
      expect(find.text('No therapist assigned yet'), findsOneWidget);
    });

    testWidgets('The parent row always renders alongside therapist rows', (
      tester,
    ) async {
      await _pumpStaff(
        tester,
        390,
        _child(therapists: const [
          TherapistAssignmentModel(therapistId: 't1', therapyType: 'Speech Therapy', therapistName: 'Dr. Nair'),
        ]),
      );
      expect(find.text('Priya Sharma'), findsOneWidget);
      // Session Snapshot redesign: the parent row's trailing label is the
      // phone number itself (matching the approved Care Team Accordion
      // mockup — "Parent" is now implied by the row, not prefixed).
      expect(find.textContaining('98765 00000'), findsWidgets);
    });

    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets(
        'A full caseload with long names does not overflow at ${width.toInt()}px',
        (tester) async {
          await _pumpStaff(
            tester,
            width,
            _child(
              parentName: 'Mrs. Extremely Long Parent Guardian Name',
              therapists: List.generate(
                5,
                (i) => TherapistAssignmentModel(
                  therapistId: 't$i',
                  therapyType: 'A Very Long Therapy Type Name Number $i',
                  therapistName: 'Dr. Extremely Long Therapist Name $i',
                  therapistPhone: '98765 0000$i',
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  // -- Care Team Accordion: tap a row, it opens in place -------------------

  group('StaffSection — Care Team rows expand in place (Care Team Accordion)', () {
    final therapistWithSchedule = TherapistAssignmentModel(
      therapistId: 't1',
      therapyType: 'Speech Therapy',
      therapistName: 'Dr. Nair',
      therapistPhone: '98202 14456',
      schedule: SessionSchedule(enrollmentMode: 'offline', days: const [1, 3, 5], fromTime: '4:00 PM', toTime: '4:45 PM'),
    );

    testWidgets('Tapping a therapist row reveals schedule, mode and phone — no navigation', (tester) async {
      await _pumpStaff(tester, 390, _child(therapists: [therapistWithSchedule]));

      // Collapsed: only the therapy type shows, no schedule/phone yet.
      expect(find.textContaining('4:00'), findsNothing);
      expect(find.text('98202 14456'), findsNothing);

      await tester.tap(find.text('Dr. Nair'));
      await tester.pumpAndSettle();

      // Still the same screen/route — this only grew the row in place.
      expect(find.text('Dr. Nair'), findsOneWidget);
      expect(find.textContaining('4:00'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('98202 14456'), findsOneWidget);
    });

    testWidgets('A therapist with no schedule on file just shows phone, no crash', (tester) async {
      await _pumpStaff(
        tester,
        390,
        _child(therapists: const [
          TherapistAssignmentModel(therapistId: 't1', therapyType: 'Speech Therapy', therapistName: 'Dr. Nair', therapistPhone: '98202 14456'),
        ]),
      );

      await tester.tap(find.text('Dr. Nair'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.text('Schedule'.toUpperCase()), findsNothing);
      expect(find.text('98202 14456'), findsOneWidget);
    });

    testWidgets('Tapping the parent row reveals "Primary guardian" and phone', (tester) async {
      await _pumpStaff(tester, 390, _child(therapists: const []));

      await tester.tap(find.text('Priya Sharma'));
      await tester.pumpAndSettle();

      expect(find.text('Primary guardian'), findsOneWidget);
      // Phone now appears twice — once still in the trailing slot (behind
      // the now-fully-opaque "−"), once in the detail panel.
      expect(find.textContaining('98765 00000'), findsWidgets);
    });

    testWidgets('Tapping an open row again collapses it back — "move it back"', (tester) async {
      await _pumpStaff(tester, 390, _child(therapists: [therapistWithSchedule]));

      await tester.tap(find.text('Dr. Nair'));
      await tester.pumpAndSettle();
      expect(find.textContaining('4:00'), findsOneWidget);

      await tester.tap(find.text('Dr. Nair'));
      await tester.pumpAndSettle();
      expect(find.textContaining('4:00'), findsNothing);
    });

    testWidgets('The trailing label swaps for a "−" while a row is open', (tester) async {
      await _pumpStaff(tester, 390, _child(therapists: [therapistWithSchedule]));

      expect(find.text('Speech Therapy'), findsOneWidget);
      // One "−" per Care Team row (the therapist + the parent) — each is
      // always mounted, just invisible (opacity 0) until that row opens.
      expect(find.text('−'), findsNWidgets(2));

      await tester.tap(find.text('Dr. Nair'));
      await tester.pumpAndSettle();

      final minusOpacities = tester
          .widgetList<AnimatedOpacity>(find.ancestor(of: find.text('−'), matching: find.byType(AnimatedOpacity)))
          .map((w) => w.opacity)
          .toList();
      // The tapped (therapist) row's "−" is now fully visible; the
      // untouched parent row's "−" stays invisible.
      expect(minusOpacities.where((o) => o == 1.0).length, 1);
      expect(minusOpacities.where((o) => o == 0.0).length, 1);

      final label = tester.widget<AnimatedOpacity>(
        find.ancestor(of: find.text('Speech Therapy'), matching: find.byType(AnimatedOpacity)).first,
      );
      expect(label.opacity, 0.0);
    });

    for (final width in [390.0, 360.0, 768.0, 1280.0]) {
      testWidgets('An expanded row with long values does not overflow at ${width.toInt()}px', (tester) async {
        await _pumpStaff(
          tester,
          width,
          _child(
            parentName: 'Mrs. Extremely Long Parent Guardian Name',
            therapists: [
              TherapistAssignmentModel(
                therapistId: 't1',
                therapyType: 'A Very Long Therapy Type Name That Keeps Going',
                therapistName: 'Dr. Extremely Long Therapist Name Here',
                therapistPhone: '+91 98765 43210 (extension 0001)',
                schedule: SessionSchedule(
                  enrollmentMode: 'online',
                  days: const [0, 1, 2, 3, 4, 5, 6],
                  fromTime: '7:00 AM',
                  toTime: '7:45 AM',
                ),
              ),
            ],
          ),
        );

        await tester.tap(find.textContaining('Dr. Extremely Long'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mrs. Extremely Long Parent Guardian Name'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: 'overflow at ${width}px');
      });
    }
  });

  group('AssessmentSection — read-only history, no creation actions', () {
    AssessmentModel assessment({
      String type = 'initial',
      String risk = 'green',
      double score = 82,
      DomainScores domainScores = const DomainScores(),
      AssessmentSnapshot? previous,
    }) {
      return AssessmentModel(
        id: 'a1',
        childId: 'c1',
        latest: AssessmentSnapshot(
          type: type,
          date: DateTime(2026, 1, 15),
          assessedBy: 'therapist-1',
          isComplete: true,
          domainScores: domainScores,
          overallScorePct: score,
          riskLevel: risk,
          developmentalQuotient: score,
          generalNotes: '',
        ),
        previous: previous,
      );
    }

    Future<void> pump(WidgetTester tester, AsyncValue<List<AssessmentModel>> assessments) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AssessmentSection(child: _child(), assessments: assessments),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Renders real assessment history without crashing (regression: NoSuchMethodError)', (
      tester,
    ) async {
      await pump(tester, AsyncValue.data([assessment(type: 'initial', risk: 'green', score: 82)]));
      expect(tester.takeException(), isNull);
      expect(find.text('Initial Assessment'), findsOneWidget);
      // The new summary header echoes the latest assessment's own risk
      // badge and overall score, so both now appear twice (header +
      // card) rather than once.
      expect(find.text('82%'), findsWidgets);
      expect(find.text('Low Risk'), findsWidgets);
    });

    testWidgets('Summary header shows the Domain Breakdown for the latest assessment', (tester) async {
      await pump(
        tester,
        AsyncValue.data([
          assessment(
            score: 82,
            domainScores: const DomainScores(attention: 78, grossMotor: 91, speechProduction: 38),
          ),
        ]),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('DOMAIN BREAKDOWN'), findsOneWidget);
      // Each of these appears once in the breakdown list, and a second
      // time as a strength/focus chip (both derived from the same
      // scores), so `findsWidgets` rather than `findsOneWidget`.
      expect(find.text('Attention & Executive Function'), findsWidgets);
      expect(find.text('Gross Motor Skills'), findsWidgets);
      expect(find.text('Speech Production'), findsWidgets);
      // Strengths (>=70%) / Areas needing focus (<40%) derived from the
      // same scores.
      expect(find.text('Strengths'), findsOneWidget);
      expect(find.text('Areas needing focus'), findsOneWidget);
    });

    testWidgets('Summary header shows a real change indicator against the previous assessment event', (
      tester,
    ) async {
      await pump(
        tester,
        AsyncValue.data([
          assessment(type: 'monthly', risk: 'amber', score: 64), // most recent (list[0])
          assessment(type: 'initial', risk: 'red', score: 55), // previous event (list[1])
        ]),
      );
      expect(tester.takeException(), isNull);
      // Both stat blocks (overall score and DQ) share the same +9 delta
      // in this fixture (`developmentalQuotient: score`) — at least one
      // real, non-fabricated comparison against list[1] is what matters
      // here.
      expect(find.textContaining('+9 since last assessment'), findsWidgets);
    });

    testWidgets('No icons render in the new summary header UI', (tester) async {
      await pump(
        tester,
        AsyncValue.data([
          assessment(domainScores: const DomainScores(attention: 78, speechProduction: 38)),
        ]),
      );
      expect(tester.takeException(), isNull);
      // Exactly 2 icons on the whole section, both pre-existing and
      // unrelated to this task's own new UI: the section title's own
      // icon (`SectionHeader`, the same convention every sibling section
      // on this screen already uses) and the per-card "view details"
      // chevron. Nothing in the new summary header (risk badge, stats,
      // domain rows, strengths/focus chips) adds one.
      expect(find.byType(Icon), findsNWidgets(2));
      expect(find.byIcon(Icons.assignment_outlined), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    });

    testWidgets('No creation buttons render for Centre Head', (tester) async {
      await pump(tester, AsyncValue.data([assessment()]));
      expect(tester.takeException(), isNull);
      expect(find.text('Start Initial Assessment'), findsNothing);
      expect(find.text('New Monthly Assessment'), findsNothing);
      expect(find.text('Quarterly Review'), findsNothing);
    });

    testWidgets('Empty state renders when there are no assessments', (tester) async {
      await pump(tester, const AsyncValue.data([]));
      expect(tester.takeException(), isNull);
      expect(find.text('No assessments recorded yet'), findsOneWidget);
    });

    testWidgets('Loading state renders', (tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AssessmentSection(child: _child(), assessments: const AsyncValue.loading()),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('Error state renders', (tester) async {
      await pump(tester, AsyncValue.error('network error', StackTrace.empty));
      expect(tester.takeException(), isNull);
      expect(find.text('Could not load assessments'), findsOneWidget);
    });

    testWidgets('Narrow width (mobile): cards stack one per row', (tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AssessmentSection(
                  child: _child(),
                  assessments: AsyncValue.data([
                    assessment(type: 'initial', risk: 'green', score: 82),
                    assessment(type: 'monthly', risk: 'amber', score: 55),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // Stacked, not paired: the second card sits below the first at the
      // same left edge, not beside it.
      final firstTop = tester.getTopLeft(find.text('Initial Assessment'));
      final secondTop = tester.getTopLeft(find.text('Monthly Reassessment'));
      expect(secondTop.dy, greaterThan(firstTop.dy));
      expect(secondTop.dx, closeTo(firstTop.dx, 1));
    });

    testWidgets('Wide width (tablet/desktop, local column room): cards pair up two per row', (tester) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AssessmentSection(
                  child: _child(),
                  assessments: AsyncValue.data([
                    assessment(type: 'initial', risk: 'green', score: 82),
                    assessment(type: 'monthly', risk: 'amber', score: 55),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Initial Assessment'), findsOneWidget);
      expect(find.text('Monthly Reassessment'), findsOneWidget);
      // Paired side by side: same row (same top edge), second card to
      // the right of the first.
      final firstTop = tester.getTopLeft(find.text('Initial Assessment'));
      final secondTop = tester.getTopLeft(find.text('Monthly Reassessment'));
      expect(secondTop.dy, closeTo(firstTop.dy, 1));
      expect(secondTop.dx, greaterThan(firstTop.dx));
    });
  });

  group('AlertsSection / AlertHistoryCard — resolve action', () {
    AlertModel alert({String status = 'open'}) {
      return AlertModel(
        id: 'al1',
        childId: 'c1',
        raisedBy: 'parent-1',
        type: 'regression',
        description: 'Child showed signs of regression this week.',
        severity: 'high',
        priority: 'high',
        category: 'behavior',
        source: 'parent',
        status: status,
        createdAt: DateTime(2026, 1, 10),
      );
    }

    Future<void> pumpStatic(WidgetTester tester, List<AlertModel> alerts) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AlertsSection(alerts: AsyncValue.data(alerts)),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('An unresolved (open) alert shows a Resolve action', (tester) async {
      await pumpStatic(tester, [alert(status: 'open')]);
      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(OutlinedButton, 'Resolve'), findsOneWidget);
    });

    testWidgets('A "seen" (still unresolved) alert also shows a Resolve action', (
      tester,
    ) async {
      await pumpStatic(tester, [alert(status: 'seen')]);
      expect(find.widgetWithText(OutlinedButton, 'Resolve'), findsOneWidget);
    });

    testWidgets('A resolved alert does not show a Resolve action', (tester) async {
      await pumpStatic(tester, [alert(status: 'resolved')]);
      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(OutlinedButton, 'Resolve'), findsNothing);
      expect(find.text('Resolved'), findsOneWidget);
    });

    Future<void> pumpLive(
      WidgetTester tester, {
      required _FakeAlertsRepository repository,
    }) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [alertsRepositoryProvider.overrideWithValue(repository)],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Consumer(
                  builder: (context, ref, _) =>
                      AlertsSection(alerts: ref.watch(adminChildAlertsProvider('c1'))),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Resolving an alert calls the existing repository once and refreshes the list', (
      tester,
    ) async {
      final repo = _FakeAlertsRepository(openAlert: alert(status: 'open'), resolvedAlert: alert(status: 'resolved'));
      await pumpLive(tester, repository: repo);

      expect(repo.getAlertsCalls, 1); // exactly one initial fetch
      expect(find.widgetWithText(OutlinedButton, 'Resolve'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Resolve'));
      await tester.pumpAndSettle();

      // Confirm dialog is open; confirm with the default (empty) note.
      expect(find.text('Resolve alert'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Resolve'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(repo.resolveCalls, 1); // exactly one resolve call, no duplicates
      expect(repo.lastResolvedId, 'al1');
      expect(repo.getAlertsCalls, 2); // provider refetched once after resolve

      expect(find.widgetWithText(OutlinedButton, 'Resolve'), findsNothing);
      expect(find.text('Resolved'), findsOneWidget);
    });

    testWidgets('A failed resolve shows an inline error and keeps the action available', (
      tester,
    ) async {
      final repo = _FakeAlertsRepository(
        openAlert: alert(status: 'open'),
        resolvedAlert: alert(status: 'resolved'),
        failResolve: true,
      );
      await pumpLive(tester, repository: repo);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Resolve'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Resolve'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(repo.resolveCalls, 1);
      expect(find.text('Could not resolve alert. Try again.'), findsOneWidget);
      // Still open — the action remains so the user can retry.
      expect(find.widgetWithText(OutlinedButton, 'Resolve'), findsOneWidget);
    });
  });
}

/// Fake `AlertsRepository` — avoids any real network call. `implements`
/// (not `extends`) only requires the repository's public surface
/// (`getAlerts`/`createAlert`/`resolveAlert`); `AlertsRepository`'s
/// private `_api` field, declared in a different library, is not part
/// of that contract.
class _FakeAlertsRepository implements AlertsRepository {
  _FakeAlertsRepository({
    required this.openAlert,
    required this.resolvedAlert,
    this.failResolve = false,
  });

  final AlertModel openAlert;
  final AlertModel resolvedAlert;
  final bool failResolve;

  int getAlertsCalls = 0;
  int resolveCalls = 0;
  String? lastResolvedId;
  String? lastResolutionNote;
  bool _resolved = false;

  @override
  Future<List<AlertModel>> getAlerts(String childId) async {
    getAlertsCalls++;
    return [_resolved ? resolvedAlert : openAlert];
  }

  @override
  Future<AlertModel> createAlert(Map<String, dynamic> data) async {
    throw UnimplementedError('not used by these tests');
  }

  @override
  Future<AlertModel> resolveAlert(String id, {required String resolutionNote}) async {
    resolveCalls++;
    lastResolvedId = id;
    lastResolutionNote = resolutionNote;
    if (failResolve) {
      throw Exception('network error');
    }
    _resolved = true;
    return resolvedAlert;
  }
}
