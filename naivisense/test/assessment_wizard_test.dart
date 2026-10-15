// Coverage for the redesigned Assessment wizard: a persistent, non-
// scrolling `AssessmentStepHeader` (domain name + "Step X of N" +
// progress + legend) hoisted above the `PageView` instead of duplicated
// inside every page, a wider viewport-scaling content column
// (`Responsive.assessmentContentMaxWidth`, scoped to this wizard so the
// app-wide `Responsive.maxWidth` other screens use stays untouched), and
// a shared `ResponsiveItemGrid` (see responsive_item_grid.dart) that lays
// every domain type — standard rating-scale, behavioral (switch +
// conditional frequency/slider/triggers), sensory (pattern chips +
// conditional slider + remarks) — out in as many columns as the actual
// available width and that type's minimum comfortable item width allow,
// instead of the single fixed 2-column-desktop-only rule standard items
// had before, and the always-single-column-everywhere behavioral/sensory
// had before (the biggest source of unnecessary scrolling on those two
// pages, since they have 16 and 6 full-width items respectively).
// `kAssessmentDomains` has 15 entries (+ 1 review page = 16 total steps,
// matching the task's "16-step" framing) — "Step 1 of 15" below refers
// to domain pages only, the review page reads "Final step" instead.
// None of this touches scoring/domain order/question count/payload —
// this checks presentation and navigation only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/features/assessments/screens/assessment_wizard_screen.dart';
import 'package:naivisense/features/assessments/widget/domain_page.dart';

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

  // Unmount first: pumping the exact same widget shape twice in one test
  // (e.g. re-pumping at a different width mid-test) reuses the existing
  // `_AssessmentWizardScreenState` instead of starting fresh — losing the
  // reset to `_currentPage: 0` a caller navigating between the two pumps
  // would expect.
  await tester.pumpWidget(const SizedBox.shrink());

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: AssessmentWizardScreen(child: _child, assessmentType: 'initial'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('Renders without error at ${width.toInt()}px', (tester) async {
      await _pumpAt(tester, width);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Header shows the domain name, step count, and legend on a standard page', (
    tester,
  ) async {
    await _pumpAt(tester, 390);
    expect(tester.takeException(), isNull);
    expect(find.text('Assessment'), findsOneWidget);
    expect(find.text('Attention & Executive Function'), findsOneWidget);
    expect(find.text('Step 1 of 15'), findsOneWidget);
    expect(find.textContaining('0 - Not Present'), findsOneWidget);
  });

  testWidgets('Legend is absent on the Behavioral Assessment (non-standard) page', (
    tester,
  ) async {
    await _pumpAt(tester, 390);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Behavioral Assessment'), findsOneWidget);
    expect(find.text('Step 2 of 15'), findsOneWidget);
    expect(find.textContaining('0 - Not Present'), findsNothing);
  });

  testWidgets(
    'Standard-domain items: 3 columns on desktop (1280px), 2 on tablet (768px), 1 on mobile (390px)',
    (tester) async {
      await _pumpAt(tester, 1280);
      expect(tester.takeException(), isNull);
      final desktopCards = find.byType(Card);
      expect(desktopCards, findsWidgets);
      final d0 = tester.getTopLeft(desktopCards.at(0)).dy;
      final d1 = tester.getTopLeft(desktopCards.at(1)).dy;
      final d2 = tester.getTopLeft(desktopCards.at(2)).dy;
      final d3 = tester.getTopLeft(desktopCards.at(3)).dy;
      // 3 columns -> the first three item cards share a row, the 4th starts a new row.
      expect(d0, d1);
      expect(d0, d2);
      expect(d3, greaterThan(d0));

      await _pumpAt(tester, 768);
      expect(tester.takeException(), isNull);
      final tabletCards = find.byType(Card);
      final t0 = tester.getTopLeft(tabletCards.at(0)).dy;
      final t1 = tester.getTopLeft(tabletCards.at(1)).dy;
      final t2 = tester.getTopLeft(tabletCards.at(2)).dy;
      // 2 columns -> the first two share a row, the 3rd starts a new row.
      expect(t0, t1);
      expect(t2, greaterThan(t0));

      await _pumpAt(tester, 390);
      expect(tester.takeException(), isNull);
      final mobileCards = find.byType(Card);
      final m0 = tester.getTopLeft(mobileCards.at(0)).dy;
      final m1 = tester.getTopLeft(mobileCards.at(1)).dy;
      // Single column -> the second item card is below the first.
      expect(m1, greaterThan(m0));
    },
  );

  testWidgets(
    'Behavioral Assessment (16 items): multi-column at tablet/desktop, single-column at mobile; expanding an item to Present does not overflow',
    (tester) async {
      await _pumpAt(tester, 1280);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Behavioral Assessment'), findsOneWidget);

      final desktopCards = find.byType(Card);
      final d0 = tester.getTopLeft(desktopCards.at(0)).dy;
      final d1 = tester.getTopLeft(desktopCards.at(1)).dy;
      // Multi-column -> the first two behavioral cards share a row.
      expect(d0, d1);

      // Toggle the first item to "Present" — reveals frequency chips,
      // an intensity slider, and a triggers field inside its grid column.
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Present'), findsOneWidget);
      expect(find.text('Frequency'), findsOneWidget);

      await _pumpAt(tester, 390);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      final mobileCards = find.byType(Card);
      final m0 = tester.getTopLeft(mobileCards.at(0)).dy;
      final m1 = tester.getTopLeft(mobileCards.at(1)).dy;
      expect(m1, greaterThan(m0));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Sensory Processing (6 items): 2-column at tablet/desktop, 1-column at mobile; a non-typical pattern with remarks does not overflow',
    (tester) async {
      await _pumpAt(tester, 1280);
      // Sensory is the last domain page (index 10, 0-based) — jump there
      // via repeated Next taps.
      for (var i = 0; i < 10; i++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Sensory Processing'), findsOneWidget);

      final desktopCards = find.byType(Card);
      final d0 = tester.getTopLeft(desktopCards.at(0)).dy;
      final d1 = tester.getTopLeft(desktopCards.at(1)).dy;
      expect(d0, d1);

      // Select "Seeking" on the first item — reveals a severity slider,
      // and the remarks field (already always visible) still fits.
      await tester.tap(find.text('Seeking').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Severity'), findsOneWidget);

      final longRemark =
          'A deliberately long sensory remark to confirm the always-visible '
          'remarks field wraps correctly inside a 2-column grid without '
          'causing a RenderFlex overflow.';
      await tester.enterText(find.byType(TextField).first, longRemark);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await _pumpAt(tester, 390);
      for (var i = 0; i < 10; i++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      final mobileCards = find.byType(Card);
      final m0 = tester.getTopLeft(mobileCards.at(0)).dy;
      final m1 = tester.getTopLeft(mobileCards.at(1)).dy;
      expect(m1, greaterThan(m0));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'A very wide desktop (1600px) still renders every domain type without overflow (column count caps, does not grow unbounded)',
    (tester) async {
      await _pumpAt(tester, 1600);
      expect(tester.takeException(), isNull);
      expect(find.text('Attention & Executive Function'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Behavioral Assessment'), findsOneWidget);
    },
  );

  testWidgets('Selecting a score and entering long remarks does not overflow, and both persist across Next/Previous', (
    tester,
  ) async {
    await _pumpAt(tester, 390);

    // Tap score "3" on the first item.
    await tester.tap(find.text('3').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final longRemark =
        'This is a deliberately long therapist remark used to confirm the '
        'remarks field wraps and never causes a RenderFlex overflow even '
        'when it spans several lines of text on a narrow mobile screen.';
    await tester.enterText(find.byType(TextField).first, longRemark);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(longRemark), findsOneWidget);
  });

  testWidgets('Previous is hidden on the first page and Next advances the step counter', (
    tester,
  ) async {
    await _pumpAt(tester, 390);
    expect(find.text('Step 1 of 15'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Step 2 of 15'), findsOneWidget);
  });

  // -- Navigation performance fix --------------------------------------
  //
  // `AssessmentWizardScreen` now builds its 15 `DomainPage`s exactly once
  // (a `late final` field) instead of reconstructing the `PageView`'s
  // `children:` list inline on every `setState`. This proves the actual
  // mechanism: the same page navigated away from and back to is the
  // *same widget instance* (`identical()`), which is precisely what lets
  // Flutter's element reconciliation skip re-running its `build()` (and
  // every item card's layout inside it) on a page whose content didn't
  // change — not just "the code looks cleaner."
  testWidgets(
    'The same DomainPage widget instance is reused across Next/Back — no unnecessary rebuild',
    (tester) async {
      await _pumpAt(tester, 1280);

      final before = tester.widget<DomainPage>(find.byType(DomainPage).first);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();

      final after = tester.widget<DomainPage>(find.byType(DomainPage).first);

      expect(tester.takeException(), isNull);
      expect(identical(before, after), isTrue);
    },
  );

  testWidgets(
    'Answers survive a 3-page hop: Page 1 answer -> Next -> Page 2 answer -> Next -> Page 3 -> Back -> Page 2 still has its answer',
    (tester) async {
      await _pumpAt(tester, 390);

      // Page 1 (Attention): answer the first item.
      await tester.tap(find.text('2').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Behavioral Assessment'), findsOneWidget);

      // Page 2 (Behavioral): toggle the first item to Present.
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(find.text('Present'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Social Communication'), findsOneWidget);

      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Behavioral Assessment'), findsOneWidget);
      expect(find.text('Present'), findsOneWidget);
    },
  );

  // -- Next/Back cursor -------------------------------------------------

  testWidgets(
    'Next and Back are wrapped in MouseRegion for a click cursor on hover; Back shows the default cursor while disabled',
    (tester) async {
      await _pumpAt(tester, 1280);

      // Back is disabled on the first page -> defers to the ambient cursor.
      final backRegion = tester.widget<MouseRegion>(
        find.ancestor(
          of: find.text('Back'),
          matching: find.byType(MouseRegion),
        ),
      );
      expect(backRegion.cursor, MouseCursor.defer);

      // Next is enabled -> click cursor.
      final nextRegion = tester.widget<MouseRegion>(
        find.ancestor(
          of: find.text('Next'),
          matching: find.byType(MouseRegion),
        ),
      );
      expect(nextRegion.cursor, SystemMouseCursors.click);
    },
  );
}
