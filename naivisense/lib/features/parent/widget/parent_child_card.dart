import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:naivisense/features/parent/providers/parent_provider.dart';
import 'package:naivisense/features/parent/providers/task_log_session_provider.dart';
import 'package:naivisense/features/parent/widget/info_tile.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/child.dart';
import '../../../shared/widgets/app_card.dart';

class ParentChildCard extends ConsumerWidget {
  final ChildModel child;

  const ParentChildCard({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    final sessions = ref.watch(parentSessionsProvider(child.id));
    final plan = ref.watch(parentActivePlanProvider(child.id));
    final alerts = ref.watch(parentAlertsProvider(child.id));

    final upcoming =
        sessions.valueOrNull
            ?.where(
              (s) =>
                  s.status == 'scheduled' &&
                  s.scheduledAt.isAfter(DateTime.now()),
            )
            .toList()
          ?..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

    final openAlertCount =
        alerts.valueOrNull?.where((a) => a.status == 'open').length ?? 0;

    final planTasks = plan.valueOrNull?.tasks ?? const [];
    final loggedForPlan = plan.valueOrNull == null
        ? const <String>{}
        : ref.watch(
            taskLogSessionProvider.select(
              (m) => m[plan.valueOrNull!.id] ?? const <String>{},
            ),
          );
    final doneCount = planTasks
        .where((t) => loggedForPlan.contains(t.taskId))
        .length;

    return AppCard(
      onTap: () => context.push('/parent/child/${child.id}', extra: child),

      // Explicit, breakpoint-aware padding (was AppCard's own
      // width-fraction default, which never reached past ~16px — too
      // tight for desktop and not the mobile/tablet/desktop split asked
      // for here).
      padding: r.allPadding(12, tablet: 16, desktop: 20),

      // The card was sized to the desktop content's natural height, then
      // forced into a fixed-aspect-ratio grid cell on mobile/tablet
      // (narrower columns, taller relative content — long names wrapping,
      // 2-3 diagnosis chips, an active plan *and* an open alert at once).
      // No fixed height is added here — SingleChildScrollView instead
      // removes the hard height ceiling so the Column can size to
      // whatever its content actually needs on a given device, while
      // still guaranteeing zero RenderFlex overflow if a particular
      // child's data (many diagnoses, long name, active alert) ever needs
      // more room than a given grid cell has. In the common case there's
      // nothing to scroll — the compacted sizes below already fit.
      child: SingleChildScrollView(
        // Deliberately scrollable (not disabled): in the common case,
        // after the compacting below, there's nothing to scroll — this
        // behaves exactly like a plain Column. It only activates for a
        // card whose content still exceeds the grid cell's height (e.g.
        // several diagnoses + a long name + an active alert at once), so
        // that content stays reachable instead of silently clipped.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: r.avatar(20, tablet: 30, desktop: 34),
                  backgroundColor: AppColors.mintGreen.withValues(alpha: .15),
                  child: Text(
                    child.name[0].toUpperCase(),
                    style: TextStyle(
                      color: AppColors.mintGreen,
                      fontWeight: FontWeight.bold,
                      fontSize: r.sp(15, tablet: 20, desktop: 22),
                    ),
                  ),
                ),

                r.gapW(12, tablet: 14, desktop: 14),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        child.name,
                        maxLines: r.isMobile ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: r.sp(15, tablet: 18, desktop: 19),
                          fontWeight: FontWeight.w700,
                        ),
                      ),

                      r.gapH(4),

                      Text(
                        "${child.ageYears} yrs",
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: r.sp(12.5, tablet: 13, desktop: 13),
                        ),
                      ),
                    ],
                  ),
                ),

                // Flexible: on a narrow mobile card, the avatar + this
                // badge (both fixed-size) could together be wider than the
                // whole row even with the name/age Expanded shrunk to
                // nothing — this is the other real overflow source.
                Flexible(child: _SeverityBadge(severity: child.severity)),
              ],
            ),

            r.gapH(12, tablet: 16, desktop: 18),

            // Condition badges wrap (not a Row) so they can never overflow
            // horizontally regardless of how many diagnoses a child has —
            // already the case here, unchanged.
            Wrap(
              spacing: r.w(8),
              runSpacing: r.h(6, tablet: 8, desktop: 8),
              children: child.diagnosis.map((diagnosis) {
                return Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: r.w(12),
                    vertical: r.h(6),
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    diagnosis,
                    style: TextStyle(
                      color: AppColors.primaryBlue,
                      fontWeight: FontWeight.w600,
                      fontSize: r.sp(12),
                    ),
                  ),
                );
              }).toList(),
            ),

            r.gapH(12, tablet: 16, desktop: 18),

            if (planTasks.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Flexible + ellipsis: this Row has no flex on either
                  // side, so a narrow mobile/tablet card (or a longer
                  // "X of Y done" count) could overflow instead of
                  // eliding — the actual overflow this task started from.
                  Flexible(
                    child: Text(
                      "This week's plan",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: r.sp(13),
                      ),
                    ),
                  ),
                  r.gapW(8),
                  // Flexible: was a plain fixed-size Text — the label
                  // above being Flexible alone couldn't stop this side
                  // from overflowing on its own if it's ever wider than
                  // the space left (long task counts, tight card).
                  Flexible(
                    child: Text(
                      '$doneCount of ${planTasks.length} done',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.mintGreen,
                        fontWeight: FontWeight.w600,
                        fontSize: r.sp(12.5),
                      ),
                    ),
                  ),
                ],
              ),

              r.gapH(7),

              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: doneCount / planTasks.length,
                  minHeight: r.h(6),
                  backgroundColor: AppColors.card,
                  valueColor: const AlwaysStoppedAnimation(
                    AppColors.mintGreen,
                  ),
                ),
              ),

              r.gapH(10, tablet: 12, desktop: 14),
            ] else ...[
              InfoTile(
                icon: Icons.assignment_outlined,
                color: AppColors.primaryBlue,
                label: "No active plan",
              ),

              r.gapH(10),
            ],

            InfoTile(
              icon: Icons.event_outlined,
              color: AppColors.mintGreen,
              label: (upcoming?.isNotEmpty ?? false)
                  ? AppDateUtils.formatDate(upcoming!.first.scheduledAt)
                  : "No upcoming session",
            ),

            if (openAlertCount > 0) ...[
              r.gapH(10),

              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(11),
                  vertical: r.h(9),
                ),
                decoration: BoxDecoration(
                  color: AppColors.softCoral.withValues(alpha: .08),
                  borderRadius: r.borderRadius(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: r.w(18),
                      height: r.w(18),
                      decoration: const BoxDecoration(
                        color: AppColors.softCoral,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '!',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: r.sp(11),
                          height: 1,
                        ),
                      ),
                    ),
                    r.gapW(9),
                    Expanded(
                      child: Text(
                        openAlertCount == 1
                            ? '1 open alert — awaiting reply'
                            : '$openAlertCount open alerts — awaiting reply',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.softCoral,
                          fontSize: r.sp(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            r.gapH(12, tablet: 14, desktop: 14),

            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () {
                  context.push('/parent/child/${child.id}', extra: child);
                },
                child: Text(
                  "Open ${child.name.split(' ').first}'s plan",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeverityBadge extends StatelessWidget {
  final String severity;

  const _SeverityBadge({required this.severity});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final (label, color) = switch (severity) {
      'mild' => ('Mild', AppColors.warmYellow),
      'moderate' => ('Moderate', AppColors.warmYellow),
      'severe' => ('Severe', AppColors.softCoral),
      _ => ('Typical', AppColors.mintGreen),
    };

    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.w(10), vertical: r.h(5)),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color == AppColors.warmYellow
              ? const Color(0xFF8A6414)
              : (color == AppColors.softCoral
                    ? const Color(0xFF8C2626)
                    : const Color(0xFF14664A)),
          fontWeight: FontWeight.w600,
          fontSize: r.sp(11),
        ),
      ),
    );
  }
}
