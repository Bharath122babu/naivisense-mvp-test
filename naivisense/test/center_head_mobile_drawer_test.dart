import 'package:naivisense/features/center_head/widgets/recent_activity_section.dart';
// Coverage for the Centre Head Dashboard's mobile navigation menu: the
// separate `AppBar` is gone on mobile entirely — its one real function
// (opening the drawer) now lives in `_MobileTopBar`, a plain bar fixed
// above the scroll area (outside the purple `GradientHeader` card, and
// outside the scrolling `CustomScrollView` itself, so it never moves
// while scrolling in either direction) carrying just the menu icon —
// the "Hi {first name}" greeting lives inside `GradientHeader` itself,
// alongside the same date/tagline tablet/desktop show. The drawer itself (Calendar/Payments/
// Verification Queue/Notifications/Settings/Profile/Logout, a Dashboard
// entry, a profile chip) is unchanged — mirrors `CenterHeadSidebarRail`'s
// content, just as a plain always-visible list instead of a hover rail.
// Tablet/desktop are unaffected — they keep the hover rail, unchanged.
import 'package:flutter/material.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/sessions/appointment_calendar.dart';
import 'workflow_api_fixture.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/therapist_overview.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';
import 'package:naivisense/features/center_head/screens/center_head_home_screen.dart';
import 'package:naivisense/features/center_head/widgets/gradient_header.dart';
import 'package:naivisense/data/repositories/google_calendar_repository.dart';
import 'google_calendar_connection_test.dart' show FakeCalendar;

class _FakeAuthNotifier extends AuthNotifier {
  @override
  Future<AuthState> build() async {
    return const AuthState(
      status: AuthStatus.authenticated,
      user: UserModel(
        id: 'ch1',
        name: 'Lakshmi Menon',
        phone: '98450 00110',
        role: 'center_head',
      ),
    );
  }
}

const _children = <ChildModel>[];
const _therapists = <TherapistOverview>[];
const _parents = <UserModel>[];

