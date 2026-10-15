// Coverage for the redesigned Centre Head "Parent Management" section:
// `ParentsSection` (search added this turn — client-side over the
// already-fetched `GET /users/staff?role=parent` and `GET /children`
// lists, no new endpoint) and `ParentAdminCard` (restyled to the same
// compact card language as Children/Therapist Management — bordered
// surface, no stacked Dividers, linked children moved into a tinted
// sub-panel). Same fields, same expand/collapse interaction for the
// children list — no parent detail screen exists, so none was invented;
// the card's own expand/collapse remains the "see everything" affordance.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/features/center_head/widgets/parent_admin_card.dart';
import 'package:naivisense/features/center_head/widgets/parents_section.dart';

UserModel _parent({
  required String id,
  required String name,
  String phone = '98765 43210',
  String? email,
  bool isActive = true,
}) {
  return UserModel(
    id: id,
    name: name,
    phone: phone,
    role: 'parent',
    isActive: isActive,
    email: email,
  );
}

ChildModel _child({
  required String id,
  required String name,
  required String parentId,
  String severity = 'mild',
  List<String> diagnosis = const ['Speech Delay'],
}) {
  return ChildModel(
    id: id,
    name: name,
    ageYears: 6,
    diagnosis: diagnosis,
    severity: severity,
    centerId: 'center1',
    therapists: const [],
    parentId: parentId,
  );
}

final _parents = [
  _parent(id: 'p1', name: 'Priya Sharma', email: 'priya@example.com'),
  _parent(id: 'p2', name: 'Kavitha Menon'),
  _parent(id: 'p3', name: 'Ramesh Reddy', isActive: false),
];

final _children = [
  _child(id: 'c1', name: 'Aarav Sharma', parentId: 'p1', severity: 'moderate'),
  _child(id: 'c2', name: 'Ishaan Sharma', parentId: 'p1', severity: 'mild'),
  _child(id: 'c3', name: 'Rohan Sharma', parentId: 'p1', severity: 'severe'),
  _child(id: 'c4', name: 'Meera Krishnan', parentId: 'p2', severity: 'mild'),
  // p3 (Ramesh Reddy) has no children.
];

