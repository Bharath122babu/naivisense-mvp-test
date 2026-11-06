import '../../../core/utils/plan_schedule.dart';
import '../../../data/models/home_plan.dart';
import '../../../data/repositories/home_plans_repository.dart';

/// A single home task's completion state *today* — the thing the
/// previous plain-card design had no way to show at all. Derived purely
/// from whether a [HomeTaskLog] exists for today and, if so, its
/// `status` — never a separate flag anyone has to set.
enum TodayStatus { notDone, awaitingReview, done, rejected }

/// One day in a task's 7-day streak strip.
class DayProgress {
  final DateTime date;

  /// Whether this task was actually expected on this day, per its own
  /// `frequency`/`daysOfWeek` — a daily task is expected every day; a
  /// weekly task only on its listed days. A day that isn't expected
  /// renders as a neutral dot, not a "missed" one.
  final bool expected;

  /// The log's status for this day, or `null` if nothing was logged.
  final String? status;

  const DayProgress({required this.date, required this.expected, this.status});

  /// Expected, but nothing was ever logged for it.
  bool get missed => expected && status == null;
}

/// Everything the redesigned task card's streak strip + today tag need,
/// computed once per task from the plan's already-loaded [HomeTaskLog]
/// entries (`adminChildTaskLogsProvider`) — no per-task fetch, no
/// backend aggregation.
class TaskProgress {
  final TodayStatus today;

  /// Oldest → today, 7 entries.
  final List<DayProgress> last7Days;
  final int approvedThisWeek;
  final int missedThisWeek;
  final DateTime? lastLoggedAt;
  final String? lastLoggedStatus;

  const TaskProgress({
    required this.today,
    required this.last7Days,
    required this.approvedThisWeek,
    required this.missedThisWeek,
    this.lastLoggedAt,
    this.lastLoggedStatus,
  });
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool _isExpectedOn(HomePlanTask task, DateTime day) =>
    !isFlexibleWeekly(task.frequency, task.daysOfWeek) &&
    isPlanItemScheduled(task.frequency, task.daysOfWeek, day);

/// Latest log for the day, or its calendar week for a flexible weekly task.
HomeTaskLogEntry? _logForDay(
  List<HomeTaskLogEntry> logsForTask,
  DateTime day, {
  bool flexibleWeek = false,
}) {
  HomeTaskLogEntry? best;
  for (final log in logsForTask) {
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

/// Computes [TaskProgress] for one task from the plan's full log list.
/// [now] is only a test seam — real callers omit it and get
/// `DateTime.now()`.
TaskProgress computeTaskProgress(
  HomePlanTask task,
  List<HomeTaskLogEntry> allLogs, {
  DateTime? now,
}) {
  final today = _dateOnly(now ?? DateTime.now());
  final logsForTask = allLogs.where((l) => l.taskId == task.taskId).toList();

  final days = <DayProgress>[
    for (var i = 6; i >= 0; i--)
      () {
        final day = today.subtract(Duration(days: i));
        return DayProgress(
          date: day,
          expected: _isExpectedOn(task, day),
          status: _logForDay(logsForTask, day)?.status,
        );
      }(),
  ];

  final flexibleWeek = isFlexibleWeekly(task.frequency, task.daysOfWeek);
  final todayLog = _logForDay(logsForTask, today, flexibleWeek: flexibleWeek);
  final todayStatus = switch (todayLog?.status) {
    'approved' => TodayStatus.done,
    'pending' || 'completed' => TodayStatus.awaitingReview,
    'rejected' => TodayStatus.rejected,
    _ => TodayStatus.notDone,
  };

  HomeTaskLogEntry? mostRecent;
  for (final log in logsForTask) {
    if (log.loggedAt == null) continue;
    if (mostRecent == null || log.loggedAt!.isAfter(mostRecent.loggedAt!)) {
      mostRecent = log;
    }
  }

  return TaskProgress(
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

/// Plan-wide "N of M tasks done this week" roll-up for the header's
/// progress ring — summed from the same per-task computation above, not
/// a second backend read.
class PlanWeeklyRollup {
  final int approved;
  final int pending;
  final int expected;

  const PlanWeeklyRollup({
    required this.approved,
    required this.pending,
    required this.expected,
  });

  int get missed => expected - approved - pending;

  double get fraction => expected == 0 ? 0 : approved / expected;
}

PlanWeeklyRollup computePlanWeeklyRollup(
  List<HomePlanTask> tasks,
  List<HomeTaskLogEntry> allLogs, {
  DateTime? now,
}) {
  var approved = 0;
  var pending = 0;
  var expected = 0;

  for (final task in tasks) {
    final progress = computeTaskProgress(task, allLogs, now: now);
    if (isFlexibleWeekly(task.frequency, task.daysOfWeek)) {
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
