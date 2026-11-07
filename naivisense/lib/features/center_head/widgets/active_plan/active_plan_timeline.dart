import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/repositories/home_plans_repository.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';
import '../empty_card.dart';
import '../loading_card.dart';
import '../plan_bullet_section.dart';
import '../section_header.dart';
import '../task_progress.dart';

import 'active_plan_task_card.dart';
import 'active_plan_guidelines.dart';

class HomePlanTimeline extends StatelessWidget {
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
    final header = PlanHeader(
      r: r,
      plan: plan,
      therapistName: therapistName,
      rollup: rollup,
    );
    final timeline = PlanTimeline(r: r, plan: plan, taskLogs: taskLogs);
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
            CollapsibleGuidance(r: r, plan: plan),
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
                    // `CollapsibleGuidance` and never sets this.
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
class PlanHeader extends StatelessWidget {
  final Responsive r;
  final HomePlanModel plan;
  final String therapistName;
  final PlanWeeklyRollup rollup;

  const PlanHeader({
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
              MetaRow(
                icon: Icons.date_range_outlined,
                text:
                    '${AppDateUtils.formatDate(plan.startDate)} – ${AppDateUtils.formatDate(plan.endDate)}',
                r: r,
              ),
              MetaRow(icon: Icons.person_outline, text: therapistName, r: r),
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

class MetaRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final Responsive r;

  const MetaRow({required this.icon, required this.text, required this.r});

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
class PlanTimeline extends StatelessWidget {
  final Responsive r;
  final HomePlanModel plan;
  final List<HomeTaskLogEntry> taskLogs;

  const PlanTimeline({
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

    final items = <TimelineRow>[];
    for (final group in groups) {
      for (final task in group.$2) {
        items.add(
          TimelineRow(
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
                      child: TaskCard(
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

class TimelineRow {
  final String? period;
  final HomePlanTask task;
  const TimelineRow({required this.period, required this.task});
}

/// One task — collapsed shows the streak strip + today status; expanded
/// reveals every field `HomePlanTask` carries. Same `AnimatedSize`
/// accordion mechanics as Care Team/Scheduled Sessions elsewhere on this
/// screen.
