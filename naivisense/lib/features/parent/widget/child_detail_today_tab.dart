import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/models/alert.dart';
import 'package:naivisense/data/repositories/home_plans_repository.dart'
    show tasksForToday;
import 'package:naivisense/features/parent/providers/parent_provider.dart';
import 'package:naivisense/features/parent/widget/empty_hint.dart';
import 'package:naivisense/features/parent/widget/open_alerts_section.dart';
import 'package:naivisense/features/parent/widget/section_header.dart';
import 'package:naivisense/features/parent/widget/session_card.dart';
import 'package:naivisense/features/parent/widget/task_card.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;

/// Resolves a session's therapist name against the child's already-loaded
/// therapist assignments — no new API call, matching by therapist id since
/// a child can have more than one assigned therapist. Same lookup already
/// used by `ChildDetailHistoryTab`.
String? _therapistNameFor(ChildModel child, String therapistId) {
  for (final t in child.therapists) {
    if (t.therapistId == therapistId) return t.therapistName;
  }
  return null;
}

/// Today tab — §3c of the approved Parent redesign.
///
/// Fixes the "two sections, one job" bug: the old screen rendered
/// `NextSessionSection` twice back to back ("Pending Attendance" and
/// "Upcoming Sessions", same widget, same data shape, different filter).
/// This merges both into one deduplicated, date-sorted list using the
/// existing [SessionCard] (which already owns the attendance-confirm flow
/// via `attendanceProvider` — untouched here).
///
/// Layout: mobile stacks sessions above tasks in one column; tablet/desktop
/// split into a two-column `Row` (sessions | alerts+tasks) so wide screens
/// aren't a stretched single column. Both columns simply size to their own
/// content — no `Expanded`/`IntrinsicHeight` cross-stretching between them
/// and no nested scroll views — so the tab keeps scrolling as the one
/// `SingleChildScrollView` `ChildDetailScreen` already wraps every tab in;
/// a long session list or a long task list just makes that single scroll
/// region taller, same as the existing mobile layout already does.
class ChildDetailTodayTab extends ConsumerWidget {
  final ChildModel child;
  final AsyncValue<List<SessionModel>> pendingAttendance;
  final AsyncValue<List<SessionModel>> upcomingSessions;
  final AsyncValue<List<AlertModel>> alerts;
  final AsyncValue<HomePlanModel?> plan;

  const ChildDetailTodayTab({
    super.key,
    required this.child,
    required this.pendingAttendance,
    required this.upcomingSessions,
    required this.alerts,
    required this.plan,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    final sessions = _SessionsSection(
      child: child,
      pendingAttendance: pendingAttendance,
      upcomingSessions: upcomingSessions,
    );

    final tasks = _TasksSection(alerts: alerts, plan: plan);

    if (r.isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          sessions,
          SizedBox(height: r.sectionSpacing),
          tasks,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 3, child: sessions),
        r.gapW(24, tablet: 28, desktop: 32),
        Expanded(flex: 2, child: tasks),
      ],
    );
  }
}

/// Left column (tablet/desktop) — "Today"'s session list. A plain
/// [StatelessWidget]: it only reads the already-resolved [AsyncValue]s
/// passed in, no provider watches of its own.
class _SessionsSection extends StatefulWidget {
  final ChildModel child;
  final AsyncValue<List<SessionModel>> pendingAttendance;
  final AsyncValue<List<SessionModel>> upcomingSessions;

  const _SessionsSection({
    required this.child,
    required this.pendingAttendance,
    required this.upcomingSessions,
  });

  @override
  State<_SessionsSection> createState() => _SessionsSectionState();
}

class _SessionsSectionState extends State<_SessionsSection> {
  int _visible = 3;
  ChildModel get child => widget.child;
  AsyncValue<List<SessionModel>> get pendingAttendance =>
      widget.pendingAttendance;
  AsyncValue<List<SessionModel>> get upcomingSessions =>
      widget.upcomingSessions;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final loading = pendingAttendance.isLoading || upcomingSessions.isLoading;

    final pending = pendingAttendance.valueOrNull;
    final upcoming = upcomingSessions.valueOrNull;
    final hasError =
        (pendingAttendance.hasError && pending == null) ||
        (upcomingSessions.hasError && upcoming == null);

    final seen = <String>{};
    final merged = <SessionModel>[
      for (final s in pending ?? const <SessionModel>[])
        if (seen.add(s.id)) s,
      for (final s in upcoming ?? const <SessionModel>[])
        if (seen.add(s.id)) s,
    ]..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Sessions & attendance',
          icon: Icons.today_outlined,
        ),

        r.gapH(16),

        if (loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: CircularProgressIndicator(),
            ),
          )
        else if (hasError)
          const EmptyHint(
            message: 'Unable to load sessions',
            icon: Icons.error_outline,
          )
        else if (merged.isEmpty)
          const EmptyHint(
            message: 'No sessions scheduled',
            icon: Icons.event_busy_outlined,
          )
        else
          Column(
            children: [
              for (final session in merged.take(_visible))
                Padding(
                  padding: EdgeInsets.only(bottom: r.h(12)),
                  child: SessionCard(
                    child: child,
                    session: session,
                    showAttendanceButton: session.hasPendingAttendance,
                    therapistName: _therapistNameFor(
                      child,
                      session.therapistId,
                    ),
                  ),
                ),
            ],
          ),
        if (!loading && !hasError && merged.length > _visible)
          TextButton(
            onPressed: () => setState(() => _visible += 3),
            child: Text(
              'Show more sessions (${merged.length - _visible} remaining)',
            ),
          ),
        if (_visible > 3)
          TextButton(
            onPressed: () => setState(() => _visible = 3),
            child: const Text('Show fewer sessions'),
          ),
      ],
    );
  }
}

