import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/features/assessments/screens/assessment_result_screen.dart';
import 'package:naivisense/features/parent/widget/domain_score_row.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/responsive.dart';
import 'admin_assessment_row.dart';
import 'empty_card.dart';
import 'loading_card.dart';
import 'section_header.dart';

/// "Assessment Report" — the Assessments list plus a new summary header,
/// styled after the Parent app's own already-shipped Progress-tab/
/// Assessment Report widgets (`features/parent/widget/domain_score_row.dart`
/// — `DomainScoreRow`, `StrengthsAndFocus`, `riskColor`/`riskLabel`/
/// `assessmentTypeLabel` — imported as-is, not re-implemented, so this
/// genuinely shares the same visual language rather than a lookalike).
/// No icons anywhere in this section (an explicit request) —
/// `DomainScoreRow`/`StrengthsAndFocus` are passed `showIcon(s): false`
/// (an additive, backward-compatible param on those shared widgets;
/// Parent's own screens don't pass it, so they render exactly as before).
///
/// Fetch/loading/empty/error handling and the 6-item cap are unchanged
/// (see the older note below about the removed wizard-launch buttons,
/// still accurate). Tablet/desktop lay the (still content-sized, not
/// `GridView`-aspect-ratio-forced) cards out two per row once this
/// section's own *local* width allows it — see `AdminAssessmentRow` for
/// the card itself and the same reasoning `QuickStatsSection` already
/// uses elsewhere on this screen.
///
/// Older note, still accurate: previously rendered "Start Initial
/// Assessment"/"New Monthly Assessment"/"Quarterly Review" buttons that
/// opened `AssessmentWizardScreen` — confirmed against
/// `backend/src/modules/assessments/assessments.service.ts` that both
/// `createAssessment` and `updateLatestAssessment` throw `FORBIDDEN`
/// unless `user.role === 'therapist'`, so every tap of those buttons by
/// a Centre Head user would 403. The buttons (and the now-unused
/// `openWizard` callback/`AdminAssessmentButton` import) stay removed.
class AssessmentSection extends StatelessWidget {
  final ChildModel child;
  final AsyncValue<List<AssessmentModel>> assessments;

  const AssessmentSection({
    super.key,
    required this.child,
    required this.assessments,
  });

  void _openResult(BuildContext context, AssessmentModel assessment) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AssessmentResultScreen(assessment: assessment, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final list = assessments.valueOrNull ?? const <AssessmentModel>[];
    final isLoading = assessments.isLoading;
    final hasError = assessments.hasError;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Assessment Report',
          icon: Icons.assignment_outlined,
        ),

        r.gapH(12, tablet: 14, desktop: 16),

        if (isLoading)
          const LoadingCard()
        else if (hasError)
          const EmptyCard(message: 'Could not load assessments')
        else if (list.isEmpty)
          const EmptyCard(message: 'No assessments recorded yet')
        else ...[
          // `list` is already newest-first (backend sorts by
          // `createdAt: -1`) — `list[1]`, when present, is a real
          // previous assessment *event* to compare the latest one
          // against, not a fabricated baseline.
          _AssessmentSummaryHeader(
            latest: list.first,
            previous: list.length > 1 ? list[1] : null,
            r: r,
          ),
          r.gapH(16, tablet: 18, desktop: 20),
          _AssessmentCards(
            r: r,
            list: list.take(6).toList(),
            onOpen: (a) => _openResult(context, a),
          ),
        ],
      ],
    );
  }
}

/// New: report-level context above the individual cards — the latest
/// assessment's risk/type/date, its overall score and developmental
/// quotient (each with a change indicator against the previous
/// assessment event when one exists), a full Domain Breakdown for every
/// domain that latest assessment scored, and Strengths/Areas needing
/// focus derived from those same scores. No icons (see class doc).
class _AssessmentSummaryHeader extends StatelessWidget {
  final AssessmentModel latest;
  final AssessmentModel? previous;
  final Responsive r;

