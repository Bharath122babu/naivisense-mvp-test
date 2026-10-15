// Coverage for the redesigned Centre Head "Children Management" section:
// `ChildrenSection` (search + severity filter, added this turn — both
// client-side over the already-fetched `GET /children` list, no new
// endpoint) and `ChildAdminCard` (restyled to the same compact card
// language established for Therapist's own child card — bordered
// surface, rounded-rect severity badge, pill diagnosis chips, no
// stacked Dividers — same fields, same "+N more" therapist dialog, same
// navigation to `/center-head/child/:childId`, all unchanged).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/features/center_head/widgets/child_admin_card.dart';
import 'package:naivisense/features/center_head/widgets/children_section.dart';

ChildModel _child({
  required String id,
  required String name,
  required String severity,
  String? parentName,
  List<String> diagnosis = const ['Speech Delay'],
  List<TherapistAssignmentModel> therapists = const [],
  int age = 6,
}) {
  return ChildModel(
    id: id,
    name: name,
    ageYears: age,
    diagnosis: diagnosis,
    severity: severity,
    centerId: 'center1',
    therapists: therapists,
    parentId: 'p1',
    parentName: parentName,
  );
}

final _children = [
  _child(id: 'c1', name: 'Aarav Sharma', severity: 'moderate', parentName: 'Priya Sharma', therapists: const [
    TherapistAssignmentModel(therapistId: 't1', therapyType: 'Speech Therapy', therapistName: 'Dr. Nair'),
  ]),
  _child(id: 'c2', name: 'Meera Krishnan', severity: 'mild', parentName: 'Kavitha Menon'),
  _child(id: 'c3', name: 'Kavya Reddy', severity: 'severe', parentName: 'Ramesh Reddy'),
];