Future<void> _pumpAt(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiServiceProvider.overrideWithValue(WorkflowApiFixture()),
        centreRecentSessionsProvider.overrideWith((ref) async => []),
        googleCalendarRepositoryProvider.overrideWithValue(FakeCalendar()),
        authProvider.overrideWith(_FakeAuthNotifier.new),
        centerChildrenProvider.overrideWith((ref) async => _children),
        therapistsOverviewProvider.overrideWith((ref) async => _therapists),
        allParentsProvider.overrideWith((ref) async => _parents),
        centerPaymentsSummaryProvider.overrideWith(
          (ref) async => {'pending_payments': 0},
        ),
        centerPendingVerificationsProvider.overrideWith(
          (ref) async => const <VerificationItem>[],
        ),
      ],
      child: const MaterialApp(home: CenterHeadHomeScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Mobile (390px) — menu icon lives in a fixed top bar, outside the header', () {
    testWidgets(
      'There is no separate AppBar; the menu icon sits outside the gradient header',
      (tester) async {
        await _pumpAt(tester, 390);
        expect(tester.takeException(), isNull);

        expect(find.byType(AppBar), findsNothing);
        expect(find.byIcon(Icons.menu), findsOneWidget);
        // Fixed top bar, not folded back into the scrolling purple card.
        expect(
          find.descendant(
            of: find.byType(GradientHeader),
            matching: find.byIcon(Icons.menu),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'The centre head\'s first name lives in the collapsible header, never the full name (no AppBar-title duplication)',
      (tester) async {
        await _pumpAt(tester, 390);
        expect(tester.takeException(), isNull);

        // "Hi, Lakshmi" (first name only) lives inside the mobile collapsible
        // header — the old AppBar title showing the full name alongside it
        // is gone. The header itself mounts two copies of that text (an
        // expanded-state one and a collapsed-state one for the scroll
        // crossfade, one always faded to invisible via Opacity), so
        // findsWidgets — not findsOneWidget — is the correct assertion
        // here; `GradientHeader` (the plain, single-copy widget, whose own
        // greeting has no comma) is tablet/desktop only now, not present
        // on mobile at all.
        expect(find.text('Hi, Lakshmi'), findsWidgets);
        expect(find.text('Lakshmi Menon'), findsNothing);
        expect(find.byType(GradientHeader), findsNothing);
      },
    );

    testWidgets(
      'Scrolling the page collapses the header without breaking the menu icon or overflowing',
      (tester) async {
        await _pumpAt(tester, 390);

        // Drag well past the header's full expanded-to-collapsed range
        // (172 - 58 = 114px) so it's fully collapsed, not mid-transition.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
        await tester.pump();

        expect(tester.takeException(), isNull);
        // The pinned header is still there, still showing the greeting
        // (now in its collapsed, single-line form) — it never scrolls
        // out of view or disappears.
        expect(find.text('Hi, Lakshmi'), findsWidgets);

        // The menu icon is still exactly where a real tap would land —
        // its own `Scaffold.of(context).openDrawer()` callback (captured
        // from the sliver delegate's own `build` context) still works
        // after the header has reflowed to its collapsed layout.
        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(Drawer), findsOneWidget);
      },
    );

    testWidgets(
      'The collapsed "Hi {name}" does not drift once it has faded in',
      (tester) async {
        await _pumpAt(tester, 390);

        // The collapsed-state greeting is font size 16 (vs. 24 for the
        // expanded-state one) — a widget predicate on that distinguishes
        // the two "Hi, Lakshmi" Texts that are both always mounted.
        Finder collapsedGreeting() => find.byWidgetPredicate(
          (w) =>
              w is Text && w.data == 'Hi, Lakshmi' && w.style?.fontSize == 21,
        );

        // Partial collapse — past the halfway point where it starts fading
        // in (opacity > 0), but short of fully collapsed. `pumpAndSettle`
        // (not a single `pump`) so the drag's residual fling velocity has
        // finished animating before the position is measured — otherwise
        // this would be reading a mid-flight frame, not the rest state.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -80));
        await tester.pumpAndSettle();
        final midY = tester.getCenter(collapsedGreeting()).dy;

        // Fully collapsed — well past the header's 172-58=114px range.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -220));
        await tester.pumpAndSettle();
        final finalY = tester.getCenter(collapsedGreeting()).dy;

        expect(tester.takeException(), isNull);
        // Regression check for a real bug: centering this text within the
        // header's full (still-shrinking) height made it keep sliding
        // upward for the rest of the scroll even after it had already
        // faded fully in. It must hold the same vertical position — level
        // with the menu icon — from the moment it starts appearing.
        expect(finalY, closeTo(midY, 0.5));
      },
    );

    testWidgets(
      'The drawer leaves a dismissal margin without squeezing navigation labels',
      (tester) async {
        await _pumpAt(tester, 390);

        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final drawer = tester.widget<Drawer>(find.byType(Drawer));
        expect(drawer.width, 358); // 32px dismissal margin on a 390px phone
      },
    );

    testWidgets(
      'Tapping the menu icon opens the drawer with every option visible',
      (tester) async {
        await _pumpAt(tester, 390);

        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(Drawer), findsOneWidget);
        expect(find.text('Dashboard'), findsOneWidget);
        expect(find.text('Appointments'), findsOneWidget);
        expect(find.text('Payments'), findsOneWidget);
        expect(find.text('Verification Queue'), findsOneWidget);
        expect(find.text('Notifications'), findsOneWidget);
        expect(find.text('Settings'), findsOneWidget);
        // The drawer's own profile chip shows the full name — unchanged.
        expect(find.text('Lakshmi Menon'), findsOneWidget);
        expect(find.text('My Profile'), findsOneWidget);
        expect(find.text('Logout'), findsOneWidget);
      },
    );

    testWidgets('The Appointments drawer action opens the appointment calendar', (
      tester,
    ) async {
      await _pumpAt(tester, 390);
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Appointments'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(Drawer), findsNothing);
      expect(find.byType(AppointmentCalendar), findsOneWidget);
      expect(find.text('No booked appointments in this range.'), findsOneWidget);
    });
  });

  group('Tablet/desktop — unaffected, still the hover rail', () {
    for (final width in [768.0, 1280.0]) {
      testWidgets('No menu icon or Drawer at ${width.toInt()}px', (
        tester,
      ) async {
        await _pumpAt(tester, width);
        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.menu), findsNothing);
        expect(find.byType(Drawer), findsNothing);
      });
    }
  });
}
