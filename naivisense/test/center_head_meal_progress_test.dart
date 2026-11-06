// Coverage for `meal_progress.dart` — the diet-plan counterpart of
// `task_progress.dart`'s coverage: pure functions computing a meal's
// per-day/today completion state from the plan's raw `MealLog` entries
// (`adminChildMealLogsProvider`), with no backend aggregation involved.
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:naivisense/data/models/diet_plan.dart';
import 'package:naivisense/data/repositories/diet_plans_repository.dart';
import 'package:naivisense/features/center_head/widgets/meal_progress.dart';
import 'package:naivisense/features/center_head/widgets/task_progress.dart' show TodayStatus;

Meal _dailyMeal({String mealId = 'm1'}) {
  return Meal(
    mealId: mealId,
    name: 'Breakfast',
    mealTime: 'breakfast',
    scheduledTime: '08:00',
    foods: const [],
    caloriesApprox: 0,
    frequency: 'daily',
    daysOfWeek: const [],
  );
}

Meal _weeklyMeal({required List<String> daysOfWeek}) {
  return Meal(
    mealId: 'm2',
    name: 'Weekend Treat',
    mealTime: 'snack',
    scheduledTime: '16:30',
    foods: const [],
    caloriesApprox: 0,
    frequency: 'weekly',
    daysOfWeek: daysOfWeek,
  );
}

/// Real weekday name for [date], independently of `meal_progress.dart`'s
/// own day-name mapping.
String _weekdayNameOf(DateTime date) => DateFormat('EEEE').format(date).toLowerCase();