  const _AssessmentSummaryHeader({
    required this.latest,
    required this.previous,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    final color = riskColor(latest.displayRiskLevel);
    final domainEntries = latest.displayDomainScores
        .toKeyedMap()
        .entries
        .toList();
    final previousDomainScores = previous?.displayDomainScores.toKeyedMap();

    final scoreDelta = previous != null
        ? latest.displayOverallScore - previous!.displayOverallScore
        : null;
    final dqDelta = previous != null
        ? latest.displayDevelopmentalQuotient -
              previous!.displayDevelopmentalQuotient
        : null;

    return Container(
      width: double.infinity,
      padding: r.allPadding(16, tablet: 18, desktop: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: r.w(10),
            runSpacing: r.h(6),
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(10),
                  vertical: r.h(5),
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .12),
                  borderRadius: r.borderRadius(20),
                ),
                child: Text(
                  riskLabel(latest.displayRiskLevel),
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontSize: r.sp(12),
                  ),
                ),
              ),
              Text(
                '${assessmentTypeLabel(latest.displayType)} · ${AppDateUtils.formatDate(latest.displayDate)}',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: r.sp(11.5),
                ),
              ),
            ],
          ),

          r.gapH(16, tablet: 18, desktop: 18),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _ReportStat(
                  label: 'Overall score',
                  value: '${latest.displayOverallScore.round()}%',
                  delta: scoreDelta,
                  r: r,
                ),
              ),
              Expanded(
                child: _ReportStat(
                  label: 'Overall score',
                  value: latest.displayDevelopmentalQuotient.round().toString(),
                  delta: dqDelta,
                  r: r,
                ),
              ),
            ],
          ),

          if (domainEntries.isNotEmpty) ...[
            r.gapH(18, tablet: 20, desktop: 20),
            Container(height: 1, color: AppColors.divider),
            r.gapH(16, tablet: 18, desktop: 18),

            Text(
              'DOMAIN BREAKDOWN',
              style: TextStyle(
                fontSize: r.sp(10.5),
                fontWeight: FontWeight.w700,
                letterSpacing: .4,
                color: AppColors.textSecondary,
              ),
            ),
            r.gapH(10, tablet: 11, desktop: 12),

            for (final entry in domainEntries)
              Padding(
                padding: EdgeInsets.only(bottom: r.h(9)),
                child: DomainScoreRow(
                  domainKey: entry.key,
                  score: entry.value,
                  previousScore: () {
                    final prev = previousDomainScores?[entry.key];
                    return (prev != null && prev > 0) ? prev : null;
                  }(),
                  showIcon: false,
                ),
              ),

            r.gapH(6, tablet: 8, desktop: 8),
            StrengthsAndFocus(domainEntries: domainEntries, showIcons: false),
          ],
        ],
      ),
    );
  }
}

class _ReportStat extends StatelessWidget {
  final String label;
  final String value;
  final double? delta;
  final Responsive r;

  const _ReportStat({
    required this.label,
    required this.value,
    required this.delta,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: r.sp(22, tablet: 24, desktop: 26),
            fontWeight: FontWeight.w800,
          ),
        ),
        r.gapH(2),
        Text(
          label,
          style: TextStyle(color: AppColors.textSecondary, fontSize: r.sp(12)),
        ),
        if (delta != null) ...[
          r.gapH(5),
          Builder(
            builder: (context) {
              final rounded = delta!.round();
              if (rounded == 0) {
                return Text(
                  'No change',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                    fontSize: r.sp(12),
                  ),
                );
              }
              final improved = rounded > 0;
              final color = improved
                  ? AppColors.mintGreen
                  : AppColors.softCoral;
              return Text(
                '${improved ? '+' : ''}$rounded since last assessment',
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: r.sp(12),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _AssessmentCards extends StatelessWidget {
  final Responsive r;
  final List<AssessmentModel> list;
  final ValueChanged<AssessmentModel> onOpen;

  const _AssessmentCards({
    required this.r,
    required this.list,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Cards are content-sized (no forced aspect ratio) — two per row
        // once there's genuinely room, one per row otherwise. Same
        // local-width test `QuickStatsSection` uses for the same reason.
        final twoColumns = constraints.maxWidth >= 480;

        if (!twoColumns) {
          return Column(
            children: [
              for (final assessment in list)
                AdminAssessmentRow(
                  assessment: assessment,
                  onTap: () => onOpen(assessment),
                ),
            ],
          );
        }

        final rows = <Widget>[];
        for (var i = 0; i < list.length; i += 2) {
          final left = list[i];
          final right = i + 1 < list.length ? list[i + 1] : null;
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AdminAssessmentRow(
                    assessment: left,
                    onTap: () => onOpen(left),
                  ),
                ),
                r.gapW(12),
                Expanded(
                  child: right != null
                      ? AdminAssessmentRow(
                          assessment: right,
                          onTap: () => onOpen(right),
                        )
                      : const SizedBox(),
                ),
              ],
            ),
          );
        }
        return Column(children: rows);
      },
    );
  }
}
