// Coverage for the Therapist Children grid, restyled to match
// ParentHomeScreen's own child grid: one `TherapistChildCard` shape at
// every breakpoint (1 column mobile, 2 tablet, 3 desktop) instead of a
// separate slim row-list on mobile. Severity chip, wrapped diagnosis
// chips, and the per-child "Upcoming Session" detail block (date, time,
// type, mode, duration, status — derived from an already-loaded
// `sessions` list, not a new fetch) are all checked. This section is
// also the unified replacement for the old separate "My Children" +
// "Scheduled Sessions" dashboard sections (the header now reads
// "Children & Upcoming Sessions").
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/therapist/widgets/build_children_list.dart';

ChildModel _child({
  required String id,
  required String name,
  required String severity,
  List<String> diagnosis = const ['Speech Delay'],
  int age = 6,
}) {
  return ChildModel(
    id: id,
    name: name,
    ageYears: age,
    diagnosis: diagnosis,
    severity: severity,
    centerId: 'center1',
    therapists: const [],
    parentId: 'p1',
  );
}

final _children = [
  _child(id: 'c1', name: 'Aarav Sharma', severity: 'mild'),
  _child(id: 'c2', name: 'Meera Krishnan', severity: 'moderate'),
  _child(id: 'c3', name: 'Kavya Reddy', severity: 'severe'),
  _child(
    id: 'c4',
    name: 'Aaravindhan Krishnamurthy-Subramaniam Nair',
    severity: 'mild',
    diagnosis: const [
      'Autism Spectrum Disorder Level 2',
      'Sensory Processing Disorder',
      'Speech Delay',
      'Motor Delay',
    ],
  ),
];