void main() {
  group('computeMealProgress — daily meal', () {
    test('No logs at all: today is notDone, all 7 days expected but empty', () {
      final now = DateTime(2026, 9, 11, 10);
      final progress = computeMealProgress(_dailyMeal(), const [], now: now);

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
        MealLogEntry(planId: 'p1', mealId: 'm1', status: 'approved', loggedAt: DateTime(2026, 9, 11, 8, 5)),
      ];
      final progress = computeMealProgress(_dailyMeal(), logs, now: now);

      expect(progress.today, TodayStatus.done);
      expect(progress.approvedThisWeek, 1);
      expect(progress.missedThisWeek, 6);
    });

    test('A pending log today: today is awaitingReview', () {
      final now = DateTime(2026, 9, 11, 10);
      final logs = [
        MealLogEntry(planId: 'p1', mealId: 'm1', status: 'pending', loggedAt: DateTime(2026, 9, 11, 8, 5)),
      ];
      final progress = computeMealProgress(_dailyMeal(), logs, now: now);

      expect(progress.today, TodayStatus.awaitingReview);
      expect(progress.approvedThisWeek, 0);
      expect(progress.missedThisWeek, 6);
    });

    test('A rejected log today: today is rejected, still not "missed"', () {
      final now = DateTime(2026, 9, 11, 10);
      final logs = [
        MealLogEntry(planId: 'p1', mealId: 'm1', status: 'rejected', loggedAt: DateTime(2026, 9, 11, 8, 5)),
      ];
      final progress = computeMealProgress(_dailyMeal(), logs, now: now);

      expect(progress.today, TodayStatus.rejected);
      expect(progress.missedThisWeek, 6);
    });

    test('Two logs the same day: the most recently logged one wins', () {
      final now = DateTime(2026, 9, 11, 10);
      final logs = [
        MealLogEntry(planId: 'p1', mealId: 'm1', status: 'rejected', loggedAt: DateTime(2026, 9, 11, 7)),
        MealLogEntry(planId: 'p1', mealId: 'm1', status: 'approved', loggedAt: DateTime(2026, 9, 11, 9)),
      ];
      final progress = computeMealProgress(_dailyMeal(), logs, now: now);

      expect(progress.today, TodayStatus.done);
    });

    test('A log for a different meal id is ignored', () {
      final now = DateTime(2026, 9, 11, 10);
      final logs = [
        MealLogEntry(planId: 'p1', mealId: 'some-other-meal', status: 'approved', loggedAt: now),
      ];
      final progress = computeMealProgress(_dailyMeal(), logs, now: now);

      expect(progress.today, TodayStatus.notDone);
    });

    test('lastLoggedAt/Status reflect the most recent log overall, even outside the 7-day window', () {
      final now = DateTime(2026, 9, 11, 10);
      final logs = [
        MealLogEntry(planId: 'p1', mealId: 'm1', status: 'approved', loggedAt: DateTime(2026, 8, 1, 8)),
      ];
      final progress = computeMealProgress(_dailyMeal(), logs, now: now);

      expect(progress.lastLoggedAt, DateTime(2026, 8, 1, 8));
      expect(progress.lastLoggedStatus, 'approved');
      expect(progress.missedThisWeek, 7);
    });
  });

  group('computeMealProgress — weekly meal on specific days', () {
    for (final day in ['fri', 'Friday', '4']) {
      test('Recognizes stored weekday $day', () {
        final meal = _weeklyMeal(daysOfWeek: [day]);
        final progress = computeMealProgress(meal, const [], now: DateTime(2026, 9, 11));
        expect(progress.last7Days.where((day) => day.expected).length, 1);
        expect(progress.last7Days.last.expected, isTrue);
      });
    }
    test('Only the meal\'s own listed days are "expected"; other days are neutral, not missed', () {
      final now = DateTime(2026, 9, 11, 10);
      final todayName = _weekdayNameOf(now);
      final meal = _weeklyMeal(daysOfWeek: [todayName]);

      final progress = computeMealProgress(meal, const [], now: now);

      final expectedDays = progress.last7Days.where((d) => d.expected).toList();
      expect(expectedDays, hasLength(1));
      expect(_weekdayNameOf(expectedDays.single.date), todayName);
      expect(progress.missedThisWeek, 1);
    });

    test('An empty days_of_week on a weekly meal expects nothing (no crash, no false misses)', () {
      final now = DateTime(2026, 9, 11, 10);
      final meal = _weeklyMeal(daysOfWeek: const []);

      final progress = computeMealProgress(meal, const [], now: now);

      expect(progress.last7Days.every((d) => !d.expected), isTrue);
      expect(progress.missedThisWeek, 0);
    });
  });

  group('computeMealsWeeklyRollup', () {
    for (final status in ['approved', 'pending', 'completed', 'rejected']) {
      test('Flexible weekly meal counts one occurrence with $status', () {
        final meal = _weeklyMeal(daysOfWeek: const []);
        final logs = [
          MealLogEntry(planId: 'p1', mealId: meal.mealId, status: status,
              logDate: DateTime(2026, 9, 7), loggedAt: DateTime(2026, 9, 7, 9)),
        ];
        final now = DateTime(2026, 9, 11);
        final progress = computeMealProgress(meal, logs, now: now);
        expect(progress.today, switch (status) {
          'approved' => TodayStatus.done,
          'rejected' => TodayStatus.rejected,
          _ => TodayStatus.awaitingReview,
        });
        final rollup = computeMealsWeeklyRollup([meal], logs, now: now);
        expect(rollup.expected, 1);
        expect(rollup.approved, status == 'approved' ? 1 : 0);
        expect(rollup.pending, status == 'pending' || status == 'completed' ? 1 : 0);
        final next = computeMealsWeeklyRollup([meal], logs, now: DateTime(2026, 9, 14));
        expect(next.expected, 1);
        expect(next.approved, 0);
        expect(next.pending, 0);
      });
    }
    test('Sums approved/pending/expected across every meal, from the same log list', () {
      final now = DateTime(2026, 9, 11, 10);
      final daily = _dailyMeal();
      final weekly = _weeklyMeal(daysOfWeek: [_weekdayNameOf(now)]);

      final logs = [
        MealLogEntry(planId: 'p1', mealId: daily.mealId, status: 'approved', loggedAt: now),
        MealLogEntry(planId: 'p1', mealId: weekly.mealId, status: 'pending', loggedAt: now),
      ];

      final rollup = computeMealsWeeklyRollup([daily, weekly], logs, now: now);

      // Daily meal: 7 expected days. Weekly meal: 1 expected day. 8 total.
      expect(rollup.expected, 8);
      expect(rollup.approved, 1);
      expect(rollup.pending, 1);
      expect(rollup.missed, 6);
      expect(rollup.fraction, closeTo(1 / 8, 0.0001));
    });

    test('No meals: a zero-expected rollup does not divide by zero', () {
      final rollup = computeMealsWeeklyRollup(const [], const []);
      expect(rollup.expected, 0);
      expect(rollup.fraction, 0);
    });
  });
}