/// Right column (tablet/desktop) — open alerts + the task checklist. A
/// [ConsumerWidget] (unlike [_SessionsSection]) because the task list needs
/// persisted task logs for each card's "done today" state.
class _TasksSection extends ConsumerWidget {
  final AsyncValue<List<AlertModel>> alerts;
  final AsyncValue<HomePlanModel?> plan;

  const _TasksSection({required this.alerts, required this.plan});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(parentTodayClockProvider);
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OpenAlertsSection(alerts: alerts),

        r.gapH(20),

        const SectionHeader(
          title: "Today's tasks",
          icon: Icons.checklist_outlined,
        ),

        r.gapH(16),

        plan.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const EmptyHint(
            message: 'Unable to load home plan',
            icon: Icons.error_outline,
          ),
          data: (homePlan) {
            // Was `homePlan == null || homePlan.tasks.isEmpty` — a plan
            // that exists (backend returned it, is_active) but happens to
            // have zero tasks was shown as "No active home plan", which is
            // simply wrong: there IS an active plan, it just has no tasks
            // yet. Only an actually-missing plan gets that message now;
            // an active-but-taskless plan still shows its own card.
            if (homePlan == null) {
              return const EmptyHint(
                message: 'No active home plan',
                icon: Icons.home_outlined,
              );
            }

            final taskLogs = ref.watch(
              parentTaskLogsProvider(homePlan.childId),
            );
            if (taskLogs.isLoading) {
              return const LinearProgressIndicator(
                semanticsLabel: 'Loading task completion',
              );
            }
            if (taskLogs.hasError) {
              return sw.ErrorWidget(
                message: ErrorHandlerService.handle(taskLogs.error!).message,
                onRetry: () =>
                    ref.invalidate(parentTaskLogsProvider(homePlan.childId)),
              );
            }
            final logs = taskLogs.valueOrNull ?? const [];
            final tasks = tasksForToday(homePlan, logs);

            return _HomePlanCard(
              plan: homePlan,
              doneCount: tasks.where((entry) => entry.logged).length,
              total: tasks.length,
              r: r,
              child: tasks.isEmpty
                  ? EmptyHint(
                      message: homePlan.isCurrent
                          ? 'No tasks scheduled for today'
                          : 'This plan is outside its active dates. Contact your care team.',
                    )
                  : Column(
                      children: [
                        for (final entry in tasks)
                          TaskCard(
                            task: entry.task,
                            planId: homePlan.id,
                            logged: entry.logged,
                            reviewStatus: entry.reviewStatus,
                            enabled: homePlan.isCurrent,
                            onLogged: () => ref.invalidate(
                              parentTaskLogsProvider(homePlan.childId),
                            ),
                            onUnlogged: () => ref.invalidate(
                              parentTaskLogsProvider(homePlan.childId),
                            ),
                          ),
                      ],
                    ),
            );
          },
        ),

        r.gapH(8),
      ],
    );
  }
}

/// Home plan card — title, goal summary, and completion state, wrapping
/// the (unchanged) task checklist below it. Previously there was no card
/// here at all: just a bare list of [TaskCard]s under the "Today's tasks"
/// header, with no visible plan title/description/progress anywhere on
/// this tab.
class _HomePlanCard extends StatelessWidget {
  final HomePlanModel plan;
  final int doneCount;
  final int total;
  final Responsive r;
  final Widget child;

  const _HomePlanCard({
    required this.plan,
    required this.doneCount,
    required this.total,
    required this.r,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final progress = total == 0 ? 0.0 : doneCount / total;

    return Container(
      width: double.infinity,
      padding: r.allPadding(16, tablet: 18, desktop: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Title is never truncated — it wraps onto as many lines as
              // it needs; the completion badge stays pinned to the top
              // via the Row's crossAxisAlignment.start above.
              Expanded(
                child: Text(
                  plan.title.trim().isEmpty ? 'Home Plan' : plan.title,
                  softWrap: true,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: r.sp(15, tablet: 16, desktop: 17),
                  ),
                ),
              ),

              r.gapW(8),

              if (total > 0)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: r.w(9),
                    vertical: r.h(4),
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.mintGreen.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    '$doneCount of $total done',
                    style: TextStyle(
                      color: AppColors.mintGreen,
                      fontWeight: FontWeight.w700,
                      fontSize: r.sp(11, tablet: 11.5, desktop: 12),
                    ),
                  ),
                ),
            ],
          ),

          // Description is never truncated either — same reasoning as the
          // title above.
          if (plan.description.trim().isNotEmpty) ...[
            r.gapH(6),
            Text(
              plan.description,
              softWrap: true,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: r.sp(12.5, tablet: 13, desktop: 13.5),
                height: 1.4,
              ),
            ),
          ],

          if (total > 0) ...[
            r.gapH(10),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: r.h(6),
                backgroundColor: AppColors.card,
                valueColor: const AlwaysStoppedAnimation(AppColors.mintGreen),
              ),
            ),
          ],

          r.gapH(14),

          child,
        ],
      ),
    );
  }
}
