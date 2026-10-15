// Coverage for the Therapist Session History section (design 11c/11d):
// mobile keeps a stacked list where each row's notes are collapsed by
// default (most recent open) and reveal on tap; tablet/desktop switch to
// a list+detail split where selecting a row updates a detail pane. Same
// underlying data (`therapistChildSessionsProvider` /
// `therapistSessionNotesProvider`) either way — only the reveal mechanism
// and, on wide screens, the layout change.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/widgets/child/session_history_section.dart';

final _child = const ChildModel(
  id: 'c1',
  name: 'Aarav Sharma',
  ageYears: 6,
  diagnosis: ['ASD Level 2'],
  severity: 'moderate',
  centerId: 'center1',
  therapists: [],
  parentId: 'p1',
);

final _now = DateTime.now();

SessionModel _session({
  required String id,
  required String status,
  required DateTime scheduledAt,
  required String type,
}) {
  return SessionModel(
    id: id,
    childId: 'c1',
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

// Distinct `type`s so each row has a unique typeLabel ('Speech Therapy',
// 'Occupational Therapy', ...) — makes rows unambiguous to target by text
// instead of relying on formatted dates.
final _sessions = [
  _session(
    id: 's-recent',
    status: 'completed',
    scheduledAt: _now.subtract(const Duration(days: 1)),
    type: 'speech',
  ),
  _session(
    id: 's-older',
    status: 'completed',
    scheduledAt: _now.subtract(const Duration(days: 8)),
    type: 'ot',
  ),
  // A past-dated session still sitting at `scheduled` (never marked
  // complete/cancelled) — placed between the two completed sessions so
  // sorting by `scheduledAt` descending still keeps `s-recent` on top.
  _session(
    id: 's-scheduled',
    status: 'scheduled',
    scheduledAt: _now.subtract(const Duration(days: 3)),
    type: 'behavior',
  ),
  _session(
    id: 's-cancelled',
    status: 'cancelled',
    scheduledAt: _now.subtract(const Duration(days: 15)),
    type: 'special_ed',
  ),
];

const _notesById = {
  's-recent': SessionNotes(
    mood: 'happy',
    attentionScore: 7,
    communicationScore: 6,
    motorScore: 8,
    behaviorScore: 7,
    activities: ['Sound Imitation', 'Flash Cards'],
    whatWorked: 'Sustained eye contact through most of the task.',
    homework: 'Try naming five objects at breakfast this week.',
  ),
  's-older': SessionNotes(
    mood: 'calm',
    attentionScore: 6,
    communicationScore: 6,
    motorScore: 7,
    behaviorScore: 6,
    activities: ['Turn Taking'],
  ),
};

Future<void> _pumpAt(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        therapistSessionNotesProvider.overrideWith(
          (ref, sessionId) async => _notesById[sessionId],
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SessionHistorySection(
              child: _child,
              sessions: AsyncValue.data(_sessions),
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
      'SessionHistorySection renders without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width);
        expect(tester.takeException(), isNull);
        expect(find.text('Session History'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'Mobile: most recent row opens by default, others start collapsed',
    (tester) async {
      await _pumpAt(tester, 390);

      // The most recent completed session's notes are visible up front;
      // the older completed row (also has notes) starts collapsed.
      expect(find.text('Child Mood'), findsOneWidget);
    },
  );

  testWidgets('Mobile: tapping a collapsed row reveals its detail', (
    tester,
  ) async {
    await _pumpAt(tester, 390);

    expect(find.text('Child Mood'), findsOneWidget);

    // Tap the older (collapsed) completed row's header to reveal its notes.
    await tester.tap(find.text('Occupational Therapy'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Child Mood'), findsNWidgets(2));

    // Tapping it again collapses it back down.
    await tester.tap(find.text('Occupational Therapy'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Child Mood'), findsOneWidget);
  });

  testWidgets(
    'Tablet/desktop: selecting a different row updates the detail pane',
    (tester) async {
      await _pumpAt(tester, 1280);

      // Default detail pane shows the most recent session's notes.
      expect(find.text('Child Mood'), findsOneWidget);

      // Select the scheduled session's list tile — its label ('Behavioral
      // Therapy') appears twice (list tile + detail header); tap the tile.
      await tester.tap(find.text('Behavioral Therapy').first);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Add Notes'), findsOneWidget);
      expect(find.text('Child Mood'), findsNothing);

      // Select the cancelled session next.
      await tester.tap(find.text('Special Education').first);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text('This session was cancelled — no notes to show.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Shows a clean empty state, not an error', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SessionHistorySection(
              child: _child,
              sessions: const AsyncValue.data([]),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('No sessions yet'), findsOneWidget);
  });

  testWidgets('Shows an error state on failure', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SessionHistorySection(
              child: _child,
              sessions: AsyncValue.error('network error', StackTrace.empty),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Could not load sessions'), findsOneWidget);
  });
}
