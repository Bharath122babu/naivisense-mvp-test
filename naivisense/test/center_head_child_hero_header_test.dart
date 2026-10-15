// Coverage for the Centre Head Child Report header — "Seamless Band",
// corrected per user feedback on the first cut: no Admin View badge, the
// child's name sits beside the back arrow (not below it) at every scroll
// position, no rounded corners (flat, edge-to-edge), and equal-width tabs
// that all fit at 390px (matching `_mobileTabs` in
// `admin_child_report_screen.dart`, where "History & Alerts" is shortened
// to "History" specifically to make that fit).
//
// Implemented A ("Tight Row, Small Icon") + C ("Compact & Data-Safe")
// hybrid: the back button is now a wrapped translucent circular chip (not
// a bare icon), a first-initial circular avatar sits at the trailing end
// of the identity row, and the meta line (age/severity/diagnosis) is one
// plain dot-separated `Text` — no pills, no chips — with a "+N" tail for
// diagnoses beyond the first 2.
// - Mobile (<600px): identity (back/name/age/severity/diagnosis) and the
//   tab dock share **one** continuous gradient `Container` — no stat
//   cards, no badge, no separate white tab sheet. The child's name is a
//   *single* `Text` beside the arrow; only its font size steps down on
//   collapse (no large translate, since expanded/collapsed positions are
//   both "beside the arrow"). The back button, avatar, and the tab row
//   itself never fade, so the collapsed bar always reads "back + name +
//   avatar" with tabs still reachable.
// - Tablet/desktop-adjacent (>=600px, still `_buildCompactLayout`): the
//   previous collapsing-gradient hero is unchanged — dual `Text`
//   crossfade, rounded corners, its own separate tab sheet (covered by
//   `center_head_child_report_ui_test.dart`), diagnosis pills untouched.
//   This A+C pass was mobile-only.
// No provider/route/backend changes.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/features/center_head/widgets/child_hero_app_bar.dart';

// -- Fixtures ----------------------------------------------------------

const _testTabs = [
  Tab(text: 'Overview'),
  Tab(text: 'Progress'),
  Tab(text: 'Plans'),
  Tab(text: 'History'),
];

ChildModel _child({
  String name = 'Aarav Sharma',
  int ageYears = 6,
  List<String> diagnosis = const ['Speech Delay'],
  String severity = 'moderate',
}) {
  return ChildModel(
    id: 'c1',
    name: name,
    ageYears: ageYears,
    diagnosis: diagnosis,
    severity: severity,
    centerId: 'center1',
    therapists: const [],
    parentId: 'p1',
  );
}

