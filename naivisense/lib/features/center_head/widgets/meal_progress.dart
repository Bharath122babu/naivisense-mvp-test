import '../../../core/utils/plan_schedule.dart';
import '../../../data/models/diet_plan.dart';
import '../../../data/repositories/diet_plans_repository.dart';
import 'task_progress.dart' show TodayStatus, DayProgress, PlanWeeklyRollup;

/// Diet-plan counterpart of `task_progress.dart` — same shapes
/// (`TodayStatus`/`DayProgress`/`PlanWeeklyRollup`, reused directly rather
/// than redefined) and the same day-name/frequency matching logic,
/// adapted to [Meal]'s fields and [MealLogEntry]'s fields instead of
/// [HomePlanTask]'s/[HomeTaskLogEntry]'s.

/// Everything the redesigned meal card's streak strip + today tag need,
/// computed once per meal from the plan's already-loaded [MealLogEntry]
/// entries (`adminChildMealLogsProvider`) — no per-meal fetch, no backend
/// aggregation.
class MealProgress {
  final TodayStatus today;

  /// Oldest → today, 7 entries.
  final List<DayProgress> last7Days;
  final int approvedThisWeek;
  final int missedThisWeek;
  final DateTime? lastLoggedAt;
  final String? lastLoggedStatus;

  const MealProgress({
    required this.today,
    required this.last7Days,
    required this.approvedThisWeek,
    required this.missedThisWeek,
    this.lastLoggedAt,
    this.lastLoggedStatus,
  });
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whether [meal] was actually expected on [day], per its own real
/// schedule — same `daysOfWeek`/`DateTime.weekday` matching convention as
/// `task_progress.dart`'s `_isExpectedOn`.
bool _isExpectedOn(Meal meal, DateTime day) =>
    !isFlexibleWeekly(meal.frequency, meal.daysOfWeek) &&
    isPlanItemScheduled(meal.frequency, meal.daysOfWeek, day);

/// Latest log for the day, or its calendar week for a flexible weekly meal.
MealLogEntry? _logForDay(
  List<MealLogEntry> logsForMeal,
  DateTime day, {
  bool flexibleWeek = false,
}) {
  MealLogEntry? best;
  for (final log in logsForMeal) {
    final logDay = log.logDate ?? log.loggedAt;
    if (logDay == null ||
        !samePlanOccurrence(logDay, day, flexibleWeek: flexibleWeek)) {
      continue;
    }
    if (best == null ||
        (log.loggedAt != null &&
            (best.loggedAt == null || log.loggedAt!.isAfter(best.loggedAt!)))) {
      best = log;
    }
  }
  return best;
}

/// Computes [MealProgress] for one meal from the plan's full log list.
/// [now] is only a test seam — real callers omit it and get
/// `DateTime.now()`.
MealProgress computeMealProgress(
  Meal meal,
  List<MealLogEntry> allLogs, {
  DateTime? now,
}) {
  final today = _dateOnly(now ?? DateTime.now());
  final logsForMeal = allLogs.where((l) => l.mealId == meal.mealId).toList();

  final days = <DayProgress>[
    for (var i = 6; i >= 0; i--)
      () {
        final day = today.subtract(Duration(days: i));
        return DayProgress(
          date: day,
          expected: _isExpectedOn(meal, day),
          status: _logForDay(logsForMeal, day)?.status,
        );
      }(),
  ];

  final flexibleWeek = isFlexibleWeekly(meal.frequency, meal.daysOfWeek);
  final todayLog = _logForDay(logsForMeal, today, flexibleWeek: flexibleWeek);
  final todayStatus = switch (todayLog?.status) {
    'approved' => TodayStatus.done,
    'pending' || 'completed' => TodayStatus.awaitingReview,
    'rejected' => TodayStatus.rejected,
    _ => TodayStatus.notDone,
  };

  MealLogEntry? mostRecent;
  for (final log in logsForMeal) {
    if (log.loggedAt == null) continue;
    if (mostRecent == null || log.loggedAt!.isAfter(mostRecent.loggedAt!)) {
      mostRecent = log;
    }
  }

  return MealProgress(
    today: todayStatus,
    last7Days: days,
    approvedThisWeek: flexibleWeek
        ? (todayStatus == TodayStatus.done ? 1 : 0)
        : days.where((d) => d.status == 'approved').length,
    missedThisWeek: days.where((d) => d.missed).length,
    lastLoggedAt: mostRecent?.loggedAt,
    lastLoggedStatus: mostRecent?.status,
  );
}

/// Plan-wide "N of M meals done this week" roll-up for the header's
/// progress ring — summed from the same per-meal computation above, not a
/// second backend read.
PlanWeeklyRollup computeMealsWeeklyRollup(
  List<Meal> meals,
  List<MealLogEntry> allLogs, {
  DateTime? now,
}) {
  var approved = 0;
  var pending = 0;
  var expected = 0;

  for (final meal in meals) {
    final progress = computeMealProgress(meal, allLogs, now: now);
    if (isFlexibleWeekly(meal.frequency, meal.daysOfWeek)) {
      expected++;
      if (progress.today == TodayStatus.done) approved++;
      if (progress.today == TodayStatus.awaitingReview) pending++;
      continue;
    }
    for (final day in progress.last7Days) {
      if (!day.expected) continue;
      expected++;
      if (day.status == 'approved') approved++;
      if (day.status == 'pending' || day.status == 'completed') pending++;
    }
  }

  return PlanWeeklyRollup(
    approved: approved,
    pending: pending,
    expected: expected,
  );
}
