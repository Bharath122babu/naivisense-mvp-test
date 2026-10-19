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
import 'home_plan_guidance_section.dart';
import 'home_plan_timeline_view.dart';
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
    final timeline = HomePlanTimelineView(r: r, plan: plan, taskLogs: taskLogs);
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
            HomePlanCollapsibleGuidance(r: r, plan: plan),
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
                    // `HomePlanCollapsibleGuidance` and never sets this.
                    HomePlanGuidanceBody(r: r, plan: plan, collapsible: true),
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


