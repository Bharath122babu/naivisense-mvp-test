import 'package:naivisense/features/therapist/widgets/session_card.dart'
    show isNotesOwed;
// Coverage for the Therapist Home stats section — matches
// ParentStatsSection's shape (mobile 2x2 grid, tablet/desktop a single
// row) and reuses ParentStatCard directly. All 4 values are derived from
// already-loaded provider data, same fields the header itself uses.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';
import 'package:naivisense/features/therapist/widgets/home/therapist_stats_section.dart';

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

final _now = DateTime(2026, 1, 15, 12);

SessionModel _session({
  required String id,
  required String status,
  required DateTime scheduledAt,
}) {
  return SessionModel(
    id: id,
    childId: 'c1',
    therapistId: 't1',
    scheduledAt: scheduledAt,
    endAt: scheduledAt.add(const Duration(minutes: 45)),
    durationMin: 45,
    type: 'speech',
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
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TherapistStatsSection(
              children: children,
              sessions: sessions,
              notesOwed: sessions.whenData(
                (rows) => rows.where((s) => isNotesOwed(s, now: _now)).length,
              ),
              pending: pending,
              now: _now,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final childList = [
    _child('c1', 'Aarav Sharma'),
    _child('c2', 'Meera Krishnan'),
  ];

  // 1 today + notes-owed (ended, still 'scheduled'), 1 not-today.
  final sessions = [
    _session(
      id: 's1',
      status: 'scheduled',
      scheduledAt: _now.subtract(const Duration(hours: 2)),
    ),
    _session(
      id: 's2',
      status: 'scheduled',
      scheduledAt: _now.add(const Duration(days: 3)),
    ),
  ];

  final pending = [_pendingItem('v1'), _pendingItem('v2'), _pendingItem('v3')];

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('Renders without error at ${width.toInt()}px', (tester) async {
      await _pumpAt(
        tester,
        width,
        children: AsyncValue.data(childList),
        sessions: AsyncValue.data(sessions),
        pending: AsyncValue.data(pending),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Shows the 4 tiles with correct titles and values', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      children: AsyncValue.data(childList),
      sessions: AsyncValue.data(sessions),
      pending: AsyncValue.data(pending),
    );
    expect(tester.takeException(), isNull);

    expect(find.text('Sessions remaining today'), findsOneWidget);
    expect(find.text('Children assigned'), findsOneWidget);
    // Singular: exactly 1 notes-owed session in this fixture.
    expect(find.text('Note owed'), findsOneWidget);
    expect(find.text('Logs to verify'), findsOneWidget);

    // s1 (today, ended, still 'scheduled') is both today's one session and
    // the one notes-owed session, so "1" legitimately appears twice here
    // (sessions today + notes owed) — not asserting sessions-today at an
    // exact value beyond that to avoid the same midnight-boundary
    // flakiness noted in the header test.
    expect(find.text('2'), findsOneWidget); // children assigned
    expect(find.text('1'), findsNWidgets(2)); // sessions today + notes owed
    expect(find.text('3'), findsOneWidget); // logs to verify
  });

  testWidgets('Singular labels when a count is exactly 1', (tester) async {
    await _pumpAt(
      tester,
      390,
      children: AsyncValue.data(childList),
      sessions: AsyncValue.data(sessions),
      pending: AsyncValue.data([_pendingItem('v1')]),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Note owed'), findsOneWidget);
    expect(find.text('Log to verify'), findsOneWidget);
  });

  testWidgets('Mobile renders a 2x2 grid (2 Rows)', (tester) async {
    await _pumpAt(
      tester,
      390,
      children: AsyncValue.data(childList),
      sessions: AsyncValue.data(sessions),
      pending: AsyncValue.data(pending),
    );
    expect(tester.takeException(), isNull);
    // Outer Column with 2 Row children (plus the gap SizedBox) — check
    // there are at least 2 Row widgets directly rendering the 4 cards.
    expect(find.byType(Row), findsNWidgets(2));
  });

  testWidgets('Tablet/desktop render a single wrapping row (not a 2x2 grid)', (
    tester,
  ) async {
    for (final width in [768.0, 1280.0]) {
      await _pumpAt(
        tester,
        width,
        children: AsyncValue.data(childList),
        sessions: AsyncValue.data(sessions),
        pending: AsyncValue.data(pending),
      );
      expect(tester.takeException(), isNull);
      // 1 wrapping Row (this section's own layout) + 4 inner Rows —
      // ParentStatCard itself lays out icon+text as a Row at
      // tablet/desktop (a Column at mobile, which is why the mobile
      // test above sees only its own 2 wrapping Rows and no inner ones).
      expect(find.byType(Row), findsNWidgets(5));
    }
  });

  testWidgets('Loading/error totals stay unknown rather than claiming zero', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      children: const AsyncValue.loading(),
      sessions: AsyncValue.error('network error', StackTrace.empty),
      pending: const AsyncValue.loading(),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('—'), findsNWidgets(4));
    expect(find.text('0'), findsNothing);
  });
}
