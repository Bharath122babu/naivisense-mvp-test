import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/features/assessments/data/assessment_domains.dart';
import 'package:naivisense/features/parent/widget/domain_score_row.dart';
import 'package:naivisense/features/parent/widget/empty_hint.dart';
import 'package:naivisense/features/parent/widget/mood_note.dart';
import 'package:naivisense/features/parent/widget/section_header.dart';

/// Full Assessment Report — pushed from the Progress tab's "View Full
/// Report" action.
///
/// Previously that button opened `WeeklyReportScreen`: a home-plan
/// compliance + weekly session-trend report with no assessment content at
/// all, so a parent tapping "View Full Report" from the assessment scores
/// section landed on a screen with none of that data. This screen is the
/// actual assessment report: it takes the same `AssessmentSnapshot`
/// (latest, and previous when available) the Progress tab already has —
/// no new provider, no new fetch — and renders every field that snapshot
/// actually carries. Nothing here is fabricated: a field that isn't
/// present in the data (e.g. no previous snapshot) simply doesn't get a
/// section, rather than a placeholder.
class AssessmentReportScreen extends StatelessWidget {
  final String childName;
  final AssessmentSnapshot snapshot;
  final AssessmentSnapshot? previous;

  const AssessmentReportScreen({
    super.key,
    required this.childName,
    required this.snapshot,
    this.previous,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final domainEntries = <MapEntry<String, double>>[
      for (final domain in kAssessmentDomains)
        if (snapshot.domainScores.toKeyedMap().containsKey(domain.key))
          MapEntry(domain.key, snapshot.domainScores.toKeyedMap()[domain.key]!),
    ];

    final summary = _OverallSummary(
      snapshot: snapshot,
      previous: previous,
      r: r,
    );
    final domainPerformance = _DomainPerformance(
      domainEntries: domainEntries,
      r: r,
    );
    final sideColumn = _SideColumn(
      snapshot: snapshot,
      previous: previous,
      domainEntries: domainEntries,
      r: r,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Assessment Report'),
            Text(
              '$childName · ${AppDateUtils.formatDate(snapshot.date)}',
              style: TextStyle(
                fontSize: r.sp(12),
                fontWeight: FontWeight.normal,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: r.horizontalPadding,
            vertical: r.verticalPadding,
          ),
          child: r.isMobile
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    summary,
                    r.gapH(24),
                    domainPerformance,
                    r.gapH(24),
                    sideColumn,
                  ],
                )
              // Tablet/desktop: domain performance (the longest content)
              // gets the wider column; everything else stacks beside it.
              // No max-width cap — this is a full-screen report, not a
              // narrow reading column, and the task explicitly calls out
              // avoiding one here.
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [summary, r.gapH(24), domainPerformance],
                      ),
                    ),
                    r.gapW(24, tablet: 28, desktop: 32),
                    Expanded(flex: 2, child: sideColumn),
                  ],
                ),
        ),
      ),
    );
  }
}

/// "Overall Summary" — overall score, developmental quotient, risk level,
/// and (when a previous snapshot exists) the change since then.
class _OverallSummary extends StatelessWidget {
  final AssessmentSnapshot snapshot;
  final AssessmentSnapshot? previous;
  final Responsive r;

