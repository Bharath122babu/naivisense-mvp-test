import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/parent/widget/domain_score_row.dart';
import '../../../data/models/assessment.dart';
import '../../../data/models/child.dart';
import '../data/assessment_domains.dart';

/// Design Section 12c (mobile) / 12d (tablet/desktop). Rebuilt on the
/// shared `Responsive` utility (this screen previously had its own ad hoc
/// LayoutBuilder/MediaQuery scaling, the only file in the assessments
/// feature that did) and reuses `domain_score_row.dart`'s shared
/// primitives — `DomainScoreRow`, `StrengthsAndFocus`, `SinceLastAssessment`
/// — instead of duplicating equivalents, matching what the Parent-facing
/// assessment report already does with the same data.
///
/// 12d's third column ("Progress trends", 4 sparkline charts) is replaced
/// with the "Since last assessment" comparison panel: the Assessment
/// document holds at most 3 snapshots ever (initial/previous/latest), so
/// there's never enough real history for a meaningful multi-point trend
/// line — but a genuine previous-vs-latest comparison IS real, already
///-fetched data, so that fills the same visual slot instead.
///
/// Developmental Quotient is deliberately not shown as its own figure:
/// the backend currently sets it identically equal to `overall_score_pct`
/// (no independent formula), so displaying it next to "Overall score"
/// would just repeat the same number under a second label.
class AssessmentResultScreen extends StatelessWidget {
  final AssessmentModel assessment;
  final ChildModel child;

  const AssessmentResultScreen({
    super.key,
    required this.assessment,
    required this.child,
  });

  Color get _riskColor => riskColor(assessment.displayRiskLevel);
  String get _riskLabel => riskLabel(assessment.displayRiskLevel);

  String get _riskMessage => switch (assessment.displayRiskLevel) {
    'green' =>
      'The child is performing well overall. Continue current therapy plan.',
    'red' =>
      'Multiple areas need immediate attention. Intensive therapy recommended.',
    _ => 'Some areas need focused intervention. Review therapy goals.',
  };

  IconData get _riskIcon => switch (assessment.displayRiskLevel) {
    'green' => Icons.check_circle_outline,
    'red' => Icons.error_outline,
    _ => Icons.warning_amber_outlined,
  };

  String _typeLabel(String t) => switch (t) {
    'initial' => 'Initial Baseline Assessment',
    'monthly' => 'Monthly Reassessment',
    'quarterly' => 'Quarterly Review',
    _ => t,
  };

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final scores = assessment.displayDomainScores.toKeyedMap();
    final previousScores = assessment.previous?.domainScores.toKeyedMap();
    final domainEntries = scores.entries.toList();