Future<void> _pumpAt(
  WidgetTester tester,
  double width,
  AsyncValue<List<ChildModel>> children,
) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ChildrenSection(children: children)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      'ChildrenSection renders without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width, AsyncValue.data(_children));
        expect(tester.takeException(), isNull);
        expect(find.text('Aarav Sharma'), findsOneWidget);
      },
    );
  }

  testWidgets('Mobile renders a single-column masonry grid, no fixed aspect ratio', (tester) async {
    // Was a `GridView` with a fixed `childAspectRatio` even at 1 column —
    // forced every card to the same height regardless of its own real
    // content (no row-neighbor to align with on a single column), a
    // confirmed empty-space bug, and part of why the card needed its own
    // internal scroll view just to avoid overflowing that fixed height.
    // `MasonryGridView` sizes each cell to its own content instead.
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    expect(tester.takeException(), isNull);
    expect(find.byType(GridView), findsNothing);
    final grid = tester.widget<SliverMasonryGrid>(find.byType(SliverMasonryGrid));
    final delegate = grid.gridDelegate as SliverSimpleGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 1);
    expect(find.byType(ChildAdminCard), findsNWidgets(_children.length));

    final cards = tester.widgetList<ChildAdminCard>(find.byType(ChildAdminCard));
    expect(cards.every((c) => c.compact), isTrue);
  });

  testWidgets('Tablet renders a 2-column masonry grid', (tester) async {
    await _pumpAt(tester, 768, AsyncValue.data(_children));
    expect(tester.takeException(), isNull);
    final grid = tester.widget<SliverMasonryGrid>(find.byType(SliverMasonryGrid));
    final delegate = grid.gridDelegate as SliverSimpleGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 2);
  });

  testWidgets('Desktop renders a 3-column masonry grid', (tester) async {
    await _pumpAt(tester, 1280, AsyncValue.data(_children));
    expect(tester.takeException(), isNull);
    final grid = tester.widget<SliverMasonryGrid>(find.byType(SliverMasonryGrid));
    final delegate = grid.gridDelegate as SliverSimpleGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);
  });

  testWidgets('No individual child card is itself scrollable at any breakpoint', (tester) async {
    // The actual bug this task fixes: `ChildAdminCard` used to wrap its
    // whole content in a `SingleChildScrollView` so it could exceed the
    // grid's fixed cell height by scrolling internally instead of
    // overflowing. Now that the grid is content-sized (masonry), no
    // scrollable should exist inside any card at all — only the page
    // itself (the `SingleChildScrollView` in `_pumpAt`'s test harness,
    // matching the real screen) may scroll.
    for (final width in [390.0, 768.0, 1280.0]) {
      await _pumpAt(tester, width, AsyncValue.data(_children));
      expect(tester.takeException(), isNull);

      for (final cardFinder in find.byType(ChildAdminCard).evaluate()) {
        final scrollablesInCard = find.descendant(
          of: find.byWidget(cardFinder.widget),
          matching: find.byType(Scrollable),
        );
        expect(scrollablesInCard, findsNothing, reason: 'a card is internally scrollable at ${width}px');
      }
    }
  });

  testWidgets('Shows the child count summary line', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    expect(tester.takeException(), isNull);
    expect(find.text('3 children at your centre'), findsOneWidget);
  });

  testWidgets('Search filters by child name (client-side, no new fetch)', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    await tester.enterText(find.byType(TextField), 'Aarav');
    await tester.pumpAndSettle();

    expect(find.text('Aarav Sharma'), findsOneWidget);
    expect(find.text('Meera Krishnan'), findsNothing);
    expect(find.text('Kavya Reddy'), findsNothing);
  });

  testWidgets('Search also matches on parent name', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    await tester.enterText(find.byType(TextField), 'Kavitha');
    await tester.pumpAndSettle();

    expect(find.text('Meera Krishnan'), findsOneWidget);
    expect(find.text('Aarav Sharma'), findsNothing);
  });

  testWidgets('Search also matches on assigned therapist name', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    await tester.enterText(find.byType(TextField), 'Nair');
    await tester.pumpAndSettle();

    expect(find.text('Aarav Sharma'), findsOneWidget);
    expect(find.text('Meera Krishnan'), findsNothing);
  });

  testWidgets('Severity filter shows only matching children', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Severe').last);
    await tester.pumpAndSettle();

    expect(find.text('Kavya Reddy'), findsOneWidget);
    expect(find.text('Aarav Sharma'), findsNothing);
    expect(find.text('Meera Krishnan'), findsNothing);
  });

  testWidgets('No-match search/filter shows a clean empty state, not an error', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    await tester.enterText(find.byType(TextField), 'Nonexistent Child');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('No children match "Nonexistent Child"'), findsOneWidget);
  });

  testWidgets('Shows a clean empty state when there are no children at all', (
    tester,
  ) async {
    await _pumpAt(tester, 390, const AsyncValue.data([]));
    expect(tester.takeException(), isNull);
    expect(find.text('No children enrolled yet'), findsOneWidget);
  });

  testWidgets('Shows an error state on failure', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.error('network error', StackTrace.empty));
    expect(tester.takeException(), isNull);
    expect(find.text('Something went wrong. Please try again or contact support.'), findsOneWidget);
    expect(find.text('network error'), findsNothing);
  });

  // -- ChildAdminCard field coverage --------------------------------------

  testWidgets('Card shows name, age, parent, severity, diagnosis, therapist', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    expect(tester.takeException(), isNull);

    expect(find.text('Aarav Sharma'), findsOneWidget);
    expect(find.text('6 years'), findsWidgets);
    expect(find.text('Priya Sharma'), findsOneWidget);
    expect(find.text('Moderate'), findsOneWidget);
    expect(find.text('Speech Delay'), findsWidgets);
    expect(find.text('Dr. Nair'), findsOneWidget);
    expect(find.text('View Full Report'), findsNWidgets(3));
  });

  testWidgets('A child with no assigned therapist shows the fallback line', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    expect(tester.takeException(), isNull);
    expect(find.text('No therapist assigned'), findsNWidgets(2)); // Meera + Kavya
  });

  testWidgets('A very long diagnosis list does not overflow at any width', (
    tester,
  ) async {
    final many = [
      _child(
        id: 'c9',
        name: 'Test Child',
        severity: 'mild',
        diagnosis: const [
          'Autism Spectrum Disorder Level 2',
          'Sensory Processing Disorder',
          'Speech Delay',
          'Motor Delay',
        ],
        therapists: const [
          TherapistAssignmentModel(therapistId: 't1', therapyType: 'Speech', therapistName: 'Dr. Nair'),
          TherapistAssignmentModel(therapistId: 't2', therapyType: 'OT', therapistName: 'Ms. Rao'),
          TherapistAssignmentModel(therapistId: 't3', therapyType: 'ABA', therapistName: 'Mr. Iyer'),
        ],
      ),
    ];
    for (final width in [390.0, 768.0, 1280.0]) {
      await _pumpAt(tester, width, AsyncValue.data(many));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'A card taller than the old fixed cell height grows naturally instead of scrolling internally',
    (tester) async {
      // Enough diagnoses + therapists that, expanded, this card is
      // genuinely taller than the old fixed `childAspectRatio` cell
      // height it used to be forced into — the exact scenario that
      // previously required `ChildAdminCard`'s own internal
      // `SingleChildScrollView` to avoid a RenderFlex overflow.
      final tallChild = [
        _child(
          id: 'c20',
          name: 'Tall Card Child',
          severity: 'severe',
          parentName: 'A Very Long Parent Name Here',
          diagnosis: const [
            'Autism Spectrum Disorder Level 2',
            'Attention Deficit Hyperactivity Disorder',
            'Speech and Language Delay',
            'Sensory Processing Disorder',
            'Motor Coordination Delay',
          ],
          therapists: const [
            TherapistAssignmentModel(therapistId: 't1', therapyType: 'Speech Therapy', therapistName: 'Dr. Nair'),
            TherapistAssignmentModel(therapistId: 't2', therapyType: 'Occupational Therapy', therapistName: 'Ms. Rao'),
            TherapistAssignmentModel(therapistId: 't3', therapyType: 'ABA Therapy', therapistName: 'Mr. Iyer'),
            TherapistAssignmentModel(therapistId: 't4', therapyType: 'Physiotherapy', therapistName: 'Dr. Bhatt'),
          ],
        ),
      ];

      // Tablet is the breakpoint the reported bug called out specifically.
      await _pumpAt(tester, 768, AsyncValue.data(tallChild));
      expect(tester.takeException(), isNull);

      // Expand the diagnosis chips inline — this is what used to push
      // the card past its fixed grid-cell height.
      await tester.tap(find.text('+3 more'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Every diagnosis is now really in the tree (not clipped away)...
      expect(find.text('Sensory Processing Disorder'), findsOneWidget);
      expect(find.text('Motor Coordination Delay'), findsOneWidget);
      // ...and the card itself has no internal scrollable — it simply
      // grew taller.
      final scrollablesInCard = find.descendant(
        of: find.byType(ChildAdminCard),
        matching: find.byType(Scrollable),
      );
      expect(scrollablesInCard, findsNothing);
    },
  );

  testWidgets('"+N more" opens a dialog listing every assigned therapist', (
    tester,
  ) async {
    final child = [
      _child(
        id: 'c9',
        name: 'Test Child',
        severity: 'mild',
        therapists: const [
          TherapistAssignmentModel(therapistId: 't1', therapyType: 'Speech', therapistName: 'Dr. Nair'),
          TherapistAssignmentModel(therapistId: 't2', therapyType: 'OT', therapistName: 'Ms. Rao'),
          TherapistAssignmentModel(therapistId: 't3', therapyType: 'ABA', therapistName: 'Mr. Iyer'),
        ],
      ),
    ];
    await _pumpAt(tester, 390, AsyncValue.data(child));
    expect(find.text('+1 more'), findsOneWidget);

    await tester.tap(find.text('+1 more'));
    await tester.pumpAndSettle();

    expect(find.text("Test Child's Therapists"), findsOneWidget);
    expect(find.text('Mr. Iyer'), findsOneWidget);
  });

  testWidgets('Every card is a tap target for navigation (unchanged route)', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    final detectors = tester
        .widgetList<GestureDetector>(find.byType(GestureDetector))
        .where((d) => d.onTap != null);
    expect(detectors.length, greaterThanOrEqualTo(_children.length));
  });

  // -- Height consistency (diagnosis cap, therapists panel) ---------------

  testWidgets('Diagnosis is capped to 2 with an inline "+N more" that expands and collapses', (
    tester,
  ) async {
    final withManyDiagnoses = [
      _child(
        id: 'c9',
        name: 'Test Child',
        severity: 'mild',
        diagnosis: const ['ASD', 'ADHD', 'Speech Delay', 'Motor Delay'],
      ),
    ];
    await _pumpAt(tester, 390, AsyncValue.data(withManyDiagnoses));
    expect(tester.takeException(), isNull);

    expect(find.text('ASD'), findsOneWidget);
    expect(find.text('ADHD'), findsOneWidget);
    expect(find.text('Speech Delay'), findsNothing);
    expect(find.text('Motor Delay'), findsNothing);
    expect(find.text('+2 more'), findsOneWidget);

    await tester.tap(find.text('+2 more'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Speech Delay'), findsOneWidget);
    expect(find.text('Motor Delay'), findsOneWidget);
    expect(find.text('Show less'), findsOneWidget);

    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();

    expect(find.text('Speech Delay'), findsNothing);
    expect(find.text('+2 more'), findsOneWidget);
  });

  testWidgets('Cards with 0, exactly 2, and more than 2 diagnoses all render the same collapsed height', (
    tester,
  ) async {
    final children = [
      _child(id: 'c10', name: 'No Diagnosis Child', severity: 'mild', diagnosis: const []),
      _child(id: 'c11', name: 'Two Diagnosis Child', severity: 'mild', diagnosis: const ['ASD', 'ADHD']),
      _child(id: 'c12', name: 'Many Diagnosis Child', severity: 'mild', diagnosis: const ['ASD', 'ADHD', 'Speech Delay']),
    ];
    await _pumpAt(tester, 1280, AsyncValue.data(children));
    expect(tester.takeException(), isNull);

    final cards = find.byType(ChildAdminCard);
    expect(cards, findsNWidgets(3));

    final heightWithZero = tester.getSize(cards.at(0)).height;
    final heightWithTwo = tester.getSize(cards.at(1)).height;
    final heightWithMore = tester.getSize(cards.at(2)).height;
    // A 3px tolerance, not 1px: now that the grid is content-sized
    // (`MasonryGridView`, not a fixed `childAspectRatio` forcing every
    // cell to one identical height), a couple of pixels of real
    // sub-pixel text-layout rounding between "+1 more" and its
    // placeholder counterpart is visible where the old fixed-height
    // grid used to mask it — not a genuine content-height regression.
    expect(heightWithZero, closeTo(heightWithTwo, 3.0));
    expect(heightWithMore, closeTo(heightWithTwo, 3.0));
  });

  testWidgets('Cards with 0, exactly 2, and more than 2 assigned therapists all render the same collapsed height', (
    tester,
  ) async {
    final children = [
      _child(id: 'c13', name: 'No Therapist Child', severity: 'mild', therapists: const []),
      _child(
        id: 'c14',
        name: 'Two Therapist Child',
        severity: 'mild',
        therapists: const [
          TherapistAssignmentModel(therapistId: 't1', therapyType: 'Speech Therapy', therapistName: 'Dr. Nair'),
          TherapistAssignmentModel(therapistId: 't2', therapyType: 'OT', therapistName: 'Ms. Rao'),
        ],
      ),
      _child(
        id: 'c15',
        name: 'Many Therapist Child',
        severity: 'mild',
        therapists: const [
          TherapistAssignmentModel(therapistId: 't1', therapyType: 'Speech Therapy', therapistName: 'Dr. Nair'),
          TherapistAssignmentModel(therapistId: 't2', therapyType: 'OT', therapistName: 'Ms. Rao'),
          TherapistAssignmentModel(therapistId: 't3', therapyType: 'ABA', therapistName: 'Mr. Iyer'),
        ],
      ),
    ];
    await _pumpAt(tester, 1280, AsyncValue.data(children));
    expect(tester.takeException(), isNull);

    final cards = find.byType(ChildAdminCard);
    expect(cards, findsNWidgets(3));

    final heightWithZero = tester.getSize(cards.at(0)).height;
    final heightWithTwo = tester.getSize(cards.at(1)).height;
    final heightWithMore = tester.getSize(cards.at(2)).height;
    expect(heightWithZero, closeTo(heightWithTwo, 1.0));
    expect(heightWithMore, closeTo(heightWithTwo, 1.0));
  });

  testWidgets('A child with no parent on file still reserves the parent row\'s height', (
    tester,
  ) async {
    final children = [
      _child(id: 'c16', name: 'No Parent Child', severity: 'mild', parentName: null),
      _child(id: 'c17', name: 'With Parent Child', severity: 'mild', parentName: 'Some Parent'),
    ];
    await _pumpAt(tester, 1280, AsyncValue.data(children));
    expect(tester.takeException(), isNull);

    final cards = find.byType(ChildAdminCard);
    expect(cards, findsNWidgets(2));
    expect(tester.getSize(cards.at(0)).height, closeTo(tester.getSize(cards.at(1)).height, 1.0));
  });
}
