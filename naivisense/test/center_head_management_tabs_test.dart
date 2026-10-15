// Coverage for the Centre Head Dashboard's tabbed management workspace
// (`CenterHeadManagementTabs`) — Concept 2's restructuring: Therapist/
// Parent/Children Management collapse into one panel with a segmented
// tab strip instead of three permanently-stacked full sections. Each
// tab mounts the existing, unmodified section widget via an
// `IndexedStack`, so an in-progress search survives switching tabs.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/therapist_overview.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/features/center_head/widgets/center_head_management_tabs.dart';
import 'package:naivisense/features/center_head/widgets/children_section.dart';
import 'package:naivisense/features/center_head/widgets/parents_section.dart';
import 'package:naivisense/features/center_head/widgets/therapists_section.dart';

final _therapists = [
  const TherapistOverview(
    id: 't1',
    name: 'Dr. Rahul Sharma',
    phone: '98765 00000',
    specialties: ['Speech Therapy'],
    therapyMethods: ['Speech Therapy'],
    qualification: 'MSc Speech Pathology',
    yearsExperience: 8,
    children: [],
  ),
];

final _parents = [
  UserModel(id: 'p1', name: 'Priya Sharma', phone: '98765 11111', role: 'parent'),
];

final _children = [
  ChildModel(
    id: 'c1',
    name: 'Aarav Sharma',
    ageYears: 6,
    diagnosis: const ['Speech Delay'],
    severity: 'mild',
    centerId: 'center1',
    therapists: const [],
    parentId: 'p1',
  ),
  ChildModel(
    id: 'c2',
    name: 'Riya Kapoor',
    ageYears: 5,
    diagnosis: const ['Language Delay'],
    severity: 'moderate',
    centerId: 'center1',
    therapists: const [],
    parentId: 'p1',
  ),
];

Future<void> _pump(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CenterHeadManagementTabs(
              therapists: AsyncValue.data(_therapists),
              parents: AsyncValue.data(_parents),
              children: AsyncValue.data(_children),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('CenterHeadManagementTabs', () {
    testWidgets('Defaults to the Therapists tab, with real counts on every tab', (
      tester,
    ) async {
      await _pump(tester, 1280);

      expect(tester.takeException(), isNull);
      expect(find.text('Therapists · 1'), findsOneWidget);
      expect(find.text('Parents · 1'), findsOneWidget);
      expect(find.text('Children · 2'), findsOneWidget);
      expect(find.byType(TherapistsSection), findsOneWidget);
      expect(find.text('Dr. Rahul Sharma'), findsOneWidget);
    });

    testWidgets('Tapping "Parents" swaps the visible section', (tester) async {
      await _pump(tester, 1280);

      await tester.tap(find.text('Parents · 1'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Priya Sharma'), findsOneWidget);
    });

    testWidgets('Tapping "Children" swaps the visible section', (tester) async {
      await _pump(tester, 1280);

      await tester.tap(find.text('Children · 2'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(find.text('Riya Kapoor'), findsOneWidget);
    });

    testWidgets('Only the default Therapists tab is built at first — Parents/Children are not', (
      tester,
    ) async {
      await _pump(tester, 1280);
      // `skipOffstage: false` — IndexedStack's non-current children are
      // intentionally not painted/hit-testable (that's what makes them
      // "offstage" to the default finder even once built), so this
      // needs it to tell "never built" apart from "built but not the
      // current tab".
      expect(find.byType(TherapistsSection, skipOffstage: false), findsOneWidget);
      expect(find.byType(ParentsSection, skipOffstage: false), findsNothing);
      expect(find.byType(ChildrenSection, skipOffstage: false), findsNothing);
    });

    testWidgets('Opening a tab builds it once, then it stays built (and mounted) even after switching away', (
      tester,
    ) async {
      await _pump(tester, 1280);

      await tester.tap(find.text('Children · 2'));
      await tester.pumpAndSettle();
      expect(find.byType(ChildrenSection, skipOffstage: false), findsOneWidget);
      expect(find.byType(ParentsSection, skipOffstage: false), findsNothing);

      await tester.tap(find.text('Therapists · 1'));
      await tester.pumpAndSettle();

      // Back on Therapists — Children was built once and, per
      // IndexedStack's own state-preservation contract, stays mounted
      // (just offstage) rather than being torn down again.
      expect(tester.takeException(), isNull);
      expect(find.byType(ChildrenSection, skipOffstage: false), findsOneWidget);
      expect(find.byType(ParentsSection, skipOffstage: false), findsNothing);
    });

    testWidgets('A search query typed in one tab survives switching away and back', (
      tester,
    ) async {
      await _pump(tester, 1280);

      // Still on Therapists (default) — type a query that matches nothing.
      await tester.enterText(find.byType(TextField).first, 'zzz-no-match');
      await tester.pumpAndSettle();
      expect(find.text('No therapists match "zzz-no-match"'), findsOneWidget);

      // Switch to Parents, then back to Therapists.
      await tester.tap(find.text('Parents · 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Therapists · 1'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('No therapists match "zzz-no-match"'), findsOneWidget);
    });

    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets('Renders without overflow at ${width.toInt()}px', (tester) async {
        await _pump(tester, width);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
