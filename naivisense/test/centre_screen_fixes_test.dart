import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/features/center_head/widgets/paged_roster_grid.dart';
import 'package:naivisense/features/center_head/widgets/recent_activity_section.dart';
import 'package:naivisense/features/center_head/widgets/quick_stats_section.dart';
import 'package:naivisense/features/center_head/widgets/next_session_card.dart';

void main() {
  testWidgets(
    'loading child facts never masquerade as zero sessions or no next booking',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const QuickStatsSection(
                  sessions: AsyncValue.loading(),
                  alerts: AsyncValue.loading(),
                ),
                NextSessionCard(
                  child: ChildModel.fromJson({}),
                  sessions: const AsyncValue.loading(),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('0'), findsNothing);
      expect(find.text('…'), findsNWidgets(3));
      expect(find.text('No upcoming session scheduled'), findsNothing);
      expect(find.text('Loading next session…'), findsOneWidget);
    },
  );
  testWidgets('phone roster is limited to three cards per page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PagedRosterGrid<int>(
              items: List.generate(200, (i) => i),
              itemBuilder: (_, i) => Text('Record $i'),
            ),
          ),
        ),
      ),
    );
    expect(find.text('1–3 of 200'), findsOneWidget);
    expect(find.text('Record 3'), findsNothing);
    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(find.text('4–6 of 200'), findsOneWidget);
    expect(find.text('Record 0'), findsNothing);
  });
  testWidgets(
    '200 roster entries build only six rows and page without a second scroll owner',
    (tester) async {
      final built = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PagedRosterGrid<int>(
                items: List.generate(200, (i) => i),
                itemBuilder: (_, i) {
                  built.add(i);
                  return SizedBox(height: 50, child: Text('Record $i'));
                },
              ),
            ),
          ),
        ),
      );
      expect(built.toSet(), {0, 1, 2, 3, 4, 5});
      expect(find.text('Record 6'), findsNothing);
      expect(find.text('1–6 of 200'), findsOneWidget);
      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      expect(find.text('Record 0'), findsNothing);
      expect(find.text('Record 6'), findsOneWidget);
      expect(find.text('7–12 of 200'), findsOneWidget);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
    },
  );
  testWidgets(
    'recent activity shows actual scheduled data and no dead placeholder',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            centreRecentSessionsProvider.overrideWith(
              (ref) async => [
                {
                  'child_name': 'Synthetic child',
                  'therapist_name': 'Synthetic therapist',
                  'status': 'completed',
                  'scheduled_at': '2026-11-04T10:00:00Z',
                },
              ],
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: RecentActivitySection(initiallyExpanded: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Synthetic child'), findsOneWidget);
      expect(find.text('completed · Synthetic therapist'), findsOneWidget);
      expect(find.text('Activity history is not available yet'), findsNothing);
    },
  );
  test('scalar IDs retain the additive care-team display names', () {
    final child = ChildModel.fromJson({
      '_id': 'child',
      'parent_id': 'parent',
      'parent_name': 'Parent name',
      'therapists': [
        {
          'therapist_id': 'clinician',
          'therapist_name': 'Clinician name',
          'therapy_type': 'speech',
        },
      ],
    });
    expect(child.parentId, 'parent');
    expect(child.parentName, 'Parent name');
    expect(child.therapists.single.therapistId, 'clinician');
    expect(child.therapists.single.therapistName, 'Clinician name');
  });
}
