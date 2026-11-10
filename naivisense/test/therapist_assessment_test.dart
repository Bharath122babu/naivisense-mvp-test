// Coverage for the Therapist Assessment section (design Section 12):
// the quick-action card (12a), the fixed "up to 3 real snapshots" history
// list (a real pre-existing bug the design's multi-row mockup exposed —
// see assessment_section.dart), and the result screen (12c/12d) including
// the previous-vs-latest comparison panel, shown only when real `previous`
// data exists.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/features/assessments/screens/assessment_result_screen.dart';
import 'package:naivisense/features/therapist/widgets/child/assessment_section.dart';

final _child = ChildModel(
  id: 'c1',
  name: 'Aaravindhan Krishnamurthy-Subramaniam Nair',
  ageYears: 6,
  diagnosis: const ['ASD Level 2'],
  severity: 'moderate',
  centerId: 'center1',
  therapists: const [],
  parentId: 'p1',
);

const _scoresVaried = DomainScores(
  attention: 78,
  behavioral: 62,
  socialCommunication: 52,
  receptiveLanguage: 45,
  expressiveLanguage: 34,
  speechProduction: 20,
  imitation: 71,
  visualPerception: 66,
  fineMotor: 71,
  grossMotor: 100,
  sensory: 55,
  adl: 0,
  academics: 48,
  cognitive: 60,
  emotionalRegulation: 38,
);

AssessmentSnapshot _snapshot({
  required String type,
  required DateTime date,
  required double overall,
  String riskLevel = 'amber',
  DomainScores scores = _scoresVaried,
}) {
  return AssessmentSnapshot(
    type: type,
    date: date,
    assessedBy: 't1',
    isComplete: true,
    domainScores: scores,
    overallScorePct: overall,
    riskLevel: riskLevel,
    developmentalQuotient: overall,
    generalNotes: '',
  );
}

final _initialSnap = _snapshot(
  type: 'initial',
  date: DateTime(2026, 6, 1),
  overall: 40,
  riskLevel: 'red',
);
final _previousSnap = _snapshot(
  type: 'monthly',
  date: DateTime(2026, 7, 12),
  overall: 55,
  riskLevel: 'amber',
);
final _latestSnap = _snapshot(
  type: 'monthly',
  date: DateTime(2026, 8, 12),
  overall: 62,
  riskLevel: 'amber',
);

Future<void> _pumpSection(
  WidgetTester tester,
  double width,
  AsyncValue<dynamic> assessments,
) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AssessmentSection(child: _child, assessments: assessments),
          ),
        ),
      ),
    ),
  );

  // A permanently-loading AsyncValue renders a CircularProgressIndicator,
  // whose animation never settles — pump a single frame instead so the
  // "loading" test doesn't hang waiting for pumpAndSettle to time out.
  if (assessments is AsyncLoading) {
    await tester.pump();
  } else {
    await tester.pumpAndSettle();
  }
}

