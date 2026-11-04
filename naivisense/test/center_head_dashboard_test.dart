// Coverage for the redesigned Center Head Dashboard: the enhanced
// gradient header (date + personalized greeting, matching Therapist/
// Parent's own header pattern), the widened DashboardStats (5 real
// tiles — the 2 new ones, Payments pending / Verifications pending, wired
// to already-existing endpoints via new center-head-scoped providers, not
// invented data), the new QuickActionsSection (replacing the 3 stacked
// FABs with in-flow action cards, same 3 existing routes), and the new
// RecentActivitySection (a clean empty state — no activity-feed endpoint
// exists, so no fake rows are shown). The existing Therapists/Parents/
// Children sections are untouched by this task and are not re-tested
// here.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/therapist_overview.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';
import 'package:naivisense/features/center_head/screens/center_head_home_screen.dart';
import 'package:naivisense/features/center_head/widgets/center_head_management_tabs.dart';
import 'package:naivisense/features/center_head/widgets/children_section.dart';
import 'package:naivisense/features/center_head/widgets/gradient_header.dart';
import 'package:naivisense/features/center_head/widgets/parents_section.dart';
import 'package:naivisense/features/center_head/widgets/quick_actions_section.dart';
import 'package:naivisense/features/center_head/widgets/recent_activity_section.dart';
import 'package:naivisense/features/center_head/widgets/therapists_section.dart';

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

const _children = [
  ChildModel(
    id: 'c1',
    name: 'Aarav Sharma',
    ageYears: 6,
    diagnosis: ['Speech Delay'],
    severity: 'moderate',
    centerId: 'center1',
    therapists: [],
    parentId: 'p1',
  ),
  ChildModel(
    id: 'c2',
    name: 'Meera Krishnan',
    ageYears: 5,
    diagnosis: ['Global Delay'],
    severity: 'mild',
    centerId: 'center1',
    therapists: [],
    parentId: 'p2',
  ),
];

const _therapists = [
  TherapistOverview(
    id: 't1',
    name: 'Dr. Nair',
    phone: '98765 43210',
    specialties: ['Speech Therapy'],
    therapyMethods: ['Speech Therapy'],
    qualification: 'MSc Speech Pathology',
    yearsExperience: 8,
    children: [],
  ),
];

const _parents = [
  UserModel(
    id: 'p1',
    name: 'Priya Sharma',
    phone: '98450 11223',
    role: 'parent',
  ),
  UserModel(
    id: 'p2',
    name: 'Kavitha Menon',
    phone: '98450 55667',
    role: 'parent',
  ),
];