Future<void> _pumpAt(WidgetTester tester, double width, ChildModel child) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: DefaultTabController(
        length: _testTabs.length,
        child: Scaffold(
          body: CustomScrollView(
            slivers: [
              ChildHeroAppBar(child: child, tabs: _testTabs),
              const SliverToBoxAdapter(child: SizedBox(height: 800)),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// A much taller trailing sliver than `_pumpAt` uses, so the list is
/// genuinely scrollable and a drag actually shrinks the pinned header
/// instead of being a no-op (a short list fits entirely inside the tall
/// test viewport with nothing left to scroll).
Future<void> _pumpScrollableAt(WidgetTester tester, double width, ChildModel child) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: DefaultTabController(
        length: _testTabs.length,
        child: Scaffold(
          body: CustomScrollView(
            slivers: [
              ChildHeroAppBar(child: child, tabs: _testTabs),
              const SliverToBoxAdapter(child: SizedBox(height: 3000)),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // -- Mobile: Seamless Band + Large-Title Morph ---------------------------

  group('ChildHeroAppBar — mobile (Seamless Band + Large-Title Morph)', () {
    testWidgets('Renders name, one dot-separated meta line, the avatar, and the tab row, expanded — no stat cards', (
      tester,
    ) async {
      await _pumpAt(tester, 390, _child());

      expect(tester.takeException(), isNull);
      // Exactly one copy of the name — the whole point of the morph is
      // that there is no second, crossfading copy.
      expect(find.text('Aarav Sharma'), findsOneWidget);
      // Age/severity/diagnosis render as one plain dot-separated line —
      // no separate pills/chips for any of the three.
      expect(find.text('6 years · Moderate · Speech Delay'), findsOneWidget);
      expect(find.text('Admin View'), findsNothing);
      // First-initial avatar at the trailing end of the identity row.
      expect(find.byType(CircleAvatar), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
      // The tab dock is part of this same header now — no stat cards
      // anywhere (Sessions/Alerts/Team are gone entirely).
      expect(find.byType(TabBar), findsOneWidget);
      expect(find.text('Overview'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      expect(find.text('SESSIONS'), findsNothing);
      expect(find.text('ALERTS'), findsNothing);
      expect(find.text('TEAM'), findsNothing);
      // No floating white identity card — `Material` still appears
      // (Scaffold canvas, back button/tab ink response) but nothing
      // elevated the way the old floating card (`elevation: 10`) was.
      expect(find.byWidgetPredicate((w) => w is Material && w.elevation > 0), findsNothing);
    });

    testWidgets('Back button is wrapped in a translucent rounded-square chip, not a bare icon', (tester) async {
      await _pumpAt(tester, 390, _child());
      expect(tester.takeException(), isNull);

      expect(find.byType(BackButton), findsOneWidget);
      final chip = tester.widget<Container>(
        find.ancestor(of: find.byType(BackButton), matching: find.byType(Container)).first,
      );
      final decoration = chip.decoration as BoxDecoration;
      expect(decoration.shape, BoxShape.rectangle);
      expect((decoration.borderRadius as BorderRadius).topLeft.x, greaterThan(0));
      // Compact ~34px visual footprint, not a default 48px Material tap
      // target box.
      expect(chip.constraints?.maxWidth, 34);
      expect(chip.constraints?.maxHeight, 34);
    });

    testWidgets('The tab row lives inside the same gradient Container as identity — no separate white sheet', (
      tester,
    ) async {
      await _pumpAt(tester, 390, _child());
      expect(tester.takeException(), isNull);

      final tabBarFinder = find.byType(TabBar);
      final heroFinder = find.byKey(const Key('heroGradientClip'));
      // The TabBar is a descendant of the one gradient `Container` the
      // hero itself is keyed by — same surface, not a second container.
      expect(find.descendant(of: heroFinder, matching: tabBarFinder), findsOneWidget);

      final tabBar = tester.widget<TabBar>(tabBarFinder);
      expect(tabBar.indicatorColor, Colors.white);
      expect(tabBar.labelColor, Colors.white);
      // Equal-width, not scrollable — all 4 tabs fit at 390px with no
      // horizontal overflow.
      expect(tabBar.isScrollable, isFalse);
    });

    testWidgets('Tapping a tab switches the selected index', (tester) async {
      await _pumpAt(tester, 390, _child());

      final controller = DefaultTabController.of(tester.element(find.byType(TabBar)));
      expect(controller.index, 0);

      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();

      expect(controller.index, 1);
    });

    testWidgets('The name is one element that scales and translates on scroll, not a crossfading pair', (tester) async {
      final child = _child();
      await _pumpScrollableAt(tester, 390, child);

      // Exactly one `Text` for the name before scrolling…
      expect(find.text('Aarav Sharma'), findsOneWidget);
      final beforeStyle = tester.widget<Text>(find.text('Aarav Sharma')).style!;
      final beforePos = tester.getTopLeft(find.text('Aarav Sharma'));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // …and still exactly one after scrolling past the hero's own
      // maxExtent — the same element moved and shrank, no second copy
      // appeared.
      expect(find.text('Aarav Sharma'), findsOneWidget);
      final afterStyle = tester.widget<Text>(find.text('Aarav Sharma')).style!;
      final afterPos = tester.getTopLeft(find.text('Aarav Sharma'));

      expect(afterStyle.fontSize, lessThan(beforeStyle.fontSize!));
      expect(afterPos, isNot(equals(beforePos)));
    });

    testWidgets('Back button, avatar and the tab row stay visible at every scroll position', (tester) async {
      final child = _child();
      await _pumpScrollableAt(tester, 390, child);

      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byType(CircleAvatar), findsOneWidget);
      expect(find.byType(TabBar), findsOneWidget);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();

      // Collapsed: "back + name + avatar", tabs still reachable, no
      // Admin View badge anywhere, and nothing jumped out of view.
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(find.byType(CircleAvatar), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
      expect(find.byType(TabBar), findsOneWidget);
      expect(find.text('Admin View'), findsNothing);
    });

    testWidgets('Collapsed: back button sits a deliberate ~4px lower than the avatar/name center, not independently jumping', (
      tester,
    ) async {
      final child = _child();
      await _pumpScrollableAt(tester, 390, child);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final backCenter = tester.getCenter(find.byType(BackButton)).dy;
      final avatarCenter = tester.getCenter(find.byType(CircleAvatar)).dy;
      // The back chip rests a fixed ~4px lower than the avatar/name's own
      // center (a deliberate "sit a little lower" nudge) — not 0, but a
      // small, constant, intentional gap rather than an independent jump.
      expect(backCenter - avatarCenter, closeTo(4, 0.5));
    });

    testWidgets('Meta line (age/severity/diagnosis) fades out once collapsed', (tester) async {
      final child = _child();
      await _pumpScrollableAt(tester, 390, child);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final metaOpacity = tester.widget<Opacity>(
        find.ancestor(of: find.text('6 years · Moderate · Speech Delay'), matching: find.byType(Opacity)).first,
      );
      expect(metaOpacity.opacity, 0.0);
    });

    testWidgets('An empty diagnosis list shows age and severity only, no crash', (tester) async {
      await _pumpAt(tester, 390, _child(diagnosis: const []));

      expect(tester.takeException(), isNull);
      expect(find.text('6 years · Moderate'), findsOneWidget);
    });

    testWidgets('The gradient is flat, edge-to-edge — no rounded corners at any scroll position', (tester) async {
      await _pumpScrollableAt(tester, 390, _child());
      expect(tester.takeException(), isNull);

      BorderRadius radiusOf() {
        final container = tester.widget<Container>(find.byKey(const Key('heroGradientClip')));
        final decoration = container.decoration as BoxDecoration;
        return decoration.borderRadius as BorderRadius;
      }

      expect(radiusOf().bottomLeft.x, 0);
      expect(radiusOf().bottomRight.x, 0);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(radiusOf().bottomLeft.x, 0);
      expect(radiusOf().bottomRight.x, 0);
    });

    for (final width in [390.0, 412.0]) {
      testWidgets('Renders without overflow at ${width.toInt()}px', (tester) async {
        await _pumpAt(tester, width, _child());
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('A long child name does not overflow the header', (tester) async {
      await _pumpAt(tester, 390, _child(name: 'Alexandria Priyamvada Venkataraghavan-Fernandes'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Many long diagnosis entries stay one line (ellipsis), never overflow', (tester) async {
      await _pumpAt(
        tester,
        390,
        _child(
          diagnosis: const [
            'Autism Spectrum Disorder',
            'Attention Deficit Hyperactivity Disorder',
            'Speech and Language Delay',
            'Sensory Processing Disorder',
          ],
        ),
      );
      expect(tester.takeException(), isNull);

      final meta = tester.widget<Text>(
        find.textContaining('years · Moderate · Autism Spectrum Disorder').first,
      );
      expect(meta.maxLines, 1);
      expect(meta.overflow, TextOverflow.ellipsis);
    });

    testWidgets('More than 2 diagnoses show the first 2 plus a "+N" tail, as one plain line — the approved C handling', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        390,
        _child(diagnosis: const ['Autism Spectrum Disorder', 'ADHD', 'Speech Delay', 'Sensory Processing']),
      );
      expect(tester.takeException(), isNull);
      // 4 diagnoses total → first 2 shown, "+2" tail — one dot-separated
      // line, no pills/chips.
      expect(
        find.text('6 years · Moderate · Autism Spectrum Disorder · ADHD +2'),
        findsOneWidget,
      );
      expect(find.text('Speech Delay'), findsNothing);
      expect(find.text('Sensory Processing'), findsNothing);
      expect(find.text('+2 more'), findsNothing);
    });

    testWidgets('The "+N" count is calculated from the real diagnosis list, not hardcoded', (tester) async {
      await _pumpAt(
        tester,
        390,
        _child(diagnosis: const ['Autism Spectrum Disorder', 'ADHD', 'Speech Delay']),
      );
      expect(tester.takeException(), isNull);
      // 3 diagnoses total → first 2 shown, "+1" tail.
      expect(
        find.text('6 years · Moderate · Autism Spectrum Disorder · ADHD +1'),
        findsOneWidget,
      );
    });
  });

  // -- Tablet/desktop-adjacent: unchanged crossfade hero -------------------

  group('ChildHeroAppBar — tablet/desktop-adjacent (unchanged)', () {
    for (final width in [768.0, 1280.0]) {
      testWidgets('Renders without overflow at ${width.toInt()}px', (tester) async {
        await _pumpAt(tester, width, _child());
        expect(tester.takeException(), isNull);
      });

      testWidgets('Shows name, age, severity and diagnosis at ${width.toInt()}px', (tester) async {
        await _pumpAt(tester, width, _child(severity: 'severe', diagnosis: const ['Speech Delay', 'ADHD']));
        expect(tester.takeException(), isNull);
        expect(find.text('Aarav Sharma'), findsWidgets);
        expect(find.text('Severe'), findsOneWidget);
        expect(find.text('Speech Delay'), findsOneWidget);
        expect(find.text('ADHD'), findsOneWidget);
      });
    }

    testWidgets('The gradient still ends in a rounded bottom edge when expanded, not a flat cut', (tester) async {
      await _pumpAt(tester, 768, _child());

      expect(tester.takeException(), isNull);
      final container = tester.widget<Container>(find.byKey(const Key('heroGradientClip')));
      final decoration = container.decoration as BoxDecoration;
      final radius = decoration.borderRadius as BorderRadius;
      expect(radius.bottomLeft.x, greaterThan(0));
      expect(radius.bottomRight.x, greaterThan(0));
    });

    testWidgets('No TabBar inside ChildHeroAppBar itself at tablet width — it keeps its own separate sheet', (
      tester,
    ) async {
      await _pumpAt(tester, 768, _child());
      expect(tester.takeException(), isNull);
      expect(find.byType(TabBar), findsNothing);
    });

    testWidgets('Scrolling past the hero still collapses it to just the child name (dual-text crossfade, unchanged)', (
      tester,
    ) async {
      final child = _child();
      await _pumpScrollableAt(tester, 768, child);
      expect(tester.takeException(), isNull);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(BackButton), findsOneWidget);

      final expandedOpacity = tester.widget<Opacity>(
        find.ancestor(of: find.text('Moderate'), matching: find.byType(Opacity)).first,
      );
      expect(expandedOpacity.opacity, 0.0);

      final collapsedNameOpacity = tester.widget<Opacity>(
        find.ancestor(of: find.text('Aarav Sharma'), matching: find.byType(Opacity)).last,
      );
      expect(collapsedNameOpacity.opacity, 1.0);
    });
  });
}
