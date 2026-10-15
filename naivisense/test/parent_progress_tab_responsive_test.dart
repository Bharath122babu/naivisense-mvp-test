// Regression coverage from a visual QA pass on the Parent Progress tab.
//
// Caught two real bugs neither `flutter analyze` nor a plain compile could
// see (both only manifest at layout time):
//  1. The tablet/desktop 2-column Row was wrapped in `IntrinsicHeight`, but
//     both columns contain a `GridView` — GridView's internal Viewport
//     doesn't support intrinsic-dimension computation, so it threw at
//     layout time on tablet/desktop.
//  2. `_DomainChip`'s title `Text` had no `maxLines`/`overflow` guard
//     (unlike every other title `Text` in this file) — a `Wrap` does give
//     its children a bounded max-width, so a longer domain name overflowed
//     the chip instead of eliding.
//
// Both are fixed in `child_detail_progress_tab.dart`. This test pumps the
// widget at all three approved breakpoints with data that exercises both
// the trend chart and the assessment (domains + strengths/focus) columns,
// so either bug — or a similar future regression — fails loudly instead of
// only showing up as a yellow-black stripe in a real device/browser.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/parent/widget/child_detail_progress_tab.dart';

SessionModel _session(DateTime at, int score) {
  return SessionModel(
    id: 's-${at.millisecondsSinceEpoch}',
    childId: 'c1',
    therapistId: 't1',
    scheduledAt: at,
    endAt: at.add(const Duration(minutes: 45)),
    durationMin: 45,
    type: 'speech',
    mode: 'offline',
    status: 'completed',
    hasPendingAttendance: false,
    notes: SessionNotes(
      mood: 'happy',
      attentionScore: score,
      communicationScore: score,
      motorScore: score,
      behaviorScore: score,
      activities: const ['Naming objects'],
    ),
  );
}

final _assessment = AssessmentModel(
  id: 'a1',
  childId: 'c1',
  // Deliberately one strength (>=70) and one focus (<40) domain, so both
  // Wrap sections in _StrengthsAndFocus actually render (that's what bug
  // #2 above needed to reproduce).
  latest: AssessmentSnapshot(
    type: 'monthly',
    date: DateTime(2026, 8, 1),
    assessedBy: 'Dr. Nair',
    isComplete: true,
    domainScores: const DomainScores(
      attention: 80,
      behavioral: 30,
      socialCommunication: 35,
      fineMotor: 60,
    ),
    overallScorePct: 62,
    riskLevel: 'amber',
    developmentalQuotient: 88,
    generalNotes: '',
  ),
  previous: AssessmentSnapshot(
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
  ),
);

Future<void> _pumpAt(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final sessions = [
    _session(DateTime(2026, 7, 1), 5),
    _session(DateTime(2026, 7, 15), 6),
    _session(DateTime(2026, 8, 1), 8),
  ];

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ChildDetailProgressTab(
            childId: 'c1',
            childName: 'Aarav',
            sessions: AsyncValue.data(sessions),
            assessment: AsyncValue.data(_assessment),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ChildDetailProgressTab renders without error at mobile (390px)', (tester) async {
    await _pumpAt(tester, 390);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ChildDetailProgressTab renders without error at tablet (768px)', (tester) async {
    await _pumpAt(tester, 768);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ChildDetailProgressTab renders without error at desktop (1280px)', (tester) async {
    await _pumpAt(tester, 1280);
    expect(tester.takeException(), isNull);
  });

  // "View Full Report" previously pushed `WeeklyReportScreen` — a home-plan
  // compliance report with no assessment content — so a parent following
  // this button from the assessment section landed somewhere with none of
  // that data. This confirms it now opens the actual Assessment Report and
  // that Progress is still intact after navigating back.
  testWidgets('View Full Report opens the Assessment Report and back returns to Progress', (
    tester,
  ) async {
    await _pumpAt(tester, 390);

    expect(find.text('View Full Report'), findsOneWidget);
    await tester.ensureVisible(find.text('View Full Report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Full Report'));
    await tester.pumpAndSettle();

    expect(find.text('Assessment Report'), findsOneWidget);
    expect(find.text('Domain Performance'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('View Full Report'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