Future<void> _pumpAt(
  WidgetTester tester,
  double width,
  AsyncValue<List<UserModel>> parents, {
  AsyncValue<List<ChildModel>>? children,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ParentsSection(
              parents: parents,
              children: children ?? AsyncValue.data(_children),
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
    testWidgets(
      'ParentsSection renders without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width, AsyncValue.data(_parents));
        expect(tester.takeException(), isNull);
        expect(find.text('Priya Sharma'), findsOneWidget);
      },
    );
  }

  testWidgets('Mobile renders a single-column grid', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data(_parents));
    expect(tester.takeException(), isNull);
    final grid = tester.widget<SliverMasonryGrid>(find.byType(SliverMasonryGrid));
    final delegate = grid.gridDelegate as SliverSimpleGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 1);

    // Mobile is always 1 column here (no row-neighbor to align height
    // with), so cards should skip their row-alignment placeholder rows.
    final cards = tester.widgetList<ParentAdminCard>(find.byType(ParentAdminCard));
    expect(cards.every((c) => c.compact), isTrue);
  });

  testWidgets('Tablet renders a 2-column grid', (tester) async {
    await _pumpAt(tester, 768, AsyncValue.data(_parents));
    expect(tester.takeException(), isNull);
    final grid = tester.widget<SliverMasonryGrid>(find.byType(SliverMasonryGrid));
    final delegate = grid.gridDelegate as SliverSimpleGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 2);
  });

  testWidgets('Desktop renders a 3-column grid', (tester) async {
    await _pumpAt(tester, 1280, AsyncValue.data(_parents));
    expect(tester.takeException(), isNull);
    final grid = tester.widget<SliverMasonryGrid>(find.byType(SliverMasonryGrid));
    final delegate = grid.gridDelegate as SliverSimpleGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);
  });

  testWidgets('Shows the parent count summary line', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data(_parents));
    expect(tester.takeException(), isNull);
    expect(find.text('3 parents at your centre'), findsOneWidget);
  });

  testWidgets('Search filters by parent name (client-side, no new fetch)', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_parents));
    await tester.enterText(find.byType(TextField), 'Priya');
    await tester.pumpAndSettle();

    expect(find.text('Priya Sharma'), findsOneWidget);
    expect(find.text('Kavitha Menon'), findsNothing);
    expect(find.text('Ramesh Reddy'), findsNothing);
  });

  testWidgets('Search also matches on phone', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data([
      _parent(id: 'p9', name: 'Unique Parent', phone: '11122 33344'),
      ..._parents,
    ]));
    await tester.enterText(find.byType(TextField), '11122');
    await tester.pumpAndSettle();

    expect(find.text('Unique Parent'), findsOneWidget);
    expect(find.text('Priya Sharma'), findsNothing);
  });

  testWidgets('Search also matches on email', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data(_parents));
    await tester.enterText(find.byType(TextField), 'priya@example');
    await tester.pumpAndSettle();

    expect(find.text('Priya Sharma'), findsOneWidget);
    expect(find.text('Kavitha Menon'), findsNothing);
  });

  testWidgets('Search also matches on linked child name', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data(_parents));
    await tester.enterText(find.byType(TextField), 'Meera');
    await tester.pumpAndSettle();

    expect(find.text('Kavitha Menon'), findsOneWidget);
    expect(find.text('Priya Sharma'), findsNothing);
  });

  testWidgets('No-match search shows a clean empty state, not an error', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_parents));
    await tester.enterText(find.byType(TextField), 'Nonexistent Parent');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('No parents match "Nonexistent Parent"'), findsOneWidget);
  });

  testWidgets('Shows a clean empty state when there are no parents at all', (
    tester,
  ) async {
    await _pumpAt(tester, 390, const AsyncValue.data([]));
    expect(tester.takeException(), isNull);
    expect(find.text('No parents registered yet'), findsOneWidget);
  });

  testWidgets('Shows an error state on failure', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.error('network error', StackTrace.empty));
    expect(tester.takeException(), isNull);
    expect(find.text('Something went wrong. Please try again or contact support.'), findsOneWidget);
    expect(find.text('network error'), findsNothing);
  });

  testWidgets('Shows a loading state while children are still loading', (
    tester,
  ) async {
    // The section's own loading indicator animates indefinitely, so this
    // uses a single `pump()` (not `pumpAndSettle()`, which would time out
    // waiting for an animation that never stops).
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ParentsSection(
                parents: AsyncValue.data(_parents),
                children: const AsyncValue.loading(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  // -- ParentAdminCard field coverage --------------------------------------

  testWidgets('Card shows name, phone, email, active status', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data(_parents));
    expect(tester.takeException(), isNull);

    expect(find.text('Priya Sharma'), findsOneWidget);
    expect(find.text('98765 43210'), findsWidgets);
    expect(find.text('priya@example.com'), findsOneWidget);
    expect(find.text('Active'), findsNWidgets(2)); // Priya + Kavitha
    expect(find.text('Inactive'), findsOneWidget); // Ramesh
  });

  testWidgets('Tablet: a parent with no email shows no email row, but still reserves its height', (
    tester,
  ) async {
    // Non-mobile keeps the row-alignment placeholder — real neighbors
    // exist in the same masonry-grid row there.
    await _pumpAt(tester, 768, AsyncValue.data(_parents));
    expect(tester.takeException(), isNull);

    final visibilities = tester
        .widgetList<Visibility>(find.byKey(const Key('email-visibility')))
        .toList();
    expect(visibilities, hasLength(3)); // Priya, Kavitha, Ramesh
    expect(visibilities.where((v) => v.visible).length, 1); // only Priya has one
  });

  testWidgets('Mobile: a parent with no email shows no email row and reserves no space for it', (
    tester,
  ) async {
    // Mobile (`compact`) is always alone in its own row — no neighbor to
    // align height with — so the placeholder is skipped entirely rather
    // than reserved-but-invisible.
    await _pumpAt(tester, 390, AsyncValue.data(_parents));
    expect(tester.takeException(), isNull);

    final visibilities = tester
        .widgetList<Visibility>(find.byKey(const Key('email-visibility')))
        .toList();
    expect(visibilities, hasLength(1)); // only Priya has an email row at all
    expect(visibilities.single.visible, isTrue);
  });

  testWidgets('A parent with no children shows the fallback line', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_parents));
    expect(tester.takeException(), isNull);
    expect(find.text('No children enrolled'), findsOneWidget); // Ramesh only
  });

  testWidgets('Shows only the first 2 children, with a "+N more" expand toggle', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_parents));
    expect(tester.takeException(), isNull);

    expect(find.text('Aarav Sharma'), findsOneWidget);
    expect(find.text('Ishaan Sharma'), findsOneWidget);
    expect(find.text('Rohan Sharma'), findsNothing);
    expect(find.text('+1 more'), findsOneWidget);

    await tester.tap(find.text('+1 more'));
    await tester.pumpAndSettle();

    expect(find.text('Rohan Sharma'), findsOneWidget);
    expect(find.text('Show less'), findsOneWidget);
  });

  testWidgets('Each linked child shows its own severity badge', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_parents));
    expect(tester.takeException(), isNull);
    expect(find.text('Moderate'), findsOneWidget);
    expect(find.text('Mild'), findsWidgets);
  });

  testWidgets('A parent with a long name and full caseload does not overflow at any width', (
    tester,
  ) async {
    final dense = [
      _parent(
        id: 'p9',
        name: 'Mrs. Extremely Long Parent Guardian Name',
        email: 'a.very.long.email.address@example-domain.com',
      ),
    ];
    final denseChildren = List.generate(
      5,
      (i) => _child(
        id: 'c$i',
        name: 'Child Number $i With A Long Name',
        parentId: 'p9',
        severity: i.isEven ? 'severe' : 'mild',
        diagnosis: const ['Speech Delay', 'ASD'],
      ),
    );
    for (final width in [390.0, 768.0, 1280.0]) {
      await _pumpAt(tester, width, AsyncValue.data(dense), children: AsyncValue.data(denseChildren));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'Cards with 0, exactly 2, and more than 2 children all render the same collapsed height',
    (tester) async {
      final parents = [
        _parent(id: 'p10', name: 'No Children Parent'),
        _parent(id: 'p11', name: 'Two Children Parent'),
        _parent(id: 'p12', name: 'Three Children Parent'),
      ];
      final children = [
        _child(id: 'c10', name: 'Kabir Singh', parentId: 'p11', severity: 'moderate', diagnosis: const ['ADHD']),
        _child(id: 'c11', name: 'Diya Patel', parentId: 'p11', severity: 'mild', diagnosis: const ['ASD']),
        _child(id: 'c12', name: 'Zoya Khan', parentId: 'p12', severity: 'severe', diagnosis: const ['Speech Delay']),
        _child(id: 'c13', name: 'Rehan Ali', parentId: 'p12', severity: 'mild', diagnosis: const ['ADHD']),
        _child(id: 'c14', name: 'Sara Iyer', parentId: 'p12', severity: 'moderate', diagnosis: const ['ASD']),
      ];

      await _pumpAt(tester, 1280, AsyncValue.data(parents), children: AsyncValue.data(children));
      expect(tester.takeException(), isNull);

      final cards = find.byType(ParentAdminCard);
      expect(cards, findsNWidgets(3));

      final heightWithZero = tester.getSize(cards.at(0)).height;
      final heightWithTwo = tester.getSize(cards.at(1)).height;
      final heightWithMore = tester.getSize(cards.at(2)).height;
      // A 1px tolerance for text-layout rounding between independently
      // laid-out `Text` widgets — not a real visual gap. The >2 case's
      // "+N more" link now occupies the same reserved height the other
      // two only fill with an invisible placeholder.
      expect(heightWithZero, closeTo(heightWithTwo, 1.0));
      expect(heightWithMore, closeTo(heightWithTwo, 1.0));
    },
  );
}
