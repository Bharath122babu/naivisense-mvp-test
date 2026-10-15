import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/assessment.dart';
import '../../parent/widget/domain_score_row.dart';

/// Icon-free change indicator (per an explicit "no icons" request for
/// this screen) — a plain colored, signed number instead of
/// `domain_score_row.dart`'s own `DeltaBadge` (which renders an
/// up/down/neutral `Icon`). Kept local rather than adding an
/// icon-toggle to that shared widget too, so `DeltaBadge` itself (and
/// every existing caller of it) stays completely untouched.
Widget _deltaText(double delta, Responsive r) {
  final rounded = delta.round();
  if (rounded == 0) {
    return Text(
      'No change',
      style: TextStyle(
        color: AppColors.textSecondary,
        fontWeight: FontWeight.w700,
        fontSize: r.sp(11.5),
      ),
    );
  }
  final improved = rounded > 0;
  final color = improved ? AppColors.mintGreen : AppColors.softCoral;
  return Text(
    '${improved ? '+' : ''}$rounded%',
    style: TextStyle(
      color: color,
      fontWeight: FontWeight.w700,
      fontSize: r.sp(11.5),
    ),
  );
}

/// Restyled to match the Parent app's own Progress-tab "Development
/// domains" card pattern (Claude Design reference `NaiviSense B2
/// Parent.dc.html`, screen 3c): a header row (type + severity badge)
/// over a labelled progress-bar track for the overall score, plus a
/// compact secondary-stats row. Every field here was already on
/// `AssessmentModel` before this change (`displayDevelopmentalQuotient`
/// and the assessed-by name are newly *surfaced*, not newly fetched) —
/// same `onTap`/navigation, same loading/error/empty handling in
/// `AssessmentSection`, no data-flow change.
///
/// The representative domain stat reuses the shared `domainMeta`/
/// `pctSeverityColor` lookups (same ones `DomainScoreRow` itself uses)
/// instead of the previous `ScoreBar` + ad hoc snake_case title-casing —
/// `ScoreBar` assumes a 0–10 scale, but domain scores are 0–100, so a
/// real score like 38 was rendering as an almost-full bar. The full
/// `DomainScoreRow` widget itself isn't used *here* (it's its own
/// bordered card, meant to stand alone in a list — inside this row's
/// own card it would read as a card nested inside a card); it *is* used
/// as-is for the Domain Breakdown list in `AssessmentSection`'s new
/// summary header, where a list of standalone rows is exactly right.
class AdminAssessmentRow extends StatelessWidget {
  final AssessmentModel assessment;
  final VoidCallback onTap;