Future<void> _pumpScreenAt(
  WidgetTester tester,
  double width, {
  AsyncValue<List<ChildModel>> children = const AsyncValue.data(_children),
  AsyncValue<List<TherapistOverview>> therapists = const AsyncValue.data(
    _therapists,
  ),
  AsyncValue<List<UserModel>> parents = const AsyncValue.data(_parents),
  AsyncValue<Map<String, dynamic>> paymentsSummary = const AsyncValue.data({
    'total_payments': 64,
    'pending_payments': 12,
    'total_collected_paise': 48200000,
  }),
  AsyncValue<List<VerificationItem>> pendingVerifications =
      const AsyncValue.data([]),
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        centreRecentSessionsProvider.overrideWith((ref) async => []),
        authProvider.overrideWith(_FakeAuthNotifier.new),
        centerChildrenProvider.overrideWith(
          (ref) async => children.valueOrNull ?? (throw children.error!),
        ),
        therapistsOverviewProvider.overrideWith(
          (ref) async => therapists.valueOrNull ?? (throw therapists.error!),
        ),
        allParentsProvider.overrideWith(
          (ref) async => parents.valueOrNull ?? (throw parents.error!),
        ),
        centerPaymentsSummaryProvider.overrideWith(
          (ref) async =>
              paymentsSummary.valueOrNull ?? (throw paymentsSummary.error!),
        ),
        centerPendingVerificationsProvider.overrideWith(
          (ref) async =>
              pendingVerifications.valueOrNull ??
              (throw pendingVerifications.error!),
        ),
      ],
      child: const MaterialApp(home: CenterHeadHomeScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // 768px is deliberately not in this strict loop — see the dedicated
  // tablet test below, which isolates a pre-existing overflow in the
  // untouched `TherapistsSection` (out of scope for this Dashboard-only
  // task) from any real regression in the new/changed widgets.
  for (final width in [390.0, 1280.0]) {
    testWidgets('Dashboard renders without error at ${width.toInt()}px', (
      tester,
    ) async {
      await _pumpScreenAt(tester, width);
      expect(tester.takeException(), isNull);
      // On mobile the collapsible header mounts both an expanded-state
      // and a collapsed-state "Hi {name}" Text at once (one faded out
      // via Opacity for the crossfade) — findsWidgets covers both that
      // and desktop/tablet's single, non-collapsing `GradientHeader` copy.
      // `textContaining` (not an exact match) since mobile's copy reads
      // "Hi, Lakshmi" while desktop/tablet's still reads "Hi Lakshmi".
      expect(find.textContaining('Lakshmi'), findsWidgets);
    });
  }

  testWidgets('Dashboard at 768px: no overflow', (tester) async {
    await _pumpScreenAt(tester, 768);
    expect(tester.takeException(), isNull);
    expect(find.text('Hi Lakshmi'), findsOneWidget);
  });

  testWidgets(
    'Mobile header has one stable greeting and no duplicated hero tagline',
    (tester) async {
      await _pumpScreenAt(tester, 390);
      expect(tester.takeException(), isNull);
      // Mobile no longer uses `GradientHeader` at all — it's a pinned,
      // collapsing header instead (`GradientHeader` stays tablet/desktop
      // only). Its expanded state renders the same date/tagline
      // `GradientHeader` does, plus a second, initially-invisible
      // collapsed-state greeting copy for the scroll crossfade. The
      // greeting text itself now differs slightly by punctuation ("Hi,
      // Lakshmi" here vs. `GradientHeader`'s "Hi Lakshmi") — a later,
      // mobile-only copy tweak, not something this test enforces.
      expect(find.byType(GradientHeader), findsNothing);
      expect(find.text('Hi, Lakshmi'), findsWidgets);
      expect(
        find.text("Here's what's happening at your centre today."),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Tablet/desktop: the gradient card keeps its full greeting (date + Hi + tagline), no stat row',
    (tester) async {
      await _pumpScreenAt(tester, 1280);
      expect(tester.takeException(), isNull);
      expect(find.text('Hi Lakshmi'), findsOneWidget);
      expect(
        find.text("Here's what's happening at your centre today."),
        findsOneWidget,
      );
      // Approved design: the Children/Therapists/Parents/Payments/
      // Verifications stat row below the greeting is gone entirely.
      final header = find.byType(GradientHeader);
      expect(
        find.descendant(of: header, matching: find.text('Children')),
        findsNothing,
      );
      expect(
        find.descendant(of: header, matching: find.text('Payments pending')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Mobile: header shows no stat row at all, same as tablet/desktop',
    (tester) async {
      await _pumpScreenAt(tester, 390);
      expect(tester.takeException(), isNull);

      // No breakpoint shows Children/Therapists/Parents/Payments-pending/
      // Verifications-pending in the header — those are already one tap
      // away via the mobile drawer/management tabs. The rest of the real
      // screen (TherapistsSection/ParentsSection/ChildrenSection, out of
      // scope for this task) legitimately reuses the same short numbers
      // ("1 child", etc.) elsewhere on the page, so this only checks the
      // labels that are exclusive to a stat row (never used as plain
      // section/tab labels elsewhere).
      expect(find.text('Payments pending'), findsNothing);
      expect(find.text('Verifications pending'), findsNothing);
    },
  );

  testWidgets(
    'No FAB is present — the 3 enroll actions moved into Quick Actions',
    (tester) async {
      await _pumpScreenAt(tester, 390);
      expect(tester.takeException(), isNull);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('Quick Actions'), findsOneWidget);
      expect(find.text('Enroll Therapist'), findsOneWidget);
      expect(find.text('Register Parent'), findsOneWidget);
      expect(find.text('Enroll Child'), findsOneWidget);
    },
  );

  testWidgets('Recent Activity shows a clean empty state, not fake content', (
    tester,
  ) async {
    await _pumpScreenAt(tester, 390);
    expect(tester.takeException(), isNull);
    expect(find.text('Recent Activity'), findsOneWidget);
    await tester.ensureVisible(find.text('Recent Activity'));
    await tester.tap(find.text('Recent Activity'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'No sessions recorded yet. New bookings and outcomes will appear here.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('A loading children/therapists/parents state does not crash', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          centreRecentSessionsProvider.overrideWith((ref) async => []),
          authProvider.overrideWith(_FakeAuthNotifier.new),
          centerChildrenProvider.overrideWith(
            (ref) => Completer<List<ChildModel>>().future,
          ),
          therapistsOverviewProvider.overrideWith(
            (ref) => Completer<List<TherapistOverview>>().future,
          ),
          allParentsProvider.overrideWith(
            (ref) => Completer<List<UserModel>>().future,
          ),
          centerPaymentsSummaryProvider.overrideWith(
            (ref) => Completer<Map<String, dynamic>>().future,
          ),
          centerPendingVerificationsProvider.overrideWith(
            (ref) => Completer<List<VerificationItem>>().future,
          ),
        ],
        child: const MaterialApp(home: CenterHeadHomeScreen()),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // The header doesn't read any of these providers anymore — it renders
    // its date/greeting/tagline regardless of their loading state.
    expect(find.text('Hi, Lakshmi'), findsWidgets);
  });

  testWidgets('An error state on children/therapists/parents does not crash', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          centreRecentSessionsProvider.overrideWith((ref) async => []),
          authProvider.overrideWith(_FakeAuthNotifier.new),
          centerChildrenProvider.overrideWith(
            (ref) async => throw Exception('network error'),
          ),
          therapistsOverviewProvider.overrideWith(
            (ref) async => throw Exception('network error'),
          ),
          allParentsProvider.overrideWith(
            (ref) async => throw Exception('network error'),
          ),
          centerPaymentsSummaryProvider.overrideWith(
            (ref) async => throw Exception('network error'),
          ),
          centerPendingVerificationsProvider.overrideWith(
            (ref) async => throw Exception('network error'),
          ),
        ],
        child: const MaterialApp(home: CenterHeadHomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The header doesn't read any of these providers, so it renders fine
    // regardless of their error state.
    expect(find.text('Hi, Lakshmi'), findsWidgets);
  });

  // -- GradientHeader's stats strip in isolation ---------------------------
  // Approved design: no stat row at any breakpoint — just
  // date/greeting/tagline, identical on mobile/tablet/desktop. The
  // Children/Therapists/Parents/Payments/Verifications strip that used to
  // sit below a hairline is gone everywhere, including the boxed mobile
  // stat cards that briefly replaced it; those counts are already one tap
  // away via the mobile drawer/management tabs.

  Widget headerAt(double width) => MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: width,
        child: GradientHeader(
          name: 'Lakshmi Menon',
          children: const AsyncValue.data(_children),
          therapists: const AsyncValue.data(_therapists),
          parents: const AsyncValue.data(_parents),
          paymentsSummary: const AsyncValue.data({'pending_payments': 3}),
          pendingVerifications: const AsyncValue.data([]),
        ),
      ),
    ),
  );

  void expectNoStatRowShown(WidgetTester tester) {
    final header = find.byType(GradientHeader);
    Finder within(String text) =>
        find.descendant(of: header, matching: find.text(text));
    expect(within('Children'), findsNothing);
    expect(within('Therapists'), findsNothing);
    expect(within('Parents'), findsNothing);
    expect(within('Payments pending'), findsNothing);
    expect(within('Verifications pending'), findsNothing);
  }

  testWidgets(
    'Mobile: same date + greeting + tagline as tablet/desktop, no stat row, no scroll',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(headerAt(390));
      expect(tester.takeException(), isNull);
      expectNoStatRowShown(tester);
      expect(
        find.descendant(
          of: find.byType(GradientHeader),
          matching: find.text('Hi Lakshmi'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(GradientHeader),
          matching: find.text("Here's what's happening at your centre today."),
        ),
        findsOneWidget,
      );

      expect(find.byType(SingleChildScrollView), findsNothing);
      // No boxed stat cards on mobile anymore.
      expect(
        find.descendant(
          of: find.byType(GradientHeader),
          matching: find.byIcon(Icons.payments_outlined),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(GradientHeader),
          matching: find.byIcon(Icons.fact_check_outlined),
        ),
        findsNothing,
      );
    },
  );

  testWidgets('Tablet: no stat row — just date/greeting/tagline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(768, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(headerAt(768));
    expect(tester.takeException(), isNull);
    expectNoStatRowShown(tester);
    expect(
      find.descendant(
        of: find.byType(GradientHeader),
        matching: find.text('Hi Lakshmi'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Desktop: no stat row — just date/greeting/tagline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(headerAt(1280));
    expect(tester.takeException(), isNull);
    expectNoStatRowShown(tester);
    expect(
      find.descendant(
        of: find.byType(GradientHeader),
        matching: find.text('Hi Lakshmi'),
      ),
      findsOneWidget,
    );
  });

  // -- QuickActionsSection in isolation ------------------------------------

  testWidgets('Tapping each quick action fires its own callback', (
    tester,
  ) async {
    var therapistTapped = false;
    var parentTapped = false;
    var childTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickActionsSection(
            onEnrollTherapist: () => therapistTapped = true,
            onRegisterParent: () => parentTapped = true,
            onEnrollChild: () => childTapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Enroll Therapist'));
    await tester.pump();
    expect(therapistTapped, isTrue);
    expect(parentTapped, isFalse);

    await tester.tap(find.text('Register Parent'));
    await tester.pump();
    expect(parentTapped, isTrue);

    await tester.tap(find.text('Enroll Child'));
    await tester.pump();
    expect(childTapped, isTrue);
  });

  testWidgets(
    'Quick action cards stack in a single content-sized column on mobile (no fixed-aspect-ratio grid)',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuickActionsSection(
              onEnrollTherapist: () {},
              onRegisterParent: () {},
              onEnrollChild: () {},
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      // Mobile no longer uses a fixed-`childAspectRatio` GridView (that's
      // what caused a RenderFlex overflow when a subtitle wrapped to 2
      // lines) — cards stack in a plain, content-sized Column instead.
      expect(find.byType(GridView), findsNothing);
      // Each card's leading icon sits at the same fixed left padding
      // regardless of its label's length, so comparing icon positions (not
      // label text, whose width varies) confirms a single left-aligned
      // column, stacked top to bottom in order.
      final therapistIcon = tester.getTopLeft(
        find.byIcon(Icons.psychology_outlined),
      );
      final parentIcon = tester.getTopLeft(find.byIcon(Icons.family_restroom));
      final childIcon = tester.getTopLeft(
        find.byIcon(Icons.person_add_outlined),
      );
      expect(therapistIcon.dx, parentIcon.dx);
      expect(parentIcon.dx, childIcon.dx);
      expect(therapistIcon.dy, lessThan(parentIcon.dy));
      expect(parentIcon.dy, lessThan(childIcon.dy));
    },
  );

  testWidgets('Quick action cards use 3 columns on desktop', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickActionsSection(
            onEnrollTherapist: () {},
            onRegisterParent: () {},
            onEnrollChild: () {},
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final therapist = tester.getTopLeft(find.byIcon(Icons.psychology_outlined));
    final parent = tester.getTopLeft(find.byIcon(Icons.family_restroom));
    final child = tester.getTopLeft(find.byIcon(Icons.person_add_outlined));
    expect(therapist.dy, parent.dy);
    expect(parent.dy, child.dy);
    expect(therapist.dx, lessThan(parent.dx));
    expect(parent.dx, lessThan(child.dx));
  });

  // -- RecentActivitySection in isolation ----------------------------------

  testWidgets(
    'RecentActivitySection always shows the empty state (no fake data source exists)',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            centreRecentSessionsProvider.overrideWith((ref) async => []),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: RecentActivitySection(initiallyExpanded: true),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No sessions recorded yet. New bookings and outcomes will appear here.',
        ),
        findsOneWidget,
      );
    },
  );

  // -- Mobile management section: tabbed, not 3 stacked sections -----------
  // Was a long scroll to reach Parents/Children with all 3 full sections
  // built up front; now reuses the same `CenterHeadManagementTabs` panel
  // tablet/desktop already use (its own tab-switching/lazy-build behavior
  // is covered in detail by `center_head_management_tabs_test.dart` — this
  // only confirms the real dashboard screen wires it in on mobile and
  // doesn't just stack the 3 sections directly).

  group('Mobile: Therapists/Parents/Children are one tabbed panel', () {
    testWidgets(
      'Mobile renders the tabbed panel, not 3 separately-stacked sections',
      (tester) async {
        await _pumpScreenAt(tester, 390);
        expect(tester.takeException(), isNull);

        expect(find.byType(CenterHeadManagementTabs), findsOneWidget);
        // The 3 sections are still there (mounted inside the tabs panel),
        // just not as 3 independent top-level entries in the scroll list —
        // there is exactly one of each, owned by the tabs panel.
        expect(find.byType(TherapistsSection), findsOneWidget);
        expect(find.byType(ParentsSection, skipOffstage: false), findsNothing);
        expect(find.byType(ChildrenSection, skipOffstage: false), findsNothing);
      },
    );

    testWidgets('Therapists is the default tab on mobile', (tester) async {
      await _pumpScreenAt(tester, 390);
      expect(
        find.text('Therapists'),
        findsWidgets,
      ); // stat tile label + tab chip
      expect(find.byType(TherapistsSection), findsOneWidget);
    });

    testWidgets(
      'Tapping the Parents tab on the real dashboard swaps the visible section',
      (tester) async {
        await _pumpScreenAt(tester, 390);

        await tester.tap(find.textContaining('Parents ·'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.byType(ParentsSection, skipOffstage: false),
          findsOneWidget,
        );
        expect(find.byType(ChildrenSection, skipOffstage: false), findsNothing);
      },
    );

    testWidgets('Desktop keeps its own management tabs panel unchanged', (
      tester,
    ) async {
      await _pumpScreenAt(tester, 1280);
      expect(tester.takeException(), isNull);
      expect(find.byType(CenterHeadManagementTabs), findsOneWidget);
    });
  });
}
