import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/repositories/home_plans_repository.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../providers/center_head_provider.dart';
import 'empty_card.dart';
import 'loading_card.dart';
import 'plan_bullet_section.dart';
import 'section_header.dart';
import 'task_progress.dart';

/// Approved "Home Plan Timeline" redesign (Direction B, Day Timeline,
/// refined with per-task progress). Replaces the previous single long
/// card with: a header (title/status/dates/therapist/description/weekly
/// progress ring), a Morning/Afternoon/Evening timeline of expandable
/// task cards — each showing every field the backend already had but
/// this report never rendered (description, goals, benefits, materials,
/// instructions, per-task notes, schedule) plus a real per-task 7-day
/// streak + today status from [adminChildTaskLogsProvider] — and a
/// "Program Guidance" section (guidelines with their real category+
/// title, do's/don'ts, safety, all 4 caregiver-instruction groups,
/// notes) that's collapsed by default on mobile and always open beside
/// the timeline on tablet/desktop (the same left/right split
/// `ChildDetailPlanTab` already uses for Parent at these widths).
///
/// `child` is now required (previously only `plan` was) — resolving the
/// owning therapist's name uses the same `child.therapists` lookup
/// `NextSessionCard`/`SessionHistorySection`/`ScheduledSessionsSection`
/// already do.
class ActivePlanSection extends ConsumerWidget {
  final AsyncValue<HomePlanModel?> plan;
  final ChildModel child;

  const ActivePlanSection({super.key, required this.plan, required this.child});

  String _therapistName(String therapistId) {
    if (therapistId.isEmpty) return 'Not assigned';
    for (final t in child.therapists) {
      if (t.therapistId == therapistId) {
        if (t.therapistName != null && t.therapistName!.isNotEmpty)
          return t.therapistName!;
        break;
      }
    }
    return therapistId.length <= 8 ? therapistId : therapistId.substring(0, 8);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Home Plan',
          icon: Icons.assignment_outlined,
        ),

        r.gapH(12, tablet: 14, desktop: 16),

        plan.when(
          loading: () => const LoadingCard(),

          error: (e, _) => const EmptyCard(message: 'Could not load plan'),

          data: (p) {
            if (p == null) {
              return const EmptyCard(message: 'No active home plan');
            }

            // Only fetched once the plan (and so its id) is known — not
            // eagerly, and not a second child-level fetch.
            final taskLogs = ref.watch(adminChildTaskLogsProvider(p.id));

            return _HomePlanTimeline(
              r: r,
              plan: p,
              therapistName: _therapistName(p.therapistId),
              taskLogs: taskLogs.valueOrNull ?? const [],
            );
          },
        ),
      ],
    );
  }
}

bool _hasGuidance(HomePlanModel plan) {
  return plan.generalGuidelines.isNotEmpty ||
      plan.dos.isNotEmpty ||
      plan.donts.isNotEmpty ||
      plan.safety.isNotEmpty ||
      plan.caregiverInstructions != null ||
      plan.notes.trim().isNotEmpty;
}

/// The whole redesigned body: header, timeline, guidance — arranged
/// stacked on mobile, or header-then-two-columns on tablet/desktop.
class _HomePlanTimeline extends StatelessWidget {
  final Responsive r;
  final HomePlanModel plan;
  final String therapistName;
  final List<HomeTaskLogEntry> taskLogs;

  const _HomePlanTimeline({
    required this.r,
    required this.plan,
    required this.therapistName,
    required this.taskLogs,
  });

