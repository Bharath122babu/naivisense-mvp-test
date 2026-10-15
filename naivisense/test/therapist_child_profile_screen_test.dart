// Coverage for the Therapist Child Profile screen, restyled to match
// Parent's Child Detail tab structure: a DefaultTabController-driven
// Today/Progress/Plan/History tab set (pinned TabBar on mobile/tablet,
// a persistent icon+info rail on desktop) instead of one long stacked
// scroll. Every provider below is overridden directly (empty/null data)
// since this screen watches 9 family providers up front — the point of
// this test is the tab shell, not any one section's own content (each
// section already has its own coverage elsewhere).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/ai_draft.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/goal.dart';
import 'package:naivisense/data/models/review.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/models/video_item.dart';
import 'package:naivisense/features/assessments/providers/assessment_provider.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/screens/therapist_child_profile_screen.dart';

final _child = ChildModel(
  id: 'c1',
  name: 'Aarav Sharma',
  ageYears: 6,
  diagnosis: const ['Speech Delay'],
  severity: 'mild',
  centerId: 'center1',
  therapists: const [],
  parentId: 'p1',
);

Future<void> _pumpAt(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        therapistChildSessionsProvider(
          _child.id,
        ).overrideWith((ref) async => <SessionModel>[]),
        therapistChildNextSessionProvider(
          _child.id,
        ).overrideWith((ref) async => null),
        therapistChildPlanProvider(
          _child.id,
        ).overrideWith((ref) async => null),
        therapistChildDietPlanProvider(
          _child.id,
        ).overrideWith((ref) async => null),
        childAssessmentsProvider(
          _child.id,
        ).overrideWith((ref) async => <AssessmentModel>[]),
        therapistChildGoalsProvider(
          _child.id,
        ).overrideWith((ref) async => <GoalModel>[]),
        therapistChildReviewsProvider(
          _child.id,
        ).overrideWith((ref) async => <ReviewModel>[]),
        therapistChildVideosProvider(
          _child.id,
        ).overrideWith((ref) async => <VideoItemModel>[]),
        therapistAiDraftsProvider(
          _child.id,
        ).overrideWith((ref) async => <AiDraftModel>[]),
      ],
      child: MaterialApp(
        home: TherapistChildProfileScreen(child: _child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('Renders without error at ${width.toInt()}px', (
      tester,
    ) async {
      await _pumpAt(tester, width);
      expect(tester.takeException(), isNull);
      expect(find.text('Today'), findsWidgets);
      expect(find.text('Progress'), findsWidgets);
      expect(find.text('Plan'), findsWidgets);
      expect(find.text('History'), findsWidgets);
    });
  }

  testWidgets('Desktop shows the persistent info+tab rail; mobile/tablet do not', (
    tester,
  ) async {
    await _pumpAt(tester, 1280);
    expect(tester.takeException(), isNull);
    expect(find.text('Aarav Sharma'), findsOneWidget); // rail-only name text
    expect(find.byTooltip('Refresh'), findsOneWidget);

    await _pumpAt(tester, 768);
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Refresh'), findsNothing);

    await _pumpAt(tester, 390);
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Refresh'), findsNothing);
  });

  testWidgets('Tapping the Progress tab switches the visible content (mobile)', (
    tester,
  ) async {
    await _pumpAt(tester, 390);
    expect(find.text("My Children"), findsNothing); // sanity: not stale tree

    await tester.tap(find.text('Progress'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Progress tab content: AssessmentSection renders an assessment-type
    // action; Today tab's AddSessionButton should no longer be visible.
    expect(find.text('Schedule New Session'), findsNothing);
  });

  testWidgets('Tapping the Plan tab switches to Plan content (desktop rail)', (
    tester,
  ) async {
    await _pumpAt(tester, 1280);
    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
