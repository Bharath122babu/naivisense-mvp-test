import 'package:flutter/material.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/repositories/home_plans_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/core/constants/app_constants.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/features/parent/widget/domain_score_row.dart';

void main() {
  test('mobile release requires explicit secure endpoints', () {
    for (final url in [
      '',
      'http://localhost:8000/api/v1',
      'https://localhost/api/v1',
      'http://app.example/api/v1',
    ]) {
      expect(
        () => validateReleaseEndpoints(
          release: true,
          web: false,
          api: url,
          socket: 'https://app.example',
        ),
        throwsStateError,
      );
    }
    expect(
      () => validateReleaseEndpoints(
        release: true,
        web: false,
        api: 'https://app.example/api/v1',
        socket: 'https://app.example',
      ),
      returnsNormally,
    );
    expect(
      () => validateReleaseEndpoints(
        release: false,
        web: false,
        api: '',
        socket: '',
      ),
      returnsNormally,
    );
    expect(
      () => validateReleaseEndpoints(
        release: true,
        web: true,
        api: '',
        socket: '',
      ),
      returnsNormally,
    );
  });
  test('zero scores are retained and missing domains stay absent', () {
    final scores = DomainScores.fromJson({
      'attention': 100,
      'fine_motor': 0,
      'gross_motor': 0,
      'academics': null,
    });
    expect(scores.toKeyedMap()['fine_motor'], 0);
    expect(scores.toKeyedMap().containsKey('academics'), isFalse);
    expect(scores.toKeyedMap().length, 3);
  });
  test(
    'today completion follows log date, preserving daily and weekly recurrence',
    () {
      final now = DateTime(2026, 10, 5);
      final daily = HomePlanTask.fromJson({
        'task_id': 'task',
        'frequency': 'daily',
      });
      final weekly = HomePlanTask.fromJson({
        'task_id': 'task',
        'frequency': 'weekly',
      });
      final yesterday = HomeTaskLogEntry.fromJson({
        'home_plan_id': 'plan',
        'task_id': 'task',
        'status': 'completed',
        'log_date': '2026-10-04',
        'logged_at': '2026-10-05T00:30:00Z',
      });
      expect(taskLoggedForPeriod(daily, [yesterday], now), isFalse);
      final today = HomeTaskLogEntry.fromJson({
        'home_plan_id': 'plan',
        'task_id': 'task',
        'status': 'completed',
        'log_date': '2026-10-05',
        'logged_at': '2026-10-04T23:00:00Z',
      });
      expect(taskLoggedForPeriod(daily, [today], now), isTrue);
      expect(
        taskLoggedForPeriod(daily, [today], DateTime(2026, 10, 6)),
        isFalse,
      );
      expect(
        taskLoggedForPeriod(weekly, [today], DateTime(2026, 10, 6)),
        isTrue,
      );
      expect(
        taskLoggedForPeriod(weekly, [today], DateTime(2026, 10, 12)),
        isFalse,
      );
    },
  );
  testWidgets('missing domain and measured zero have distinct labels', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              DomainScoreRow(domainKey: 'academics', score: null),
              DomainScoreRow(domainKey: 'attention', score: 0),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Not assessed'), findsOneWidget);
    expect(find.textContaining('0%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
