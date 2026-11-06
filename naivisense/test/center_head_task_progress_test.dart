// Coverage for `task_progress.dart` — the pure functions computing a
// home-plan task's per-day/today completion state from the plan's raw
// `HomeTaskLog` entries (`adminChildTaskLogsProvider`), with no backend
// aggregation involved. This is the core logic behind the redesigned
// Home Plan's per-task streak strip + today status.
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/repositories/home_plans_repository.dart';
import 'package:naivisense/features/center_head/widgets/task_progress.dart';

HomePlanTask _dailyTask({String taskId = 't1', int targetCount = 1}) {
  return HomePlanTask(
    taskId: taskId,
    title: 'Mirror Speech Practice',
    description: '',
    icon: '🗣️',
    timeOfDay: 'morning',
    scheduledTime: '08:00',
    durationMin: 15,
    frequency: 'daily',
    daysOfWeek: const [],
    goals: const [],
    benefits: const [],
    materials: const [],
    instructions: const [],
    targetCount: targetCount,
    notes: '',
  );
}

HomePlanTask _weeklyTask({required List<String> daysOfWeek}) {
  return HomePlanTask(
    taskId: 't2',
    title: 'Sensory Break',
    description: '',
    icon: '🧸',
    timeOfDay: 'afternoon',
    scheduledTime: '16:30',
    durationMin: 20,
    frequency: 'weekly',
    daysOfWeek: daysOfWeek,
    goals: const [],
    benefits: const [],
    materials: const [],
    instructions: const [],
    targetCount: 1,
    notes: '',
  );
}

/// Real weekday name for [date], independently of `task_progress.dart`'s
/// own day-name mapping — so the test doesn't just re-assert whatever
/// mapping the implementation happens to use.
String _weekdayNameOf(DateTime date) => DateFormat('EEEE').format(date).toLowerCase();

