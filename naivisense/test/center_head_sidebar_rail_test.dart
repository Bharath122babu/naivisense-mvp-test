// Coverage for the Centre Head Dashboard's hover-to-expand icon rail
// (`CenterHeadSidebarRail`) — Concept 2's sidebar, upgraded per the
// approved "Center Head Dashboard Concepts" canvas: collapsed to icons
// only at rest, expanding on hover (mouse/trackpad) to reveal labels as
// a floating overlay, never resizing the content beside it.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/features/center_head/widgets/center_head_sidebar_rail.dart';

Future<void> _pump(WidgetTester tester, {
  double width = 1280,
  VoidCallback? onCalendar,
  VoidCallback? onPayments,
  VoidCallback? onVerificationQueue,
  VoidCallback? onNotifications,
  VoidCallback? onSettings,
  VoidCallback? onProfile,
  VoidCallback? onLogout,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            Positioned(left: 76, top: 0, right: 0, bottom: 0, child: SizedBox.expand(key: const Key('content'))),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: CenterHeadSidebarRail(
                userName: 'Priya Desai',
                onCalendar: onCalendar ?? () {},
                onPayments: onPayments ?? () {},
                onVerificationQueue: onVerificationQueue ?? () {},
                onNotifications: onNotifications ?? () {},
                onSettings: onSettings ?? () {},
                onProfile: onProfile ?? () {},
                onLogout: onLogout ?? () {},
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<TestGesture> _hoverOverRail(WidgetTester tester) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(gesture.removePointer);
  await gesture.addPointer(location: Offset.zero);
  await tester.pump();
  await gesture.moveTo(tester.getCenter(find.byType(CenterHeadSidebarRail)));
  await tester.pumpAndSettle();
  return gesture;
}

// Taps blank background near the rail's top edge — above the brand row,
// inside its own vertical padding — so it never lands on a real nav
// row's own tappable area, only the tablet tap-to-toggle background
// layer behind everything.
Future<void> _tapRailBackground(WidgetTester tester) async {
  final topLeft = tester.getTopLeft(find.byType(CenterHeadSidebarRail));
  await tester.tapAt(topLeft + const Offset(20, 5));
}

void main() {
  group('CenterHeadSidebarRail — collapsed at rest', () {
    testWidgets('Is collapsed to icons-only width by default', (tester) async {
      await _pump(tester);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(CenterHeadSidebarRail)).width, CenterHeadSidebarRail.collapsedWidth);
    });

    testWidgets('Every nav icon renders even collapsed', (tester) async {
      await _pump(tester);
      expect(find.byIcon(Icons.dashboard_outlined), findsOneWidget);
      expect(find.byIcon(Icons.calendar_month_outlined), findsOneWidget);
      expect(find.byIcon(Icons.payments_outlined), findsOneWidget);
      expect(find.byIcon(Icons.fact_check_outlined), findsOneWidget);
      expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
      expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
      expect(find.byIcon(Icons.logout), findsOneWidget);
    });

    testWidgets('Each item carries a Tooltip so it is identifiable without hover', (tester) async {
      await _pump(tester);
      expect(find.byTooltip('Google Calendar'), findsOneWidget);
      expect(find.byTooltip('Payments'), findsOneWidget);
      expect(find.byTooltip('Verification Queue'), findsOneWidget);
      expect(find.byTooltip('Notifications'), findsOneWidget);
      expect(find.byTooltip('Settings'), findsOneWidget);
      expect(find.byTooltip('My Profile'), findsOneWidget);
      expect(find.byTooltip('Logout'), findsOneWidget);
    });
  });

  group('CenterHeadSidebarRail — hover to expand', () {
    testWidgets('Hovering expands the rail to the full width and reveals labels', (
      tester,
    ) async {
      await _pump(tester);
      await _hoverOverRail(tester);

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(CenterHeadSidebarRail)).width, CenterHeadSidebarRail.expandedWidth);
      expect(find.text('Google Calendar'), findsOneWidget);
      expect(find.text('Payments'), findsOneWidget);
      expect(find.text('Priya Desai'), findsOneWidget);

      // A label being present in the tree isn't enough on its own —
      // `find.text` still finds a widget under `Opacity` even if that
      // opacity is stuck near 0 (exactly the earlier bug: labels
      // technically "there" but visually frozen almost invisible for
      // the whole hover). After settling fully expanded, every label's
      // own Opacity must actually have reached ~1, not just exist.
      final labelOpacity = tester
          .widget<Opacity>(
            find.ancestor(of: find.text('Google Calendar'), matching: find.byType(Opacity)).first,
          )
          .opacity;
      expect(labelOpacity, closeTo(1.0, 0.01));
    });

    testWidgets('Moving the pointer away collapses it again', (tester) async {
      await _pump(tester);
      final gesture = await _hoverOverRail(tester);
      expect(tester.getSize(find.byType(CenterHeadSidebarRail)).width, CenterHeadSidebarRail.expandedWidth);

      await gesture.moveTo(const Offset(900, 900));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(CenterHeadSidebarRail)).width, CenterHeadSidebarRail.collapsedWidth);
    });

    testWidgets('Expanding never resizes content next to it (overlay, not a push)', (
      tester,
    ) async {
      await _pump(tester);
      final contentBefore = tester.getSize(find.byKey(const Key('content')));

      await _hoverOverRail(tester);

      final contentAfter = tester.getSize(find.byKey(const Key('content')));
      expect(contentAfter, contentBefore);
    });
  });

  group('CenterHeadSidebarRail — tablet: tap to toggle (no mouse to hover with)', () {
    testWidgets('Tapping the collapsed rail expands it and reveals labels', (tester) async {
      await _pump(tester, width: 768);
      expect(tester.getSize(find.byType(CenterHeadSidebarRail)).width, CenterHeadSidebarRail.collapsedWidth);

      await _tapRailBackground(tester);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(CenterHeadSidebarRail)).width, CenterHeadSidebarRail.expandedWidth);
      expect(find.text('Google Calendar'), findsOneWidget);
    });

    testWidgets('Tapping the expanded rail again collapses it', (tester) async {
      await _pump(tester, width: 768);
      await _tapRailBackground(tester);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(CenterHeadSidebarRail)).width, CenterHeadSidebarRail.expandedWidth);

      await _tapRailBackground(tester);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(CenterHeadSidebarRail)).width, CenterHeadSidebarRail.collapsedWidth);
    });

    testWidgets('The toggle animates smoothly rather than snapping instantly', (tester) async {
      await _pump(tester, width: 768);

      await _tapRailBackground(tester);
      // First pump: flushes the tap itself and starts the controller's
      // ticker at t=0 (no progress yet). Second, short pump: advances
      // the fake clock mid-animation, not settled — to confirm the
      // width is actually interpolating over time rather than jumping
      // straight to its end value in a single frame.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      final midWidth = tester.getSize(find.byType(CenterHeadSidebarRail)).width;
      expect(tester.takeException(), isNull);
      expect(midWidth, greaterThan(CenterHeadSidebarRail.collapsedWidth));
      expect(midWidth, lessThan(CenterHeadSidebarRail.expandedWidth));

      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(CenterHeadSidebarRail)).width, CenterHeadSidebarRail.expandedWidth);
    });

    testWidgets('Tapping a nav row directly still fires its real action immediately, even collapsed', (
      tester,
    ) async {
      var tapped = false;
      await _pump(tester, width: 768, onPayments: () => tapped = true);
      expect(tester.getSize(find.byType(CenterHeadSidebarRail)).width, CenterHeadSidebarRail.collapsedWidth);

      await tester.tap(find.byIcon(Icons.payments_outlined));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(tapped, isTrue);
    });

    testWidgets('Desktop has no tap-to-toggle background — only hover controls it', (tester) async {
      await _pump(tester); // default width: 1280 (desktop)

      await _tapRailBackground(tester);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(CenterHeadSidebarRail)).width, CenterHeadSidebarRail.collapsedWidth);
    });
  });

  group('CenterHeadSidebarRail — the 6 real actions', () {
    testWidgets('Calendar fires its callback', (tester) async {
      var tapped = false;
      await _pump(tester, onCalendar: () => tapped = true);
      await _hoverOverRail(tester);
      await tester.tap(find.text('Google Calendar'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('Payments fires its callback', (tester) async {
      var tapped = false;
      await _pump(tester, onPayments: () => tapped = true);
      await _hoverOverRail(tester);
      await tester.tap(find.text('Payments'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('Verification Queue fires its callback', (tester) async {
      var tapped = false;
      await _pump(tester, onVerificationQueue: () => tapped = true);
      await _hoverOverRail(tester);
      await tester.tap(find.text('Verification Queue'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('Notifications fires its callback', (tester) async {
      var tapped = false;
      await _pump(tester, onNotifications: () => tapped = true);
      await _hoverOverRail(tester);
      await tester.tap(find.text('Notifications'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('Settings fires its callback', (tester) async {
      var tapped = false;
      await _pump(tester, onSettings: () => tapped = true);
      await _hoverOverRail(tester);
      await tester.tap(find.text('Settings'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('Profile fires its callback', (tester) async {
      var tapped = false;
      await _pump(tester, onProfile: () => tapped = true);
      await _hoverOverRail(tester);
      await tester.tap(find.text('Priya Desai'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('Logout fires its callback', (tester) async {
      var tapped = false;
      await _pump(tester, onLogout: () => tapped = true);
      await _hoverOverRail(tester);
      await tester.tap(find.text('Logout'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('An empty user name falls back to "Centre Head" / "?"', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CenterHeadSidebarRail(
              userName: '',
              onCalendar: () {},
              onPayments: () {},
              onVerificationQueue: () {},
              onNotifications: () {},
              onSettings: () {},
              onProfile: () {},
              onLogout: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _hoverOverRail(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Centre Head'), findsWidgets);
      expect(find.text('?'), findsOneWidget);
    });
  });
}