    final hasComparison = assessment.hasLatest && assessment.hasPrevious;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          '${child.name} — Assessment Report',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: r.sp(16, tablet: 17, desktop: 18),
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: AppColors.surface,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
        actions: [
          TextButton.icon(
            onPressed: () =>
                Navigator.popUntil(context, (route) => route.isFirst),
            icon: Icon(
              Icons.home_outlined,
              size: r.icon(18, tablet: 19, desktop: 20),
            ),
            label: const Text('Home'),
          ),
        ],
      ),
      body: SafeArea(
        child: r.isMobile
            ? _mobileLayout(
                context,
                r,
                scores,
                previousScores,
                domainEntries,
                hasComparison,
              )
            : Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: r.isTablet ? 760 : 1160,
                  ),
                  child: r.isTablet
                      ? _tabletLayout(
                          context,
                          r,
                          scores,
                          previousScores,
                          domainEntries,
                          hasComparison,
                        )
                      : _desktopLayout(
                          context,
                          r,
                          scores,
                          previousScores,
                          domainEntries,
                          hasComparison,
                        ),
                ),
              ),
      ),
    );
  }

  // ── Mobile: single column, matches 12c ──────────────────────────────

  Widget _mobileLayout(
    BuildContext context,
    Responsive r,
    Map<String, double> scores,
    Map<String, double>? previousScores,
    List<MapEntry<String, double>> domainEntries,
    bool hasComparison,
  ) {
    return ListView(
      padding: r.allPadding(16),
      children: [
        _overallCard(r),
        r.gapH(16),
        _riskBanner(r),
        r.gapH(20),
        _domainBreakdown(context, r, scores, previousScores),
        r.gapH(20),
        StrengthsAndFocus(domainEntries: domainEntries),
        if (hasComparison) ...[
          r.gapH(24),
          _comparisonHeading(context, r),
          r.gapH(12),
          SinceLastAssessment(
            latest: assessment.latest!,
            previous: assessment.previous!,
          ),
        ],
        r.gapH(24),
      ],
    );
  }

  // ── Tablet: summary+breakdown on top, comparison below (12d's own note) ──

  Widget _tabletLayout(
    BuildContext context,
    Responsive r,
    Map<String, double> scores,
    Map<String, double>? previousScores,
    List<MapEntry<String, double>> domainEntries,
    bool hasComparison,
  ) {
    return ListView(
      padding: r.allPadding(20, tablet: 24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _overallCard(r)),
            r.gapW(16),
            Expanded(child: _riskBanner(r)),
          ],
        ),
        r.gapH(20),
        StrengthsAndFocus(domainEntries: domainEntries),
        r.gapH(24),
        _domainBreakdown(context, r, scores, previousScores),
        if (hasComparison) ...[
          r.gapH(24),
          _comparisonHeading(context, r),
          r.gapH(12),
          SinceLastAssessment(
            latest: assessment.latest!,
            previous: assessment.previous!,
          ),
        ],
        r.gapH(24),
      ],
    );
  }

  // ── Desktop: 3 columns — summary | breakdown | comparison (12d) ──────

  Widget _desktopLayout(
    BuildContext context,
    Responsive r,
    Map<String, double> scores,
    Map<String, double>? previousScores,
    List<MapEntry<String, double>> domainEntries,
    bool hasComparison,
  ) {
    return SingleChildScrollView(
      padding: r.allPadding(28),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _overallCard(r),
                r.gapH(14),
                _riskBanner(r),
                r.gapH(20),
                StrengthsAndFocus(domainEntries: domainEntries),
              ],
            ),
          ),
          r.gapW(20),
          Expanded(
            flex: 4,
            child: _domainBreakdown(context, r, scores, previousScores),
          ),
          r.gapW(20),
          Expanded(
            flex: 3,
            child: hasComparison
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _comparisonHeading(context, r),
                      r.gapH(12),
                      SinceLastAssessment(
                        latest: assessment.latest!,
                        previous: assessment.previous!,
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  // ── Shared pieces ─────────────────────────────────────────────────────

  Widget _overallCard(Responsive r) {
    return Container(
      width: double.infinity,
      padding: r.allPadding(20, tablet: 22, desktop: 24),
      decoration: BoxDecoration(
        gradient: AppColors.therapistGradient,
        borderRadius: r.borderRadius(16, tablet: 18, desktop: 20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Overall score',
            style: TextStyle(
              color: Colors.white.withValues(alpha: .85),
              fontSize: r.sp(12.5),
            ),
          ),
          r.gapH(4),
          Text(
            '${assessment.displayOverallScore.toStringAsFixed(0)}%',
            style: TextStyle(
              color: Colors.white,
              fontSize: r.sp(40, tablet: 36, desktop: 34),
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
          r.gapH(10),
          Text(
            _typeLabel(assessment.displayType),
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w500,
              fontSize: r.sp(13),
            ),
          ),
          r.gapH(3),
          Text(
            '${_formatDate(assessment.displayDate)} · ${child.name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .85),
              fontSize: r.sp(12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _riskBanner(Responsive r) {
    return Container(
      width: double.infinity,
      padding: r.allPadding(14),
      decoration: BoxDecoration(
        color: _riskColor.withValues(alpha: 0.10),
        borderRadius: r.borderRadius(14),
        border: Border.all(color: _riskColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_riskIcon, color: _riskColor, size: r.icon(22)),
          r.gapW(10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _riskLabel,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: r.sp(13.5),
                    color: _riskColor,
                  ),
                ),
                r.gapH(3),
                Text(
                  _riskMessage,
                  style: TextStyle(
                    fontSize: r.sp(12),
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

  Widget _domainBreakdown(
    BuildContext context,
    Responsive r,
    Map<String, double> scores,
    Map<String, double>? previousScores,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: 'Domain Breakdown',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: r.sp(15),
              color: AppColors.textPrimary,
            ),
            children: [
              TextSpan(
                text: ' · ${kAssessmentDomains.length} domains',
                style: TextStyle(
                  fontWeight: FontWeight.normal,
                  color: AppColors.textSecondary,
                  fontSize: r.sp(12),
                ),
              ),
            ],
          ),
        ),
        r.gapH(10),
        for (final domain in kAssessmentDomains)
          Padding(
            padding: EdgeInsets.only(bottom: r.h(9)),
            child: DomainScoreRow(
              domainKey: domain.key,
              score: scores[domain.key],
              previousScore: previousScores?[domain.key],
            ),
          ),
      ],
    );
  }

  Widget _comparisonHeading(BuildContext context, Responsive r) {
    return Text(
      'Since Last Assessment',
      style: TextStyle(fontWeight: FontWeight.w700, fontSize: r.sp(15)),
    );
  }

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
}