void main() {
  group('computeTaskProgress — daily task', () {
    test('No logs at all: today is notDone, all 7 days expected but empty', () {
      final now = DateTime(2026, 9, 11, 10);
      final progress = computeTaskProgress(_dailyTask(), const [], now: now);

      expect(progress.today, TodayStatus.notDone);
      expect(progress.last7Days, hasLength(7));
      expect(progress.last7Days.every((d) => d.expected), isTrue);
      expect(progress.last7Days.every((d) => d.status == null), isTrue);
      expect(progress.approvedThisWeek, 0);
      expect(progress.missedThisWeek, 7);
      expect(progress.lastLoggedAt, isNull);
    });

    test('An approved log today: today is done', () {
      final now = DateTime(2026, 9, 11, 10);
      final logs = [
        HomeTaskLogEntry(planId: 'p1', taskId: 't1', status: 'approved', loggedAt: DateTime(2026, 9, 11, 8, 5)),
      ];
      final progress = computeTaskProgress(_dailyTask(), logs, now: now);

      expect(progress.today, TodayStatus.done);
      expect(progress.approvedThisWeek, 1);
      expect(progress.missedThisWeek, 6);
    });

    test('A pending log today: today is awaitingReview', () {
      final now = DateTime(2026, 9, 11, 10);
      final logs = [
        HomeTaskLogEntry(planId: 'p1', taskId: 't1', status: 'pending', loggedAt: DateTime(2026, 9, 11, 8, 5)),
      ];
      final progress = computeTaskProgress(_dailyTask(), logs, now: now);

      expect(progress.today, TodayStatus.awaitingReview);
      // A pending log doesn't count as "approved" or as "missed" — it's
      // neither done nor silently skipped.
      expect(progress.approvedThisWeek, 0);
      expect(progress.missedThisWeek, 6);
    });

    test('A rejected log today: today is rejected, still not "missed"', () {
      final now = DateTime(2026, 9, 11, 10);
      final logs = [
        HomeTaskLogEntry(planId: 'p1', taskId: 't1', status: 'rejected', loggedAt: DateTime(2026, 9, 11, 8, 5)),
      ];
      final progress = computeTaskProgress(_dailyTask(), logs, now: now);

      expect(progress.today, TodayStatus.rejected);
      expect(progress.missedThisWeek, 6);
    });

    test('Two logs the same day: the most recently logged one wins', () {
      final now = DateTime(2026, 9, 11, 10);
      final logs = [
        HomeTaskLogEntry(planId: 'p1', taskId: 't1', status: 'rejected', loggedAt: DateTime(2026, 9, 11, 7)),
        HomeTaskLogEntry(planId: 'p1', taskId: 't1', status: 'approved', loggedAt: DateTime(2026, 9, 11, 9)),
      ];
      final progress = computeTaskProgress(_dailyTask(), logs, now: now);

      expect(progress.today, TodayStatus.done);
    });

    test('A log for a different task id is ignored', () {
      final now = DateTime(2026, 9, 11, 10);
      final logs = [
        HomeTaskLogEntry(planId: 'p1', taskId: 'some-other-task', status: 'approved', loggedAt: now),
      ];
      final progress = computeTaskProgress(_dailyTask(), logs, now: now);

      expect(progress.today, TodayStatus.notDone);
    });

    test('lastLoggedAt/Status reflect the most recent log overall, even outside the 7-day window', () {
      final now = DateTime(2026, 9, 11, 10);
      final logs = [
        HomeTaskLogEntry(planId: 'p1', taskId: 't1', status: 'approved', loggedAt: DateTime(2026, 8, 1, 8)),
      ];
      final progress = computeTaskProgress(_dailyTask(), logs, now: now);

      expect(progress.lastLoggedAt, DateTime(2026, 8, 1, 8));
      expect(progress.lastLoggedStatus, 'approved');
      // Outside the 7-day window entirely, so none of the streak days
      // show it and it still counts as "missed" for each expected day.
      expect(progress.missedThisWeek, 7);
    });
  });

  group('computeTaskProgress — weekly task on specific days', () {
    for (final day in ['fri', 'Friday', '4']) {
      test('Recognizes stored weekday $day', () {
        final task = _weeklyTask(daysOfWeek: [day]);
        final progress = computeTaskProgress(task, const [], now: DateTime(2026, 9, 11));
        expect(progress.last7Days.where((day) => day.expected).length, 1);
        expect(progress.last7Days.last.expected, isTrue);
      });
    }
    test('Only the task\'s own listed days are "expected"; other days are neutral, not missed', () {
      final now = DateTime(2026, 9, 11, 10);
      final todayName = _weekdayNameOf(now);
      // Weekly, expected only "today" out of the 7-day window — every
      // other day in the window is neither expected nor missed.
      final task = _weeklyTask(daysOfWeek: [todayName]);

      final progress = computeTaskProgress(task, const [], now: now);

      final expectedDays = progress.last7Days.where((d) => d.expected).toList();
      expect(expectedDays, hasLength(1));
      expect(_weekdayNameOf(expectedDays.single.date), todayName);
      // Only the one expected (and unlogged) day counts as missed.
      expect(progress.missedThisWeek, 1);
    });

    test('An empty days_of_week on a weekly task expects nothing (no crash, no false misses)', () {
      final now = DateTime(2026, 9, 11, 10);
      final task = _weeklyTask(daysOfWeek: const []);

      final progress = computeTaskProgress(task, const [], now: now);

      expect(progress.last7Days.every((d) => !d.expected), isTrue);
      expect(progress.missedThisWeek, 0);
    });
  });

  group('computePlanWeeklyRollup', () {
    for (final status in ['approved', 'pending', 'completed', 'rejected']) {
      test('Flexible weekly task counts one occurrence with $status', () {
        final task = _weeklyTask(daysOfWeek: const []);
        final logs = [
          HomeTaskLogEntry(planId: 'p1', taskId: task.taskId, status: status,
              logDate: DateTime(2026, 9, 7), loggedAt: DateTime(2026, 9, 7, 9)),
        ];
        final now = DateTime(2026, 9, 11);
        final progress = computeTaskProgress(task, logs, now: now);
        expect(progress.today, switch (status) {
          'approved' => TodayStatus.done,
          'rejected' => TodayStatus.rejected,
          _ => TodayStatus.awaitingReview,
        });
        final rollup = computePlanWeeklyRollup([task], logs, now: now);
        expect(rollup.expected, 1);
        expect(rollup.approved, status == 'approved' ? 1 : 0);
        expect(rollup.pending, status == 'pending' || status == 'completed' ? 1 : 0);
        final next = computePlanWeeklyRollup([task], logs, now: DateTime(2026, 9, 14));
        expect(next.expected, 1);
        expect(next.approved, 0);
        expect(next.pending, 0);
      });
    }
    test('Sums approved/pending/expected across every task, from the same log list', () {
      final now = DateTime(2026, 9, 11, 10);
      final daily = _dailyTask();
      final weekly = _weeklyTask(daysOfWeek: [_weekdayNameOf(now)]);

      final logs = [
        HomeTaskLogEntry(planId: 'p1', taskId: daily.taskId, status: 'approved', loggedAt: now),
        HomeTaskLogEntry(planId: 'p1', taskId: weekly.taskId, status: 'pending', loggedAt: now),
      ];

      final rollup = computePlanWeeklyRollup([daily, weekly], logs, now: now);

      // Daily task: 7 expected days. Weekly task: 1 expected day. 8 total.
      expect(rollup.expected, 8);
      expect(rollup.approved, 1);
      expect(rollup.pending, 1);
      expect(rollup.missed, 6);
      expect(rollup.fraction, closeTo(1 / 8, 0.0001));
    });

    test('No tasks: a zero-expected rollup does not divide by zero', () {
      final rollup = computePlanWeeklyRollup(const [], const []);
      expect(rollup.expected, 0);
      expect(rollup.fraction, 0);
    });
  });
}
