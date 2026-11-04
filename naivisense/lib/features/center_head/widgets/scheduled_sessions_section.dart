import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/child.dart';

/// Overview tab, right after Care Team — approved direction "A: Merged
/// List". Originally this reused Parent's own `ScheduledSessions` widget
/// (icon chips, an elevated shadow card, a colored accent bar), but that
/// visual language didn't match the rest of this screen (Quick Stats and
/// Care Team are both flat, icon-free, bordered boxes) — see the
/// "Scheduled Sessions Redesign" mockup. This is a plain extension of
/// Care Team's own list shape instead: same bordered box, same row
/// padding, a colored dot instead of an avatar, one dot-separated meta
/// line (days · time · mode) instead of icon chips.
///
/// Still no new backend call: each therapist's recurring schedule is
/// already embedded in `child.therapists[].schedule` (`SessionSchedule`,
/// the same data Care Team reads), and `SessionSchedule.daysLabel`/
/// `.timeLabel` already exist for exactly this — no new model needed
/// either.
class ScheduledSessionsSection extends StatelessWidget {
  final ChildModel child;

  const ScheduledSessionsSection({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final scheduled = child.therapists
        .where((t) => t.schedule != null)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'SCHEDULED SESSIONS',
          style: TextStyle(
            fontSize: r.sp(10.5),
            fontWeight: FontWeight.w700,
            letterSpacing: .4,
            color: AppColors.textSecondary,
          ),
        ),
        r.gapH(8, tablet: 9, desktop: 9),
        if (scheduled.isEmpty)
          Text(
            'No recurring schedule set',
            style: TextStyle(
              fontSize: r.sp(12.5),
              color: AppColors.textSecondary,
              fontStyle: FontStyle.italic,
            ),
          )
        else
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.divider),
              borderRadius: r.borderRadius(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < scheduled.length; i++)
                  _ScheduleRow(
                    r: r,
                    therapist: scheduled[i],
                    isLast: i == scheduled.length - 1,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// One therapist's recurring schedule — same row shape as Care Team's own
/// `_TeamRow` (padding, divider-between-rows), a small colored dot in
/// place of an avatar, and a single dot-separated meta line instead of
/// icon chips.
class _ScheduleRow extends StatelessWidget {
  final Responsive r;
  final TherapistAssignmentModel therapist;
  final bool isLast;

  const _ScheduleRow({
    required this.r,
    required this.therapist,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final schedule = therapist.schedule!;
    final modeLabel = schedule.enrollmentMode == 'online'
        ? 'Online'
        : 'Offline';
    final meta = '${schedule.daysLabel} · ${schedule.timeLabel} · $modeLabel';

    return Container(
      padding: r.symmetricPadding(
        horizontal: 11,
        vertical: 9,
        horizontalTablet: 12,
        verticalTablet: 10,
        horizontalDesktop: 12,
        verticalDesktop: 10,
      ),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: r.h(5)),
            child: Container(
              width: r.w(8),
              height: r.w(8),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.mintGreen,
              ),
            ),
          ),
          r.gapW(9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  therapist.therapyLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: r.sp(12.5),
                  ),
                ),
                r.gapH(2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: r.sp(10.5, tablet: 11, desktop: 11),
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