  @override
  Widget build(BuildContext context) {
    final rollup = computePlanWeeklyRollup(
      plan.tasks,
      taskLogs,
      now: plan.centerNow,
    );
    final header = _PlanHeader(
      r: r,
      plan: plan,
      therapistName: therapistName,
      rollup: rollup,
    );
    final timeline = _Timeline(r: r, plan: plan, taskLogs: taskLogs);
    final showGuidance = _hasGuidance(plan);

    if (r.isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          r.gapH(16),
          timeline,
          if (showGuidance) ...[
            r.gapH(16),
            _CollapsibleGuidance(r: r, plan: plan),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        r.gapH(20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Timeline and Program Guidance split the row evenly (was
            // 60:40, then 40:60 — settled on an even 50:50).
            Expanded(child: timeline),
            if (showGuidance) ...[
              r.gapW(24, tablet: 24, desktop: 32),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PROGRAM GUIDANCE',
                      style: TextStyle(
                        fontSize: r.sp(10.5),
                        fontWeight: FontWeight.w700,
                        letterSpacing: .4,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    r.gapH(10),
                    // Tablet/desktop only: each section below (Do's,
                    // Don'ts, Safety, Caregiver Instructions, ...) can be
                    // collapsed independently — mobile keeps its single
                    // outer toggle for the whole panel via
                    // `_CollapsibleGuidance` and never sets this.
                    _GuidanceBody(r: r, plan: plan, collapsible: true),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Title, Active badge, date range, therapist, description, and the
/// weekly progress ring — the one plan-wide number `getProgressReport`
/// already computes, surfaced here as a proper indicator instead of a
/// hidden report-only figure.
class _PlanHeader extends StatelessWidget {
  final Responsive r;
  final HomePlanModel plan;
  final String therapistName;
  final PlanWeeklyRollup rollup;

  const _PlanHeader({
    required this.r,
    required this.plan,
    required this.therapistName,
    required this.rollup,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: r.allPadding(13, tablet: 16, desktop: 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (plan.title.isNotEmpty)
                Expanded(
                  child: Text(
                    plan.title,
                    style: TextStyle(
                      fontSize: r.sp(14.5, tablet: 16, desktop: 17),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              if (plan.isActive) ...[
                r.gapW(8),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: r.w(8),
                    vertical: r.h(3),
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.mintGreen.withValues(alpha: .14),
                    borderRadius: r.borderRadius(8),
                  ),
                  child: Text(
                    'Active',
                    style: TextStyle(
                      color: AppColors.mintGreen,
                      fontWeight: FontWeight.w600,
                      fontSize: r.sp(10.5),
                    ),
                  ),
                ),
              ],
            ],
          ),

          r.gapH(7, tablet: 8, desktop: 8),

          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _MetaRow(
                icon: Icons.date_range_outlined,
                text:
                    '${AppDateUtils.formatDate(plan.startDate)} – ${AppDateUtils.formatDate(plan.endDate)}',
                r: r,
              ),
              _MetaRow(icon: Icons.person_outline, text: therapistName, r: r),
            ],
          ),

          if (plan.description.trim().isNotEmpty) ...[
            r.gapH(9, tablet: 10, desktop: 11),
            Text(
              plan.description,
              style: TextStyle(
                fontSize: r.sp(12, tablet: 12.5, desktop: 13),
                color: AppColors.textSecondary,
                height: 1.45,
              ),
            ),
          ],

          if (rollup.expected > 0) ...[
            r.gapH(12, tablet: 13, desktop: 14),
            Container(height: 1, color: AppColors.divider),
            r.gapH(12, tablet: 13, desktop: 14),
            Row(
              children: [
                SizedBox(
                  width: r.w(38),
                  height: r.w(38),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: rollup.fraction.clamp(0, 1),
                        strokeWidth: 4,
                        backgroundColor: AppColors.divider,
                        valueColor: const AlwaysStoppedAnimation(
                          AppColors.mintGreen,
                        ),
                      ),
                      Text(
                        '${(rollup.fraction * 100).round()}%',
                        style: TextStyle(
                          fontSize: r.sp(9),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                r.gapW(10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${rollup.approved} of ${rollup.expected} tasks done this week',
                        style: TextStyle(
                          fontSize: r.sp(12, tablet: 12.5, desktop: 13),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (rollup.pending > 0 || rollup.missed > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (rollup.pending > 0)
                              '${rollup.pending} awaiting your review',
                            if (rollup.missed > 0) '${rollup.missed} missed',
                          ].join(' · '),
                          style: TextStyle(
                            fontSize: r.sp(11),
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final Responsive r;

  const _MetaRow({required this.icon, required this.text, required this.r});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: r.icon(13, tablet: 14, desktop: 14),
          color: AppColors.textSecondary,
        ),
        r.gapW(5),
        Text(
          text,
          style: TextStyle(
            fontSize: r.sp(11.5, tablet: 12, desktop: 12.5),
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// Morning/Afternoon/Evening groups of expandable task cards, connected
/// by a plain vertical rail (a per-item line segment, not one shared
/// canvas painter — simpler and just as continuous when items sit flush
/// against each other).
class _Timeline extends StatelessWidget {
  final Responsive r;
  final HomePlanModel plan;
  final List<HomeTaskLogEntry> taskLogs;

  const _Timeline({
    required this.r,
    required this.plan,
    required this.taskLogs,
  });

  @override
  Widget build(BuildContext context) {
    final groups = [
      ('Morning', plan.morningTasks),
      ('Afternoon', plan.afternoonTasks),
      ('Evening', plan.eveningTasks),
    ].where((g) => g.$2.isNotEmpty).toList();

    if (groups.isEmpty) {
      return Text(
        'No tasks in this plan yet',
        style: TextStyle(
          color: AppColors.textSecondary,
          fontSize: r.sp(12.5),
          fontStyle: FontStyle.italic,
        ),
      );
    }

    final items = <_TimelineRow>[];
    for (final group in groups) {
      for (final task in group.$2) {
        items.add(
          _TimelineRow(
            period: task == group.$2.first ? group.$1 : null,
            task: task,
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: EdgeInsets.only(
              bottom: i == items.length - 1 ? 0 : r.h(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (items[i].period != null) ...[
                  if (i > 0) r.gapH(4),
                  Padding(
                    padding: EdgeInsets.only(left: r.w(26)),
                    child: Text(
                      items[i].period!.toUpperCase(),
                      style: TextStyle(
                        fontSize: r.sp(9.5),
                        fontWeight: FontWeight.w700,
                        letterSpacing: .4,
                        color: AppColors.centerHeadGradient.colors.last,
                      ),
                    ),
                  ),
                  r.gapH(6),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // A fixed-size dot + a short connector, not stretched
                    // to match the task card's own height — `IntrinsicHeight`
                    // + `Expanded` doing that stretching used to overflow
                    // badly the moment a card expanded, since a sibling
                    // containing `AnimatedSize` doesn't report a reliable
                    // intrinsic height mid-animation. The line no longer
                    // runs the card's full height, but nothing here can
                    // overflow regardless of how tall an expanded card gets.
                    SizedBox(
                      width: r.w(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          r.gapH(14),
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.surface,
                              border: Border.all(
                                color: AppColors.centerHeadGradient.colors.last,
                                width: 2,
                              ),
                            ),
                          ),
                          if (i != items.length - 1) ...[
                            r.gapH(4),
                            Container(
                              width: 2,
                              height: r.h(16),
                              color: AppColors.divider,
                            ),
                          ],
                        ],
                      ),
                    ),
                    r.gapW(10),
                    Expanded(
                      child: _TaskCard(
                        r: r,
                        task: items[i].task,
                        progress: computeTaskProgress(
                          items[i].task,
                          taskLogs,
                          now: plan.centerNow,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TimelineRow {
  final String? period;
  final HomePlanTask task;
  const _TimelineRow({required this.period, required this.task});
}

/// One task — collapsed shows the streak strip + today status; expanded
/// reveals every field `HomePlanTask` carries. Same `AnimatedSize`
/// accordion mechanics as Care Team/Scheduled Sessions elsewhere on this
/// screen.
class _TaskCard extends StatefulWidget {
  final Responsive r;
  final HomePlanTask task;
  final TaskProgress progress;

  const _TaskCard({
    required this.r,
    required this.task,
    required this.progress,
  });

  @override
  State<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<_TaskCard> {
  bool _open = false;

  (String, Color) get _todayTag => switch (widget.progress.today) {
    TodayStatus.done => ('Done today', AppColors.mintGreen),
    TodayStatus.awaitingReview => ('Awaiting review', AppColors.primaryBlue),
    TodayStatus.rejected => ('Rejected — redo', AppColors.softCoral),
    TodayStatus.notDone => ('Not done yet', AppColors.warmYellow),
  };

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final task = widget.task;
    final progress = widget.progress;
    final (tagLabel, tagColor) = _todayTag;
    final isDue = progress.today == TodayStatus.notDone;
    final expectedThisWeek = progress.last7Days.where((d) => d.expected).length;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(12),
        border: Border.all(
          color: isDue
              ? AppColors.warmYellow.withValues(alpha: .5)
              : AppColors.divider,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            borderRadius: r.borderRadius(12),
            child: Padding(
              padding: r.allPadding(11, tablet: 12, desktop: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      task.icon,
                      style: TextStyle(
                        fontSize: r.sp(17, tablet: 18, desktop: 18),
                      ),
                    ),
                  ),
                  r.gapW(9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                task.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: r.sp(12.5, tablet: 13, desktop: 13),
                                ),
                              ),
                            ),
                            r.gapW(6),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: r.w(6),
                                vertical: r.h(2.5),
                              ),
                              decoration: BoxDecoration(
                                color: tagColor.withValues(alpha: .14),
                                borderRadius: r.borderRadius(6),
                              ),
                              child: Text(
                                tagLabel,
                                style: TextStyle(
                                  fontSize: r.sp(8.5),
                                  fontWeight: FontWeight.w700,
                                  color: tagColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        r.gapH(4),
                        Row(
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final day in progress.last7Days) ...[
                                  _StreakDot(day: day),
                                  const SizedBox(width: 3),
                                ],
                              ],
                            ),
                            r.gapW(6),
                            Flexible(
                              child: Text(
                                '${progress.approvedThisWeek}/$expectedThisWeek this week',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: r.sp(9.5),
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? .5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Icon(
                      Icons.keyboard_arrow_down,
                      size: r.icon(18),
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _open
                  ? _TaskDetail(r: r, task: task, progress: progress)
                  : const SizedBox(width: double.infinity),
            ),
          ),
        ],
      ),
    );
  }
}

class _StreakDot extends StatelessWidget {
  final DayProgress day;

  const _StreakDot({required this.day});

  @override
  Widget build(BuildContext context) {
    Color color;
    BoxBorder? border;

    if (day.status == 'approved') {
      color = AppColors.mintGreen;
    } else if (day.status == 'pending') {
      color = AppColors.primaryBlue;
    } else if (day.status == 'rejected') {
      color = AppColors.softCoral;
    } else if (day.missed) {
      color = AppColors.softCoral.withValues(alpha: .12);
      border = Border.all(color: AppColors.softCoral, width: 1);
    } else {
      color = AppColors.divider;
    }

    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        border: border,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// Full field set for one task, revealed on expand. Every block is
/// conditional on the field actually having content — nothing here
/// invents a value the plan doesn't have.
class _TaskDetail extends StatelessWidget {
  final Responsive r;
  final HomePlanTask task;
  final TaskProgress progress;

  const _TaskDetail({
    required this.r,
    required this.task,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final modeParts = <String>[
      '${task.durationMin} min',
      task.frequency == 'weekly' && task.daysOfWeek.isNotEmpty
          ? task.daysOfWeek
                .map((d) => d[0].toUpperCase() + d.substring(1, 3))
                .join(', ')
          : 'daily',
      if (task.targetCount > 1) '×${task.targetCount}',
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        r.w(38, tablet: 40, desktop: 40),
        0,
        r.w(11, tablet: 12, desktop: 12),
        r.h(11, tablet: 12, desktop: 12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: r.allPadding(9, tablet: 10, desktop: 10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: r.borderRadius(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (progress.lastLoggedAt != null)
                  _ProgressLine(
                    r: r,
                    label: 'Last done',
                    value: AppDateUtils.timeAgo(progress.lastLoggedAt!),
                  ),
                _ProgressLine(
                  r: r,
                  label: 'Today',
                  value: switch (progress.today) {
                    TodayStatus.done => 'Approved',
                    TodayStatus.awaitingReview => 'Submitted, awaiting review',
                    TodayStatus.rejected => 'Rejected',
                    TodayStatus.notDone => 'Not logged yet',
                  },
                  valueColor: switch (progress.today) {
                    TodayStatus.done => AppColors.mintGreen,
                    TodayStatus.awaitingReview => AppColors.primaryBlue,
                    TodayStatus.rejected => AppColors.softCoral,
                    TodayStatus.notDone => AppColors.warmYellow,
                  },
                ),
              ],
            ),
          ),

          if (task.description.trim().isNotEmpty)
            ..._block(
              r,
              'Description',
              Text(task.description, style: _bodyStyle(r)),
            ),

          if (task.goals.isNotEmpty)
            ..._block(r, 'Goals', _bulletList(r, task.goals)),

          if (task.benefits.isNotEmpty)
            ..._block(r, 'Benefits', _bulletList(r, task.benefits)),

          if (task.materials.isNotEmpty)
            ..._block(
              r,
              'Materials',
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: task.materials
                    .map((m) => _MiniChip(r: r, text: m))
                    .toList(),
              ),
            ),

          if (task.instructions.isNotEmpty)
            ..._block(r, 'Steps', _bulletList(r, task.instructions)),

          if (task.notes.trim().isNotEmpty)
            ..._block(r, 'Notes', Text(task.notes, style: _bodyStyle(r))),

          ..._block(
            r,
            'Schedule',
            Text(modeParts.join(' · '), style: _bodyStyle(r)),
          ),
        ],
      ),
    );
  }

  TextStyle _bodyStyle(Responsive r) => TextStyle(
    fontSize: r.sp(11.5),
    color: AppColors.textPrimary,
    height: 1.45,
  );

  Widget _bulletList(Responsive r, List<String> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Padding(
            padding: EdgeInsets.only(bottom: r.h(3)),
            child: Text('•  $item', style: _bodyStyle(r)),
          ),
      ],
    );
  }

  // Each field (Description, Goals, Benefits, ...) now gets its own boxed
  // container — previously just a label + bare content, all fields ran
  // together with nothing to tell them apart at a glance.
  List<Widget> _block(Responsive r, String label, Widget content) {
    return [
      r.gapH(9),
      Container(
        width: double.infinity,
        padding: r.allPadding(9, tablet: 10, desktop: 10),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: r.borderRadius(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label.toUpperCase(),
              style: TextStyle(
                fontSize: r.sp(8.5),
                fontWeight: FontWeight.w700,
                letterSpacing: .3,
                color: AppColors.textSecondary,
              ),
            ),
            r.gapH(4),
            content,
          ],
        ),
      ),
    ];
  }
}

class _ProgressLine extends StatelessWidget {
  final Responsive r;
  final String label;
  final String value;
  final Color? valueColor;

  const _ProgressLine({
    required this.r,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: r.h(4)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: r.sp(10.5),
              color: AppColors.textSecondary,
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: r.sp(10.5),
                fontWeight: FontWeight.w700,
                color: valueColor ?? AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  final Responsive r;
  final String text;

  const _MiniChip({required this.r, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.w(8), vertical: r.h(3)),
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border.all(color: AppColors.divider),
        borderRadius: r.borderRadius(20),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: r.sp(10.5), color: AppColors.textSecondary),
      ),
    );
  }
}

/// Mobile only — the guidance content collapsed behind one toggle, same
/// `AnimatedSize` accordion pattern as everything else on this screen.
class _CollapsibleGuidance extends StatefulWidget {
  final Responsive r;
  final HomePlanModel plan;

  const _CollapsibleGuidance({required this.r, required this.plan});

  @override
  State<_CollapsibleGuidance> createState() => _CollapsibleGuidanceState();
}

class _CollapsibleGuidanceState extends State<_CollapsibleGuidance> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.r;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _open = !_open),
          borderRadius: r.borderRadius(12),
          child: Container(
            width: double.infinity,
            padding: r.allPadding(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.divider),
              borderRadius: r.borderRadius(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Program Guidance',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: r.sp(12.5),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        "Guidelines · Do's & Don'ts · Safety · Caregiver · Notes",
                        style: TextStyle(
                          fontSize: r.sp(10),
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: _open ? .5 : 0,
                  duration: const Duration(milliseconds: 220),
                  child: Icon(
                    Icons.keyboard_arrow_down,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        ClipRect(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(
                    padding: EdgeInsets.only(top: r.h(10)),
                    child: _GuidanceBody(r: r, plan: widget.plan),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ),
      ],
    );
  }
}

/// The guidance content itself — shared between the mobile collapsible
/// wrapper and the tablet/desktop always-open column.
///
/// [collapsible] (default `false`, mobile's setting) leaves every section
/// as a static block, same as before. Tablet/desktop passes `true` so
/// each section becomes its own independent accordion instead of one
/// long always-expanded column.
class _GuidanceBody extends StatelessWidget {
  final Responsive r;
  final HomePlanModel plan;
  final bool collapsible;

  const _GuidanceBody({
    required this.r,
    required this.plan,
    this.collapsible = false,
  });

  @override
  Widget build(BuildContext context) {
    final gap = r.gapH(10, tablet: 12, desktop: 12);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (plan.generalGuidelines.isNotEmpty) ...[
          _GuidelineList(
            r: r,
            guidelines: plan.generalGuidelines,
            collapsible: collapsible,
          ),
          gap,
        ],

        // Stacked one below another on every device (was side-by-side via
        // a Row on tablet/desktop) — Do's and Don'ts read as two distinct
        // lists, not a cramped two-column split.
        if (plan.dos.isNotEmpty) ...[
          PlanBulletSection(
            title: "Do's",
            icon: Icons.check_circle_outline,
            items: plan.dos,
            tint: AppColors.mintGreen,
            background: AppColors.mintGreen.withValues(alpha: .08),
            collapsible: collapsible,
          ),
          gap,
        ],
        if (plan.donts.isNotEmpty) ...[
          PlanBulletSection(
            title: "Don'ts",
            icon: Icons.cancel_outlined,
            items: plan.donts,
            tint: AppColors.softCoral,
            background: AppColors.softCoral.withValues(alpha: .08),
            collapsible: collapsible,
          ),
          gap,
        ],

        if (plan.safety.isNotEmpty) ...[
          PlanBulletSection(
            title: 'Safety',
            icon: Icons.shield_outlined,
            items: plan.safety,
            tint: AppColors.softCoral,
            background: AppColors.softCoral.withValues(alpha: .08),
            collapsible: collapsible,
          ),
          gap,
        ],

        if (plan.caregiverInstructions != null) ...[
          _CaregiverInstructionsBox(
            r: r,
            instructions: plan.caregiverInstructions!,
            collapsible: collapsible,
          ),
          gap,
        ],

        if (plan.notes.trim().isNotEmpty)
          PlanBulletSection(
            title: 'Notes',
            icon: Icons.sticky_note_2_outlined,
            items: [plan.notes],
            collapsible: collapsible,
          ),
      ],
    );
  }
}

/// General Guidelines' real shape — category + title + description —
/// not just the description alone, unlike the previous plain-card
/// design.
///
/// [collapsible] (see `_GuidanceBody`) — `false` on mobile (static),
/// `true` on tablet/desktop (its own independent accordion).
class _GuidelineList extends StatefulWidget {
  final Responsive r;
  final List<HomePlanGuideline> guidelines;
  final bool collapsible;

  const _GuidelineList({
    required this.r,
    required this.guidelines,
    this.collapsible = false,
  });

  @override
  State<_GuidelineList> createState() => _GuidelineListState();
}

class _GuidelineListState extends State<_GuidelineList> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final guidelines = widget.guidelines;

    final header = Row(
      children: [
        Icon(
          Icons.lightbulb_outline,
          size: r.icon(14, tablet: 15, desktop: 16),
          color: AppColors.primaryBlue,
        ),
        r.gapW(6),
        Expanded(
          child: Text(
            'General Guidelines',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: r.sp(12.5, tablet: 13.5, desktop: 14),
              color: AppColors.primaryBlue,
            ),
          ),
        ),
        if (widget.collapsible)
          AnimatedRotation(
            turns: _open ? .5 : 0,
            duration: const Duration(milliseconds: 220),
            child: Icon(
              Icons.keyboard_arrow_down,
              size: r.icon(16),
              color: AppColors.primaryBlue,
            ),
          ),
      ],
    );

    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        r.gapH(8),
        for (var i = 0; i < guidelines.length; i++)
          Padding(
            padding: EdgeInsets.only(
              bottom: i == guidelines.length - 1 ? 0 : r.h(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  guidelines[i].category.toUpperCase(),
                  style: TextStyle(
                    fontSize: r.sp(8.5),
                    fontWeight: FontWeight.w700,
                    letterSpacing: .3,
                    color: AppColors.primaryBlue,
                  ),
                ),
                if (guidelines[i].title.isNotEmpty)
                  Text(
                    guidelines[i].title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: r.sp(12),
                    ),
                  ),
                if (guidelines[i].description.isNotEmpty)
                  Text(
                    guidelines[i].description,
                    style: TextStyle(
                      fontSize: r.sp(11),
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: r.allPadding(12, tablet: 13, desktop: 13),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withValues(alpha: .08),
        borderRadius: r.borderRadius(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          widget.collapsible
              ? InkWell(
                  onTap: () => setState(() => _open = !_open),
                  child: header,
                )
              : header,
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _open ? list : const SizedBox(width: double.infinity),
            ),
          ),
        ],
      ),
    );
  }
}

/// The 4 caregiver-instruction groups inside one amber-tinted box —
/// today's plain-card version already listed all 4, kept here with the
/// same tint language the rest of Program Guidance now uses.
///
/// [collapsible] (see `_GuidanceBody`) — `false` on mobile (static),
/// `true` on tablet/desktop (its own independent accordion).
class _CaregiverInstructionsBox extends StatefulWidget {
  final Responsive r;
  final CaregiverInstructions instructions;
  final bool collapsible;

  const _CaregiverInstructionsBox({
    required this.r,
    required this.instructions,
    this.collapsible = false,
  });

  @override
  State<_CaregiverInstructionsBox> createState() =>
      _CaregiverInstructionsBoxState();
}

class _CaregiverInstructionsBoxState extends State<_CaregiverInstructionsBox> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final instructions = widget.instructions;

    final groups = {
      'Communication': instructions.communication,
      'Reward System': instructions.rewardSystem,
      'Routine Support': instructions.routineSupport,
      'What to Watch For': instructions.observationPoints,
    }..removeWhere((_, items) => items.isEmpty);

    if (groups.isEmpty) return const SizedBox.shrink();

    final header = Row(
      children: [
        Icon(
          Icons.family_restroom_outlined,
          size: r.icon(14, tablet: 15, desktop: 16),
          color: const Color(0xFF9A6B00),
        ),
        r.gapW(6),
        Expanded(
          child: Text(
            'Caregiver Instructions',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: r.sp(12.5, tablet: 13.5, desktop: 14),
              color: const Color(0xFF9A6B00),
            ),
          ),
        ),
        if (widget.collapsible)
          AnimatedRotation(
            turns: _open ? .5 : 0,
            duration: const Duration(milliseconds: 220),
            child: Icon(
              Icons.keyboard_arrow_down,
              size: r.icon(16),
              color: const Color(0xFF9A6B00),
            ),
          ),
      ],
    );

    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        r.gapH(8),
        for (final entry in groups.entries)
          Padding(
            padding: EdgeInsets.only(
              bottom: entry.key == groups.keys.last ? 0 : r.h(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  entry.key,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: r.sp(11),
                  ),
                ),
                for (final item in entry.value)
                  Padding(
                    padding: EdgeInsets.only(top: r.h(2)),
                    child: Text(
                      '•  $item',
                      style: TextStyle(
                        fontSize: r.sp(11),
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: r.allPadding(12, tablet: 13, desktop: 13),
      decoration: BoxDecoration(
        color: AppColors.warmYellow.withValues(alpha: .14),
        borderRadius: r.borderRadius(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          widget.collapsible
              ? InkWell(
                  onTap: () => setState(() => _open = !_open),
                  child: header,
                )
              : header,
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _open ? list : const SizedBox(width: double.infinity),
            ),
          ),
        ],
      ),
    );
  }
}