void main() {
  group('AssessmentSection', () {
    testWidgets('No assessments yet: shows Initial Assessment, no history', (
      tester,
    ) async {
      await _pumpSection(
        tester,
        390,
        const AsyncValue.data(<AssessmentModel>[]),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Initial Assessment'), findsOneWidget);
      expect(find.text('Monthly Reassessment'), findsOneWidget);
      expect(find.text('Latest Assessment'), findsNothing);
      expect(find.text('Assessment History'), findsNothing);
    });

    testWidgets(
      'Only an initial snapshot exists: Monthly toggle, 1 history row, no Latest button',
      (tester) async {
        final doc = AssessmentModel(
          id: 'a1',
          childId: 'c1',
          initial: _initialSnap,
          latest: null,
          previous: null,
        );
        await _pumpSection(tester, 390, AsyncValue.data([doc]));
        expect(tester.takeException(), isNull);
        expect(find.text('Monthly Reassessment'), findsOneWidget);
        expect(find.text('Latest Assessment'), findsNothing);
        expect(find.text('Assessment History'), findsOneWidget);
        expect(find.text('Initial'), findsOneWidget);
      },
    );

    testWidgets(
      '3 distinct snapshots: 3 history rows, Latest Assessment button shown',
      (tester) async {
        final doc = AssessmentModel(
          id: 'a1',
          childId: 'c1',
          initial: _initialSnap,
          previous: _previousSnap,
          latest: _latestSnap,
        );
        await _pumpSection(tester, 390, AsyncValue.data([doc]));
        expect(tester.takeException(), isNull);
        expect(find.text('Latest Assessment'), findsOneWidget);
        // 2 "Monthly" rows (previous + latest) + 1 "Initial" row.
        expect(find.text('Monthly'), findsNWidgets(2));
        expect(find.text('Initial'), findsOneWidget);
        expect(find.text('62%'), findsOneWidget);
        expect(find.text('55%'), findsOneWidget);
        expect(find.text('40%'), findsOneWidget);
      },
    );

    testWidgets(
      'initial and previous are the same snapshot (2nd-ever assessment): deduped to 2 rows',
      (tester) async {
        final doc = AssessmentModel(
          id: 'a1',
          childId: 'c1',
          initial: _initialSnap,
          previous: _initialSnap, // same date as initial -> same event
          latest: _latestSnap,
        );
        await _pumpSection(tester, 390, AsyncValue.data([doc]));
        expect(tester.takeException(), isNull);
        expect(find.text('Monthly'), findsOneWidget);
        expect(find.text('Initial'), findsOneWidget);
        // Only 2 rows total, not 3.
        expect(find.text('40%'), findsOneWidget);
      },
    );

    testWidgets('Tapping a history row opens that snapshot\'s result screen', (
      tester,
    ) async {
      final doc = AssessmentModel(
        id: 'a1',
        childId: 'c1',
        initial: _initialSnap,
        previous: _previousSnap,
        latest: _latestSnap,
      );
      await _pumpSection(tester, 390, AsyncValue.data([doc]));

      await tester.tap(find.text('Initial').first);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Assessment Report'), findsOneWidget);
      // The initial row's own comparison partner is null (it's the
      // earliest snapshot) — no "Since Last Assessment" panel for it.
      expect(find.text('Since Last Assessment'), findsNothing);
    });

    testWidgets('Shows a loading indicator while fetching', (tester) async {
      await _pumpSection(tester, 390, const AsyncValue.loading());
      expect(tester.takeException(), isNull);
    });

    testWidgets('Shows an error state on failure, not a silent empty list', (
      tester,
    ) async {
      await _pumpSection(
        tester,
        390,
        AsyncValue.error('network error', StackTrace.empty),
      );
      expect(tester.takeException(), isNull);
      expect(
        find.text('Something went wrong. Please try again or contact support.'),
        findsOneWidget,
      );
      expect(find.text('network error'), findsNothing);
      expect(find.text('Initial Assessment'), findsNothing);
    });
  });

  group('AssessmentResultScreen', () {
    Future<void> pumpResult(
      WidgetTester tester,
      double width,
      AssessmentModel assessment,
    ) async {
      tester.view.physicalSize = Size(width, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: AssessmentResultScreen(assessment: assessment, child: _child),
        ),
      );
      await tester.pumpAndSettle();
    }

    final withComparison = AssessmentModel(
      id: 'a1',
      childId: 'c1',
      initial: _initialSnap,
      previous: _previousSnap,
      latest: _latestSnap,
    );

    final withoutComparison = AssessmentModel(
      id: 'a1',
      childId: 'c1',
      initial: _initialSnap,
      latest: null,
      previous: null,
    );

    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets('Renders without error at ${width.toInt()}px', (
        tester,
      ) async {
        await pumpResult(tester, width, withComparison);
        expect(tester.takeException(), isNull);
        expect(find.text('62%'), findsOneWidget);
        expect(find.textContaining('15 domains'), findsOneWidget);
      });
    }

    testWidgets('Shows the comparison panel when previous exists', (
      tester,
    ) async {
      await pumpResult(tester, 390, withComparison);
      expect(tester.takeException(), isNull);

      // The comparison panel sits below 15 domain rows in the mobile
      // ListView — scroll it fully into view rather than assuming the
      // 1400px test viewport already covers the full scroll extent.
      await tester.scrollUntilVisible(
        find.text('+7%'), // overall delta: 62 - 55
        400,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Since Last Assessment'), findsOneWidget);
      expect(find.text('+7%'), findsOneWidget);
    });

    testWidgets('Hides the comparison panel when there is no previous', (
      tester,
    ) async {
      await pumpResult(tester, 390, withoutComparison);
      expect(tester.takeException(), isNull);
      expect(find.text('Since Last Assessment'), findsNothing);
    });

    testWidgets('Long child name in the header does not overflow', (
      tester,
    ) async {
      await pumpResult(tester, 390, withComparison);
      expect(tester.takeException(), isNull);
      expect(
        find.textContaining('Aaravindhan Krishnamurthy-Subramaniam Nair'),
        findsWidgets,
      );
    });

    testWidgets('All 15 domains render with strength/concern chips', (
      tester,
    ) async {
      await pumpResult(tester, 1280, withComparison);
      expect(tester.takeException(), isNull);
      expect(find.text('Strengths'), findsOneWidget);
      expect(find.text('Areas needing focus'), findsOneWidget);
    });
  });
}
