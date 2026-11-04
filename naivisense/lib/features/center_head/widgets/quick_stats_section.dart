import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/models/alert.dart';
import 'package:naivisense/data/models/session.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

/// Session Snapshot redesign: 3 numbers (Total Sessions, Completed, Open
/// Alerts — no new data, same `sessions`/`alerts` this widget already
/// read) in a single compact divided row instead of a 2x2/4-across tile
/// grid. The 4th number this used to show (Assigned Therapists) is gone —
/// it was just `child.therapists.length`, the same count the Care Team
/// list below already shows one row per person, so it was answering a
/// question already answered a few inches down.
class QuickStatsSection extends StatelessWidget {
  final AsyncValue<List<SessionModel>> sessions;
  final AsyncValue<List<AlertModel>> alerts;

  const QuickStatsSection({
    super.key,
    required this.sessions,
    required this.alerts,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final total = sessions.valueOrNull?.length ?? 0;

    final completed =
        sessions.valueOrNull?.where((s) => s.status == 'completed').length ?? 0;

    final openAlerts =
        alerts.valueOrNull?.where((a) => a.status == 'open').length ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'OVERVIEW',
          style: TextStyle(
            fontSize: r.sp(10.5),
            fontWeight: FontWeight.w700,
            letterSpacing: .4,
            color: AppColors.textSecondary,
          ),
        ),
        r.gapH(8, tablet: 9, desktop: 9),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border.all(color: AppColors.divider),
            borderRadius: r.borderRadius(10),
          ),
          padding: EdgeInsets.symmetric(
            vertical: r.h(10, tablet: 12, desktop: 12),
          ),
          child: Row(
            children: [
              Expanded(
                child: _Stat(
                  value: sessions.valueOrNull == null
                      ? (sessions.isLoading ? '…' : 'Unavailable')
                      : '$total',
                  label: 'Sessions',
                  color: AppColors.textPrimary,
                  r: r,
                ),
              ),
              _divider(r),
              Expanded(
                child: _Stat(
                  value: sessions.valueOrNull == null
                      ? (sessions.isLoading ? '…' : 'Unavailable')
                      : '$completed',
                  label: 'Completed',
                  color: AppColors.mintGreen,
                  r: r,
                ),
              ),
              _divider(r),
              Expanded(
                child: _Stat(
                  value: alerts.valueOrNull == null
                      ? (alerts.isLoading ? '…' : 'Unavailable')
                      : '$openAlerts',
                  label: 'Alerts',
                  color: openAlerts > 0
                      ? AppColors.softCoral
                      : AppColors.textSecondary,
                  r: r,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _divider(Responsive r) => Container(
    width: 1,
    height: r.h(28, tablet: 30, desktop: 30),
    color: AppColors.divider,
  );
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  final Color color;
  final Responsive r;

  const _Stat({
    required this.value,
    required this.label,
    required this.color,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: r.sp(15, tablet: 16, desktop: 16),
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          label.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: r.sp(8, tablet: 8.5, desktop: 8.5),
            color: AppColors.textSecondary,
            letterSpacing: .2,
          ),
        ),
      ],
    );
  }
}