  const AdminAssessmentRow({
    super.key,
    required this.assessment,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final score = assessment.displayOverallScore;
    final risk = assessment.displayRiskLevel;
    final type = assessment.displayType;
    final date = assessment.displayDate;
    final dq = assessment.displayDevelopmentalQuotient;
    final assessedBy = assessment.display.assessedBy;

    final riskColor = switch (risk) {
      'green' => AppColors.mintGreen,
      'red' => AppColors.softCoral,
      _ => AppColors.warmYellow,
    };

    final typeLabel = switch (type) {
      'initial' => 'Initial Assessment',
      'monthly' => 'Monthly Reassessment',
      'quarterly' => 'Quarterly Review',
      _ => type,
    };

    final riskLabel = switch (risk) {
      'green' => 'Low Risk',
      'red' => 'High Risk',
      _ => 'Moderate',
    };

    // One representative domain — the lowest-scoring, since that's the
    // most clinically relevant single thing to surface on a compact
    // card (a domain's own severity band is independent of the overall
    // risk color: a strong domain should still read green even inside
    // an otherwise "High Risk" assessment — `DomainScoreRow` already
    // handles this via `pctSeverityColor`).
    final domainMap = assessment.displayDomainScores.toKeyedMap();
    final lowestDomain = domainMap.entries.reduce(
      (a, b) => a.value <= b.value ? a : b,
    );

    // This record's own previous save, if it has one — a genuine,
    // already-loaded comparison (not fabricated), same semantics
    // `DeltaBadge`/`SinceLastAssessment` already use elsewhere.
    final overallDelta = assessment.hasPrevious
        ? score - assessment.previous!.overallScorePct
        : null;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(bottom: r.h(10, tablet: 12, desktop: 12)),
        padding: r.allPadding(14, tablet: 15, desktop: 16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: r.borderRadius(14, tablet: 14, desktop: 14),
          border: Border.all(color: AppColors.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        typeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: r.sp(14, tablet: 14.5, desktop: 15),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      r.gapH(3, tablet: 4, desktop: 4),
                      Text(
                        assessedBy.isEmpty
                            ? AppDateUtils.formatDate(date)
                            : '${AppDateUtils.formatDate(date)} · $assessedBy',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: r.sp(11, tablet: 12, desktop: 12.5),
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                r.gapW(8),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: r.w(9, tablet: 9, desktop: 9),
                    vertical: r.h(4, tablet: 4, desktop: 4),
                  ),
                  decoration: BoxDecoration(
                    color: riskColor.withValues(alpha: .14),
                    borderRadius: r.borderRadius(8),
                  ),
                  child: Text(
                    riskLabel,
                    style: TextStyle(
                      color: riskColor,
                      fontWeight: FontWeight.w700,
                      fontSize: r.sp(10),
                    ),
                  ),
                ),
              ],
            ),

            r.gapH(12, tablet: 13, desktop: 14),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'OVERALL SCORE',
                  style: TextStyle(
                    fontSize: r.sp(10, tablet: 10.5, desktop: 10.5),
                    fontWeight: FontWeight.w700,
                    letterSpacing: .3,
                    color: AppColors.textSecondary,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (overallDelta != null) ...[
                      _deltaText(overallDelta, r),
                      r.gapW(8),
                    ],
                    Text(
                      '${score.toStringAsFixed(0)}%',
                      style: TextStyle(
                        fontSize: r.sp(14, tablet: 15, desktop: 15),
                        fontWeight: FontWeight.w800,
                        color: riskColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),

            r.gapH(5, tablet: 6, desktop: 6),

            ClipRRect(
              borderRadius: r.borderRadius(4),
              child: LinearProgressIndicator(
                value: (score / 100).clamp(0.0, 1.0),
                backgroundColor: AppColors.card,
                valueColor: AlwaysStoppedAnimation(riskColor),
                minHeight: r.h(7, tablet: 8, desktop: 8),
              ),
            ),

            r.gapH(11, tablet: 12, desktop: 12),
            Container(height: 1, color: AppColors.divider),
            r.gapH(11, tablet: 12, desktop: 12),

            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      dq.toStringAsFixed(0),
                      style: TextStyle(
                        fontSize: r.sp(13, tablet: 14, desktop: 14),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Overall score',
                      style: TextStyle(
                        fontSize: r.sp(8.5, tablet: 9, desktop: 9),
                        color: AppColors.textSecondary,
                        letterSpacing: .3,
                      ),
                    ),
                  ],
                ),

                r.gapW(14, tablet: 16, desktop: 16),

                Expanded(
                  child: _CompactDomainStat(
                    domainKey: lowestDomain.key,
                    score: lowestDomain.value,
                    r: r,
                  ),
                ),

                r.gapW(4),

                Icon(
                  Icons.chevron_right,
                  size: r.icon(18, tablet: 20, desktop: 20),
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Icon-free, borderless "label + thin bar + score" row for one domain —
/// reuses `domainMeta`/`pctSeverityColor` (the same lookups
/// `DomainScoreRow` itself uses, so the title and severity color always
/// match), just without that widget's own card shell, which would nest
/// awkwardly inside this row's already-bordered card.
class _CompactDomainStat extends StatelessWidget {
  final String domainKey;
  final double score;
  final Responsive r;

  const _CompactDomainStat({
    required this.domainKey,
    required this.score,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    final meta = domainMeta(domainKey);
    final color = pctSeverityColor(score);
    final progress = (score / 100).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          meta?.title ?? domainKey,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: r.sp(10.5, tablet: 11, desktop: 11),
            color: AppColors.textSecondary,
          ),
        ),
        r.gapH(4),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: r.borderRadius(3),
                child: LinearProgressIndicator(
                  value: progress,
                  backgroundColor: AppColors.card,
                  valueColor: AlwaysStoppedAnimation(color),
                  minHeight: r.h(5, tablet: 5.5, desktop: 6),
                ),
              ),
            ),
            r.gapW(6),
            Text(
              '${score.round()}%',
              style: TextStyle(
                fontSize: r.sp(11),
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
