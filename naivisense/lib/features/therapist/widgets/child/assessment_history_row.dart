import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/assessment.dart';

/// One real assessment snapshot (`initial`/`previous`/`latest` — whichever
/// exist on the child's one Assessment document). Takes the snapshot
/// directly rather than a whole `AssessmentModel`: the caller decides
/// which of the up to 3 real snapshots this row represents, so this
/// widget doesn't need to guess or hard-code a slot.
class AssessmentHistoryRow extends StatelessWidget {
  final AssessmentSnapshot snapshot;
  final VoidCallback onTap;

  const AssessmentHistoryRow({
    super.key,
    required this.snapshot,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final responsive = Responsive(context);

    final score = snapshot.overallScorePct;
    final risk = snapshot.riskLevel;
    final date = snapshot.date;

    final riskColor = switch (risk) {
      'green' => AppColors.mintGreen,
      'red' => AppColors.softCoral,
      _ => AppColors.warmYellow,
    };

    final typeLabel = switch (snapshot.type) {
      'initial' => 'Initial',
      'monthly' => 'Monthly',
      'quarterly' => 'Quarterly',
      _ => snapshot.type,
    };

    return InkWell(
      borderRadius: responsive.borderRadius(12),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: responsive.h(8)),
        child: Row(
          children: [
            Container(
              width: responsive.w(10),
              height: responsive.w(10),
              decoration: BoxDecoration(
                color: riskColor,
                shape: BoxShape.circle,
              ),
            ),

            responsive.gapW(12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    typeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: responsive.sp(14, tablet: 15, desktop: 16),
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  responsive.gapH(2, tablet: 4, desktop: 6),

                  Text(
                    '${date.day}/${date.month}/${date.year}',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: responsive.sp(12, tablet: 13, desktop: 14),
                    ),
                  ),
                ],
              ),
            ),

            Container(
              padding: EdgeInsets.symmetric(
                horizontal: responsive.w(12),
                vertical: responsive.h(6),
              ),
              decoration: BoxDecoration(
                color: riskColor.withValues(alpha: 0.12),
                borderRadius: responsive.borderRadius(20),
              ),
              child: Text(
                '${score.toStringAsFixed(0)}%',
                style: TextStyle(
                  color: riskColor,
                  fontWeight: FontWeight.bold,
                  fontSize: responsive.sp(13, tablet: 14, desktop: 15),
                ),
              ),
            ),

            responsive.gapW(8),

            Icon(
              Icons.chevron_right,
              color: AppColors.textSecondary,
              size: responsive.icon(20, tablet: 22, desktop: 24),
            ),
          ],
        ),
      ),
    );
  }
}
