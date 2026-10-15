// Regression coverage for the new Full Assessment Report screen
// (`AssessmentReportScreen`), pushed from the Progress tab's "View Full
// Report" action. Pumps the screen directly with deliberately long
// content (long general notes, all 15 domains scored) at all three
// approved breakpoints, with and without a previous snapshot, so a
// RenderFlex/text overflow in any section fails loudly here.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/features/parent/screens/assessment_report_screen.dart';

const _longNotes =
    'This assessment shows steady improvement across attention and '
    'communication domains, with continued support recommended for '
    'behavioral regulation and social communication skills. The child '
    'engaged well throughout the session and responded positively to '
    'structured activities with clear visual supports.';

final _latest = AssessmentSnapshot(
  type: 'monthly',
  date: DateTime(2026, 8, 1),
  assessedBy: 'Dr. Anjali Venkataraman-Subramaniam',
  isComplete: true,
  domainScores: const DomainScores(
    attention: 80,
    behavioral: 30,
    socialCommunication: 35,
    receptiveLanguage: 60,
    expressiveLanguage: 55,
    speechProduction: 65,
    imitation: 70,
    visualPerception: 50,
    fineMotor: 60,
    grossMotor: 75,
    sensory: 45,
    adl: 85,
    academics: 40,
    cognitive: 68,
    emotionalRegulation: 38,
  ),
  overallScorePct: 62,
  riskLevel: 'amber',
  developmentalQuotient: 88,
  generalNotes: _longNotes,
);

final _previous = AssessmentSnapshot(
  type: 'monthly',
  date: DateTime(2026, 7, 1),
  assessedBy: 'Dr. Nair',
  isComplete: true,
  domainScores: const DomainScores(
    attention: 70,
    behavioral: 40,
    socialCommunication: 32,
    fineMotor: 55,
  ),
  overallScorePct: 55,
  riskLevel: 'amber',
  developmentalQuotient: 84,
  generalNotes: '',
);

Future<void> _pumpAt(
  WidgetTester tester,
  double width, {
  required bool withPrevious,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: AssessmentReportScreen(
        childName: 'Aarav',
        snapshot: _latest,
        previous: withPrevious ? _previous : null,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      'AssessmentReportScreen (with previous) renders without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width, withPrevious: true);
        expect(tester.takeException(), isNull);
        expect(find.text('Domain Performance'), findsOneWidget);
        expect(find.text('Previous Assessment'), findsOneWidget);
      },
    );

    testWidgets(
      'AssessmentReportScreen (no previous) renders without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width, withPrevious: false);
        expect(tester.takeException(), isNull);
        // No fake comparison shown when there is no previous snapshot.
        expect(find.text('Previous Assessment'), findsNothing);
      },
    );
  }
}
