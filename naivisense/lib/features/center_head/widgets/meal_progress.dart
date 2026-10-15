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

const _dayNames = [
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
];

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Whether [meal] was actually expected on [day], per its own real
/// schedule — same `daysOfWeek`/`DateTime.weekday` matching convention as
/// `task_progress.dart`'s `_isExpectedOn`.
bool _isExpectedOn(Meal meal, DateTime day) {
  if (meal.frequency != 'weekly') return true;
  if (meal.daysOfWeek.isEmpty) return false;
  final dayName = _dayNames[day.weekday - 1];
  return meal.daysOfWeek.any((d) => d.toLowerCase() == dayName);
}

/// The single log that "counts" for [day] — the most recently logged one,
/// if a meal was somehow logged more than once in a day.
MealLogEntry? _logForDay(List<MealLogEntry> logsForMeal, DateTime day) {
  MealLogEntry? best;
  for (final log in logsForMeal) {
    final logDay = log.logDate ?? log.loggedAt;
    if (logDay == null || !_sameDay(logDay, day)) continue;
    if (best == null ||
        (log.loggedAt != null &&
            (best.loggedAt == null || log.loggedAt!.isAfter(best.loggedAt!))))
      best = log;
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

  final todayLog = _logForDay(logsForMeal, today);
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
    approvedThisWeek: days.where((d) => d.status == 'approved').length,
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
    for (final day in progress.last7Days) {
      if (!day.expected) continue;
      expected++;
      if (day.status == 'approved') approved++;
      if (day.status == 'pending') pending++;
    }
  }

  return PlanWeeklyRollup(
    approved: approved,
    pending: pending,
    expected: expected,
  );
}