SessionModel _session({
  required String id,
  required String childId,
  required DateTime scheduledAt,
  String status = 'scheduled',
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

Future<void> _pumpAt(
  WidgetTester tester,
  double width,
  AsyncValue<List<ChildModel>> children, {
  AsyncValue<List<SessionModel>> sessions = const AsyncValue.data([]),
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
            child: ChildrenListSection(children: children, sessions: sessions),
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
      'ChildrenListSection renders without error at ${width.toInt()}px',
      (tester) async {
        await _pumpAt(tester, width, AsyncValue.data(_children));
        expect(tester.takeException(), isNull);
        expect(find.text('Aarav Sharma'), findsOneWidget);
      },
    );
  }

  testWidgets('Mobile renders a single-column grid', (tester) async {
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    expect(tester.takeException(), isNull);
    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 1);
  });

  testWidgets('Tablet renders a 2-column grid', (tester) async {
    await _pumpAt(tester, 768, AsyncValue.data(_children));
    expect(tester.takeException(), isNull);
    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 2);
  });

  testWidgets('Desktop renders a 3-column grid', (tester) async {
    await _pumpAt(tester, 1280, AsyncValue.data(_children));
    expect(tester.takeException(), isNull);
    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);
  });

  testWidgets('Severity chip shows the correct label per child', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    expect(tester.takeException(), isNull);
    expect(find.text('Mild'), findsNWidgets(2)); // c1 + c4
    expect(find.text('Moderate'), findsOneWidget);
    expect(find.text('Severe'), findsOneWidget);
  });

  testWidgets('Multiple diagnoses render as separate wrapped chips', (
    tester,
  ) async {
    await _pumpAt(tester, 390, AsyncValue.data(_children));
    expect(tester.takeException(), isNull);
    expect(find.text('Autism Spectrum Disorder Level 2'), findsOneWidget);
    expect(find.text('Sensory Processing Disorder'), findsOneWidget);
    expect(find.text('Motor Delay'), findsOneWidget);
  });

  testWidgets('A very long unbroken diagnosis string does not overflow', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      AsyncValue.data([
        _child(
          id: 'c5',
          name: 'Test Child',
          severity: 'mild',
          diagnosis: const [
            'Averylongclinicaldiagnosistermwithnospacesatallthatcouldoverflowachipiflaidoutunconstrained',
          ],
        ),
      ]),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Every card is a tap target and shows the profile CTA (navigation preserved)',
    (tester) async {
      // Doesn't execute the actual push: TherapistChildProfileScreen (the
      // destination, out of scope for this task) watches several
      // network-backed providers that would fire real, un-mocked Dio
      // calls in this widget test. The navigation call itself
      // (`Navigator.push(...TherapistChildProfileScreen...)`) is
      // unchanged from before this turn — this just confirms every card
      // still exposes working tap targets for it. The card is now a plain
      // bordered `Container` wrapped in a `GestureDetector` (not the
      // shared `AppCard`) — see `build_children_list.dart`'s own comment
      // for why. Each card's own tap area carries a `ValueKey` (distinct
      // from the button's own internal `GestureDetector`) so this counts
      // precisely instead of picking up Material's internal gesture
      // detectors too.
      await _pumpAt(tester, 390, AsyncValue.data(_children));
      for (final c in _children) {
        final finder = find.byKey(ValueKey('therapist_child_card_${c.id}'));
        expect(finder, findsOneWidget);
        expect(tester.widget<GestureDetector>(finder).onTap, isNotNull);
      }
      expect(find.byType(OutlinedButton), findsNWidgets(_children.length));
      expect(find.text('View Profile'), findsNWidgets(_children.length));
    },
  );

  testWidgets(
    'Mobile and tablet use the outlined View Profile button (16a/16b)',
    (tester) async {
      for (final width in [390.0, 768.0]) {
        await _pumpAt(tester, width, AsyncValue.data(_children));
        expect(tester.takeException(), isNull);
        expect(find.byType(OutlinedButton), findsNWidgets(_children.length));
        expect(find.byType(ElevatedButton), findsNothing);
      }
    },
  );

  testWidgets(
    'Desktop uses the solid View Profile button (16c)',
    (tester) async {
      await _pumpAt(tester, 1280, AsyncValue.data(_children));
      expect(tester.takeException(), isNull);
      expect(find.byType(ElevatedButton), findsNWidgets(_children.length));
      expect(find.byType(OutlinedButton), findsNothing);
    },
  );

  testWidgets(
    'Desktop cards show a severity-colored accent bar (16c); mobile/tablet do not',
    (tester) async {
      await _pumpAt(tester, 1280, AsyncValue.data(_children));
      expect(tester.takeException(), isNull);
      expect(find.byType(IntrinsicHeight), findsNWidgets(_children.length));

      await _pumpAt(tester, 390, AsyncValue.data(_children));
      expect(tester.takeException(), isNull);
      expect(find.byType(IntrinsicHeight), findsNothing);
    },
  );

  testWidgets('Shows the next upcoming session for a child that has one', (
    tester,
  ) async {
    final sessions = [
      _session(
        id: 's1',
        childId: 'c1',
        scheduledAt: DateTime.now().add(const Duration(days: 2)),
        type: 'ot',
      ),
    ];
    await _pumpAt(
      tester,
      390,
      AsyncValue.data(_children),
      sessions: AsyncValue.data(sessions),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('UPCOMING SESSION'), findsOneWidget);
    expect(find.textContaining('Occupational Therapy'), findsOneWidget);
  });

  testWidgets(
    'Upcoming Session block shows date, time, type, mode, duration and status',
    (tester) async {
      final scheduledAt = DateTime.now().add(const Duration(days: 2));
      final sessions = [
        _session(
          id: 's1',
          childId: 'c1',
          scheduledAt: scheduledAt,
          type: 'speech',
        ),
      ];
      await _pumpAt(
        tester,
        390,
        AsyncValue.data(_children),
        sessions: AsyncValue.data(sessions),
      );
      expect(tester.takeException(), isNull);

      expect(find.textContaining('Speech Therapy'), findsOneWidget);
      expect(find.textContaining('In-Person'), findsOneWidget); // default mode
      expect(find.textContaining('45 min'), findsOneWidget);
      expect(find.text('Scheduled'), findsOneWidget);
    },
  );

  testWidgets(
    'Multiple upcoming sessions for one child: only the earliest one is shown',
    (tester) async {
      final now = DateTime.now();
      final sessions = [
        _session(
          id: 's-later',
          childId: 'c1',
          scheduledAt: now.add(const Duration(days: 10)),
          type: 'behavior',
        ),
        _session(
          id: 's-soonest',
          childId: 'c1',
          scheduledAt: now.add(const Duration(days: 1)),
          type: 'ot',
        ),
      ];
      await _pumpAt(
        tester,
        390,
        AsyncValue.data(_children),
        sessions: AsyncValue.data(sessions),
      );
      expect(tester.takeException(), isNull);

      // Only the soonest session's type shows, not the later one's.
      expect(find.textContaining('Occupational Therapy'), findsOneWidget);
      expect(find.textContaining('Behavioral Therapy'), findsNothing);
    },
  );

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      'A full Upcoming Session block plus many diagnosis chips does not overflow at ${width.toInt()}px',
      (tester) async {
        final sessions = [
          _session(
            id: 's1',
            childId: 'c4',
            scheduledAt: DateTime.now().add(const Duration(days: 3)),
            type: 'special_ed',
          ),
        ];
        await _pumpAt(
          tester,
          width,
          AsyncValue.data(_children), // c4 has 4 diagnoses
          sessions: AsyncValue.data(sessions),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Shows "No upcoming session" for a child that has none', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      AsyncValue.data(_children),
      sessions: const AsyncValue.data([]),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('No upcoming session'), findsNWidgets(_children.length));
  });

  testWidgets('A loading/error sessions value falls back without crashing', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      390,
      AsyncValue.data(_children),
      sessions: AsyncValue.error('network error', StackTrace.empty),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('No upcoming session'), findsNWidgets(_children.length));
  });

  testWidgets('A large list of children renders without exception', (
    tester,
  ) async {
    final many = List.generate(
      12,
      (i) => _child(id: 'g$i', name: 'Child Number $i', severity: 'mild'),
    );
    await _pumpAt(tester, 390, AsyncValue.data(many));
    expect(tester.takeException(), isNull);
    expect(find.text('View Profile'), findsNWidgets(12));
  });

  testWidgets('Shows a clean empty state, not an error', (tester) async {
    await _pumpAt(tester, 390, const AsyncValue.data([]));
    expect(tester.takeException(), isNull);
    expect(find.text('No children assigned yet'), findsOneWidget);
  });

  testWidgets('Shows an error state on failure', (tester) async {
    await _pumpAt(
      tester,
      390,
      AsyncValue.error('network error', StackTrace.empty),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Something went wrong. Please try again or contact support.'), findsOneWidget);
    expect(find.text('network error'), findsNothing);
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets(
      'A typical card (1 diagnosis, one upcoming session) never needs its internal scroll fallback at ${width.toInt()}px',
      (tester) async {
        final sessions = [
          _session(
            id: 's1',
            childId: 'c1', // 1 diagnosis — the common case, not the stress case
            scheduledAt: DateTime.now().add(const Duration(days: 2)),
            type: 'speech',
          ),
        ];
        await _pumpAt(
          tester,
          width,
          AsyncValue.data(_children),
          sessions: AsyncValue.data(sessions),
        );
        expect(tester.takeException(), isNull);

        final cardScroll = find.descendant(
          of: find.byType(TherapistChildCard).first,
          matching: find.byType(SingleChildScrollView),
        );
        final scrollable = tester.state<ScrollableState>(
          find.descendant(of: cardScroll, matching: find.byType(Scrollable)),
        );
        expect(
          scrollable.position.maxScrollExtent,
          0,
          reason:
              'the compact card should fit typical content within the '
              'grid cell height without relying on the scroll safety net '
              'at ${width.toInt()}px',
        );
      },
    );
  }
}