  const _OverallSummary({
    required this.snapshot,
    required this.previous,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    final color = riskColor(snapshot.riskLevel);

    return Container(
      width: double.infinity,
      padding: r.allPadding(18, tablet: 20, desktop: 22),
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
            runSpacing: r.h(8),
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(10),
                  vertical: r.h(5),
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: r.borderRadius(20),
                ),
                child: Text(
                  riskLabel(snapshot.riskLevel),
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontSize: r.sp(12),
                  ),
                ),
              ),
              Text(
                assessmentTypeLabel(snapshot.type),
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: r.sp(11.5),
                ),
              ),
              if (snapshot.assessedBy.trim().isNotEmpty)
                Text(
                  'by ${snapshot.assessedBy}',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: r.sp(11.5),
                  ),
                ),
            ],
          ),

          r.gapH(18),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _SummaryStat(
                  label: 'Overall score',
                  value: '${snapshot.overallScorePct.round()}%',
                  r: r,
                  delta: previous != null
                      ? snapshot.overallScorePct - previous!.overallScorePct
                      : null,
                ),
              ),
              Expanded(
                child: _SummaryStat(
                  label: 'Overall score',
                  value: snapshot.developmentalQuotient.round().toString(),
                  r: r,
                  delta: previous != null
                      ? snapshot.developmentalQuotient -
                            previous!.developmentalQuotient
                      : null,
                  deltaSuffix: '',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  final String label;
  final String value;
  final Responsive r;
  final double? delta;
  final String deltaSuffix;

  const _SummaryStat({
    required this.label,
    required this.value,
    required this.r,
    this.delta,
    this.deltaSuffix = '%',
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: r.sp(24, tablet: 26, desktop: 28),
            fontWeight: FontWeight.w800,
          ),
        ),
        r.gapH(2),
        Text(
          label,
          style: TextStyle(color: AppColors.textSecondary, fontSize: r.sp(12)),
        ),
        if (delta != null) ...[
          r.gapH(6),
          DeltaBadge(delta: delta!, r: r, suffix: deltaSuffix),
        ],
      ],
    );
  }
}

/// "Domain Performance" — every scored domain, current + previous score
/// and a visual indicator, reusing the same [DomainScoreRow] the Progress
/// tab's "Domain breakdown" uses.
class _DomainPerformance extends StatelessWidget {
  final List<MapEntry<String, double>> domainEntries;
  final Responsive r;

  const _DomainPerformance({required this.domainEntries, required this.r});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Domain Performance',
          icon: Icons.bar_chart_outlined,
        ),
        for (final domain in kAssessmentDomains)
          if (!domainEntries.any((entry) => entry.key == domain.key))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DomainScoreRow(domainKey: domain.key, score: null),
            ),
        r.gapH(12),
        if (domainEntries.isEmpty)
          const EmptyHint(message: 'No domain scores in this assessment')
        else
          for (final entry in domainEntries)
            Padding(
              padding: EdgeInsets.only(bottom: r.h(9)),
              child: DomainScoreRow(domainKey: entry.key, score: entry.value),
            ),
      ],
    );
  }
}

/// Strengths / Areas Needing Focus, Assessment Details, and the
/// previous-assessment comparison — the narrower column on tablet/desktop,
/// stacked below Domain Performance on mobile.
class _SideColumn extends StatelessWidget {
  final AssessmentSnapshot snapshot;
  final AssessmentSnapshot? previous;
  final List<MapEntry<String, double>> domainEntries;
  final Responsive r;

  const _SideColumn({
    required this.snapshot,
    required this.previous,
    required this.domainEntries,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (domainEntries.isNotEmpty) ...[
          StrengthsAndFocus(domainEntries: domainEntries),
          r.gapH(24),
        ],

        const SectionHeader(
          title: 'Assessment Details',
          icon: Icons.description_outlined,
        ),
        r.gapH(12),
        Container(
          width: double.infinity,
          padding: r.allPadding(16, tablet: 18, desktop: 20),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: r.borderRadius(14, tablet: 16, desktop: 18),
            border: Border.all(color: AppColors.divider),
          ),
          child: snapshot.generalNotes.trim().isEmpty
              ? Text(
                  'No additional notes for this assessment.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: r.sp(13),
                  ),
                )
              : NoteRow(
                  icon: Icons.notes_outlined,
                  color: AppColors.textSecondary,
                  label: 'General notes',
                  text: snapshot.generalNotes,
                  responsive: r,
                ),
        ),

        if (previous != null) ...[
          r.gapH(24),
          const SectionHeader(
            title: 'Previous Assessment',
            icon: Icons.history_outlined,
          ),
          r.gapH(12),
          Text(
            assessmentTypeLabel(previous!.type),
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(12),
            ),
          ),
          r.gapH(4),
          Text(
            AppDateUtils.formatDate(previous!.date),
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(11.5),
            ),
          ),
          r.gapH(12),
          SinceLastAssessment(latest: snapshot, previous: previous!),
        ],
      ],
    );
  }
}
