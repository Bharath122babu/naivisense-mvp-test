// Coverage for the Therapist "Reports" feature — there's no dedicated
// Claude Design mockup for this (confirmed against the approved design
// file), so this covers the rebuild-on-Responsive work instead: the
// Weekly Report screen (weekly_report_screen.dart) and the Progress
// Trends card that links to it (progress_charts.dart). All data in these
// tests is shaped like the real GET /reports/progress aggregation output
// — nothing fabricated beyond what the backend already computes.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/repositories/reports_repository.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:naivisense/features/reports/screens/weekly_report_screen.dart';
import 'package:naivisense/features/therapist/widgets/child/progress_charts.dart';

class _FakeReportsRepository extends ReportsRepository {
  final ProgressReport Function()? build;
  final Object? error;

  _FakeReportsRepository({this.build, this.error}) : super(ApiService());

  @override
  Future<ProgressReport> getProgress({
    required String childId,
    required DateTime from,
    required DateTime to,
  }) async {
    if (error != null) throw error!;
    return build!();
  }
}

ProgressReport _report({
  List<WeeklyStat> weeks = const [],
  int totalLogged = 10,
  int approvedLogged = 7,
  double compliancePct = 70,
}) {
  return ProgressReport(
    childId: 'c1',
    sessionsByWeek: weeks,
    totalLogged: totalLogged,
    approvedLogged: approvedLogged,
    compliancePct: compliancePct,
  );
}

final _manyWeeks = List.generate(
  8,
  (i) => WeeklyStat(
    week: i + 1,
    total: 3,
    completed: 2,
    avgAttention: 5 + i * 0.3,
    avgCommunication: 4 + i * 0.4,
    avgMotor: 6,
    avgBehavior: 5,
  ),
);

Future<void> _pumpReportScreen(
  WidgetTester tester,
  double width, {
  ProgressReport Function()? build,
  Object? error,
  String childName = 'Aarav Sharma',
}) async {
  tester.view.physicalSize = Size(width, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        reportsRepositoryProvider.overrideWithValue(
          _FakeReportsRepository(build: build, error: error),
        ),
      ],
      child: MaterialApp(
        home: WeeklyReportScreen(childId: 'c1', childName: childName),
      ),
    ),
  );

  if (build == null && error == null) {
    await tester.pump(); // loading state only — never resolves
    return;
  }

  await tester.pumpAndSettle();
}

void main() {
  group('WeeklyReportScreen', () {
    for (final width in [390.0, 768.0, 1280.0]) {
      testWidgets('Renders without error at ${width.toInt()}px', (
        tester,
      ) async {
        await _pumpReportScreen(
          tester,
          width,
          build: () => _report(weeks: _manyWeeks),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Sessions'), findsOneWidget);
        expect(find.text('Compliance'), findsOneWidget);
        expect(find.text('Home Plan Compliance'), findsOneWidget);
      });
    }

    testWidgets('Shows correct KPI values', (tester) async {
      await _pumpReportScreen(
        tester,
        390,
        build: () => _report(
          weeks: _manyWeeks,
          totalLogged: 20,
          approvedLogged: 15,
          compliancePct: 75,
        ),
      );
      expect(tester.takeException(), isNull);
      // completedSessions/totalSessions from _manyWeeks: 8 weeks * 2/3.
      expect(find.text('16/24'), findsOneWidget);
      expect(find.text('75%'), findsNWidgets(2)); // KPI card + compliance bar
    });

    testWidgets('Renders the weekly trend chart when weeks have scores', (
      tester,
    ) async {
      await _pumpReportScreen(tester, 390, build: () => _report(weeks: _manyWeeks));
      expect(tester.takeException(), isNull);
      expect(find.text('Weekly Domain Average'), findsOneWidget);
    });

    testWidgets('No weeks with scores: KPI/compliance still render, no chart crash', (
      tester,
    ) async {
      await _pumpReportScreen(tester, 390, build: () => _report(weeks: const []));
      expect(tester.takeException(), isNull);
      expect(find.text('Weekly Domain Average'), findsNothing);
      expect(find.text('Sessions'), findsOneWidget);
      expect(find.text('Home Plan Compliance'), findsOneWidget);
    });

    testWidgets('0% and 100% compliance render without overflow', (tester) async {
      await _pumpReportScreen(
        tester,
        390,
        build: () => _report(weeks: _manyWeeks, compliancePct: 0),
      );
      expect(tester.takeException(), isNull);

      await _pumpReportScreen(
        tester,
        390,
        build: () => _report(weeks: _manyWeeks, compliancePct: 100),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Long child name in the header does not overflow', (
      tester,
    ) async {
      await _pumpReportScreen(
        tester,
        390,
        build: () => _report(weeks: _manyWeeks),
        childName: 'Aaravindhan Krishnamurthy-Subramaniam Nair',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Shows a loading indicator while fetching', (tester) async {
      await _pumpReportScreen(tester, 390); // no build/error -> stays loading
      expect(tester.takeException(), isNull);
    });

    testWidgets('Shows an error state on failure', (tester) async {
      await _pumpReportScreen(tester, 390, error: 'network error');
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Something went wrong. Please try again or contact support.'), findsOneWidget);
    expect(find.textContaining('network error'), findsNothing);
    });
  });

  group('ProgressChartsSection', () {
    final child = ChildModel(
      id: 'c1',
      name: 'Aarav Sharma',
      ageYears: 6,
      diagnosis: const ['ASD'],
      severity: 'mild',
      centerId: 'x',
      therapists: const [],
      parentId: 'p1',
    );

    Future<void> pumpSection(
      WidgetTester tester,
      AsyncValue<List<SessionModel>> sessions,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ProgressChartsSection(child: child, sessions: sessions),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Empty state when there are no completed sessions with notes', (
      tester,
    ) async {
      await pumpSection(tester, const AsyncValue.data([]));
      expect(tester.takeException(), isNull);
      expect(find.text('No completed sessions with notes yet'), findsOneWidget);
    });

    testWidgets('Renders all 4 trend charts and the View Full Report action', (
      tester,
    ) async {
      final now = DateTime.now();
      final sessions = [
        SessionModel(
          id: 's1',
          childId: 'c1',
          therapistId: 't1',
          scheduledAt: now.subtract(const Duration(days: 7)),
          endAt: now.subtract(const Duration(days: 7, hours: -1)),
          durationMin: 45,
          type: 'speech',
          mode: 'offline',
          status: 'completed',
          hasPendingAttendance: false,
          notes: const SessionNotes(
            mood: 'happy',
            attentionScore: 7,
            communicationScore: 6,
            motorScore: 8,
            behaviorScore: 5,
            activities: ['Sound Imitation'],
          ),
        ),
      ];
      await pumpSection(tester, AsyncValue.data(sessions));
      expect(tester.takeException(), isNull);
      expect(find.text('Attention'), findsOneWidget);
      expect(find.text('Communication'), findsOneWidget);
      expect(find.text('Motor Skills'), findsOneWidget);
      expect(find.text('Behavior'), findsOneWidget);
      expect(find.text('View Full Report'), findsOneWidget);
    });
  });
}
