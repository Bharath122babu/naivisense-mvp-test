import 'package:naivisense/features/therapist/widgets/session_card.dart'
    show isNotesOwed;
// Coverage for the Therapist Home gradient header, restyled to match
// ParentHomeHeader's shape: date + "Hi {name}" greeting, a separate
// translucent "Next session" card (shown only when one exists), Profile
// + Logout icon-button actions, the notes-owed banner, and the
// count-only "Parent task logs to verify" section. Stat pills moved out
// of the header entirely — see therapist_stats_section_test.dart. All
// derived from already-loaded provider data — no new providers, no
// mock/fabricated numbers.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/therapist/screens/therapist_profile_screen.dart';
import 'package:naivisense/features/therapist/widgets/home/therapist_home_header.dart';

class _FakeAuthNotifier extends AuthNotifier {
  @override
  Future<AuthState> build() async {
    return const AuthState(
      status: AuthStatus.authenticated,
      user: UserModel(
        id: 't1',
        name: 'Priyanka Verma-Sundaresan',
        phone: '9999999999',
        role: 'therapist',
      ),
    );
  }
}

ChildModel _child(String id, String name) => ChildModel(
  id: id,
  name: name,
  ageYears: 6,
  diagnosis: const ['ASD'],
  severity: 'mild',
  centerId: 'center1',
  therapists: const [],
  parentId: 'p1',
);

final _now = DateTime.now();

SessionModel _session({
  required String id,
  required String status,
  required DateTime scheduledAt,
  String childId = 'c1',
  String type = 'speech',
}) {
  return SessionModel(
    id: id,
    childId: childId,
    therapistId: 't1',
    scheduledAt: scheduledAt,
    endAt: scheduledAt.add(const Duration(minutes: 45)),
    durationMin: 45,
    type: type,
    mode: 'offline',
    status: status,
    hasPendingAttendance: false,
  );
}

VerificationItem _pendingItem(String id) => VerificationItem(
  id: id,
  logId: id,
  childId: 'c1',
  logType: 'home',
  status: 'pending',
  createdAt: _now,
);

Future<void> _pumpAt(
  WidgetTester tester,
  double width, {
  required AsyncValue<List<ChildModel>> children,
  required AsyncValue<List<SessionModel>> sessions,
  required AsyncValue<List<VerificationItem>> pending,
}) async {
  tester.view.physicalSize = Size(width, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [authProvider.overrideWith(_FakeAuthNotifier.new)],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                TherapistHomeHeader(
                  children: children,
                  sessions: sessions,
                  notesOwed: sessions.whenData(
                    (rows) => rows.where((s) => isNotesOwed(s)).length,
                  ),
                  pending: pending,
                ),
                PendingVerificationSection(pending: pending),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  if (pending.isLoading) {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  } else {
    await tester.pumpAndSettle();
  }
}

void main() {
  final childList = [
    _child('c1', 'Aaravindhan Krishnamurthy-Subramaniam Nair'),
    _child('c2', 'Meera Krishnan'),
  ];

  final sessionsToday = [
    // Ended, still 'scheduled' -> notes owed. Not asserted as "today" by
    // any test (a wall-clock offset can't guarantee same-calendar-day
    // near midnight) — only its notes-owed banner effect is checked.
    _session(
      id: 's1',
      status: 'scheduled',
      scheduledAt: _now.subtract(const Duration(hours: 2)),
    ),
    // Not today — proves todayCount excludes it.
    _session(
      id: 's3',
      status: 'scheduled',
      scheduledAt: _now.add(const Duration(days: 3)),
    ),
  ];

  final pendingItems = [_pendingItem('v1'), _pendingItem('v2')];

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('Home header renders without error at ${width.toInt()}px', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        width,
        children: AsyncValue.data(childList),
        sessions: AsyncValue.data(sessionsToday),
        pending: AsyncValue.data(pendingItems),
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Hi Priyanka'), findsOneWidget);
    });
  }

  testWidgets(
    'Shows a "Next session" card for the soonest unfinished session',
    (tester) async {
      // Ended already -> excluded. Upcoming, unfinished -> the one shown.
      final sessions = [
        _session(
          id: 'past',
          status: 'scheduled',
          scheduledAt: _now.subtract(const Duration(hours: 3)),
        ),
        _session(
          id: 'next',
          status: 'scheduled',
          scheduledAt: _now.add(const Duration(hours: 2)),
          childId: 'c2',
          type: 'ot',
        ),
        _session(
          id: 'later',
          status: 'scheduled',
          scheduledAt: _now.add(const Duration(days: 1)),
          childId: 'c1',
        ),
      ];

      await _pumpAt(
        tester,
        390,
        children: AsyncValue.data(childList),
        sessions: AsyncValue.data(sessions),
        pending: const AsyncValue.data([]),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Next session'), findsOneWidget);
      expect(
        find.textContaining('Meera Krishnan · Occupational Therapy'),
        findsOneWidget,
      );
    },
  );

  testWidgets('"Next session" card is absent when nothing is upcoming', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      children: AsyncValue.data(childList),
      sessions: const AsyncValue.data([]),
      pending: const AsyncValue.data([]),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Next session'), findsNothing);
  });

  testWidgets('Notes-owed banner shows only when the count is > 0', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      children: AsyncValue.data(childList),
      sessions: AsyncValue.data(sessionsToday),
      pending: const AsyncValue.data([]),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('1 past session still needs notes.'), findsOneWidget);
  });

  testWidgets('Notes-owed banner is absent when nothing is owed', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      children: AsyncValue.data(childList),
      sessions: const AsyncValue.data([]),
      pending: const AsyncValue.data([]),
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('still need'), findsNothing);
  });

  testWidgets('Pending-verification section is hidden when count is 0', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      children: AsyncValue.data(childList),
      sessions: AsyncValue.data(sessionsToday),
      pending: const AsyncValue.data([]),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Parent task logs to verify'), findsNothing);
  });

  testWidgets('Pending-verification section shows the count when > 0', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      children: AsyncValue.data(childList),
      sessions: AsyncValue.data(sessionsToday),
      pending: AsyncValue.data(pendingItems),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Parent task logs to verify'), findsOneWidget);
    expect(find.text('Review practice logs'), findsOneWidget);
    expect(
      find.text('2 parent task logs are waiting on your review.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Loading/error states for children/sessions/pending do not crash',
    (tester) async {
      await _pumpAt(
        tester,
        390,
        children: const AsyncValue.loading(),
        sessions: AsyncValue.error('network error', StackTrace.empty),
        pending: const AsyncValue.loading(),
      );
      expect(tester.takeException(), isNull);
      // A pending queue stays visibly loading instead of claiming no work.
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Next session'), findsNothing);
      expect(find.text('Parent task logs to verify'), findsNothing);
    },
  );

  testWidgets('Tapping the Profile icon navigates to the Profile screen', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      children: AsyncValue.data(childList),
      sessions: AsyncValue.data(sessionsToday),
      pending: AsyncValue.data(pendingItems),
    );

    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(TherapistProfileScreen), findsOneWidget);
    expect(find.text('My Profile'), findsOneWidget);
  });
}
