import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/assessments/data/assessment_domains.dart';
import 'package:naivisense/features/assessments/widget/score.dart';

/// Non-scrolling step header shown above the assessment `PageView` —
/// replaces the old plain `AppBar` progress bar plus each `DomainPage`'s
/// own duplicated colored header card + `ScoreLegend`. Consolidates
/// "Assessment / domain name / Step X of N / progress / legend" into one
/// compact block, matching the requested layout, and recovers real
/// vertical space from every page's scrollable content. `domain` is null
/// only on the final Review page.
class AssessmentStepHeader extends StatelessWidget {
  final AssessmentDomain? domain;
  final int currentPage;
  final int totalDomainPages;

  const AssessmentStepHeader({
    super.key,
    required this.domain,
    required this.currentPage,
    required this.totalDomainPages,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final isReview = domain == null;
    final accent = domain?.color ?? AppColors.mintGreen;

    return Container(
      width: double.infinity,
      color: AppColors.surface,
      padding: EdgeInsets.fromLTRB(
        r.horizontalPadding,
        r.h(10, tablet: 12, desktop: 14),
        r.horizontalPadding,
        r.h(12, tablet: 14, desktop: 16),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: r.assessmentContentMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Assessment',
                style: TextStyle(
                  fontSize: r.sp(11, tablet: 12, desktop: 13),
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                  letterSpacing: .4,
                ),
              ),

              r.gapH(4),

              LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 420;
                  final titleBlock = Expanded(
                    child: Row(
                      children: [
                        Icon(
                          isReview ? Icons.fact_check_outlined : domain!.icon,
                          color: accent,
                          size: r.icon(20, tablet: 22, desktop: 24),
                        ),
                        r.gapW(8),
                        Flexible(
                          child: Text(
                            isReview ? 'Review & Submit' : domain!.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: r.sp(16, tablet: 18, desktop: 20),
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );

                  final stepLabel = Text(
                    isReview
                        ? 'Final step'
                        : 'Step ${currentPage + 1} of $totalDomainPages',
                    style: TextStyle(
                      fontSize: r.sp(12, tablet: 13, desktop: 14),
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  );

                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [titleBlock]),
                        r.gapH(4),
                        stepLabel,
                      ],
                    );
                  }
                  return Row(children: [titleBlock, r.gapW(12), stepLabel]);
                },
              ),

              r.gapH(8),

              ClipRRect(
                borderRadius: BorderRadius.circular(r.radius(4)),
                child: LinearProgressIndicator(
                  value: (currentPage + 1) / (totalDomainPages + 1),
                  backgroundColor: AppColors.divider,
                  color: accent,
                  minHeight: r.h(5, tablet: 6, desktop: 6),
                ),
              ),

              if (!isReview && domain!.type == DomainType.standard) ...[
                r.gapH(10),
                ScoreLegend(color: accent),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
