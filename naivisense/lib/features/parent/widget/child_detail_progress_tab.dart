import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/parent/screens/assessment_report_screen.dart';
import 'package:naivisense/features/parent/widget/domain_score_row.dart';
import 'package:naivisense/features/parent/widget/empty_hint.dart';
import 'package:naivisense/features/parent/widget/mood_note.dart';
import 'package:naivisense/features/parent/widget/score_band.dart';
import 'package:naivisense/features/parent/widget/section_header.dart';

/// Progress tab — §3c of the approved Parent redesign.
///
/// "Progress trend" and "Last session scores" are built entirely from
/// `parentSessionsProvider` (already fetched for this screen — no new
/// provider). Each trend point is the average of that session's 4 domain
/// scores (simpler than 4 separate per-domain charts, and still genuinely
/// reflects the data — not fabricated).
///
/// The assessment-derived sections below reuse the child's clinical
/// `Assessment` (`parentAssessmentProvider`, already fetched at
/// `ChildDetailScreen` level) — the same 15-domain, 0–100 data the
/// therapist-facing assessment screens already show, previously never
/// surfaced to parents. Both data sources are independent: whichever is
/// available renders; nothing is fabricated when one is missing.
///
/// Layout: mobile is the already-approved single stacked column,
/// unchanged. Tablet/desktop split into two columns per the approved
/// design's Child Detail dashboard (trend-related content left, the
/// assessment's own overview/breakdown right) — same sections, just
/// grouped side by side instead of one long scroll, matching the same
/// two-column pattern already used by the Today/History tabs.
///
/// Shared assessment-display primitives (domain rows, strengths/focus,
/// the delta pill, the domain/risk lookups) live in `domain_score_row.dart`
/// so both this tab and `AssessmentReportScreen` can use them without a
/// circular import between the two.
class ChildDetailProgressTab extends StatelessWidget {
  final String childId;
  final String childName;
  final AsyncValue<List<SessionModel>> sessions;
  final AsyncValue<AssessmentModel?> assessment;

  const ChildDetailProgressTab({
    super.key,
    required this.childId,
    required this.childName,
    required this.sessions,
    required this.assessment,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final completed =
        sessions.valueOrNull
            ?.where(
              (s) =>
                  s.status == 'completed' && s.notes?.hasMeasuredScores == true,
            )
            .toList()
          ?..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

    final latest = (completed != null && completed.isNotEmpty)
        ? completed.last
        : null;
    final trend = latest == null
        ? const <SessionModel>[]
        : (completed!.length > 6
              ? completed.sublist(completed.length - 6)
              : completed);

    final snapshot = assessment.valueOrNull?.latest;
    final previousSnapshot = assessment.valueOrNull?.previous;

    if (sessions.isLoading && assessment.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final stillLoading = sessions.isLoading || assessment.isLoading;
    if ((sessions.hasError || assessment.hasError) &&
        latest == null &&
        snapshot == null) {
      return const EmptyHint(
        message: 'Unable to load progress. Use Refresh child records to retry.',
        icon: Icons.error_outline,
      );
    }
    if (!stillLoading && latest == null && snapshot == null) {
      return const EmptyHint(message: 'No progress data yet');
    }

    final domainEntries =
        snapshot?.domainScores.toKeyedMap().entries.toList() ??
        const <MapEntry<String, double>>[];

    final previousDomainScores = previousSnapshot?.domainScores.toKeyedMap();

    final trendSection = _TrendAndScores(latest: latest, trend: trend, r: r);
    final assessmentSection = snapshot == null
        ? null
        : _AssessmentSection(
            snapshot: snapshot,
            domainEntries: domainEntries,
            previousDomainScores: previousDomainScores,
            r: r,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (sessions.hasError || assessment.hasError) ...[
          Text(
            '${sessions.hasError ? 'Session progress' : 'Assessment data'} could not load. Showing available records; use Refresh child records to retry.',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          r.gapH(16),
        ],
        if (r.isMobile) ...[
          trendSection,
          if (assessmentSection != null) ...[r.gapH(24), assessmentSection],
        ] else
          // Plain Row+Expanded (not IntrinsicHeight) — both columns contain
          // a `GridView.count`, whose internal Viewport doesn't support
          // intrinsic-dimension computation and would throw under
          // IntrinsicHeight. Unequal column heights are fine here, same as
          // every other 2-column tab in this redesign (Today/History/Plan).
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: trendSection),
              if (assessmentSection != null) ...[
                r.gapW(24, tablet: 28, desktop: 32),
                Expanded(child: assessmentSection),
              ],
            ],
          ),

        if (snapshot != null && previousSnapshot != null) ...[
          r.gapH(24),

          const SectionHeader(
            title: 'Since last assessment',
            icon: Icons.trending_up_outlined,
          ),

          r.gapH(12),

          SinceLastAssessment(latest: snapshot, previous: previousSnapshot),
        ],

        if (snapshot != null) ...[
          r.gapH(24),

          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AssessmentReportScreen(
                      childName: childName,
                      snapshot: snapshot,
                      previous: previousSnapshot,
                    ),
                  ),
                );
              },
              icon: Icon(Icons.bar_chart_outlined, size: r.icon(18)),
              label: Text(
                'View Full Report',
                style: TextStyle(fontSize: r.sp(13)),
              ),
              style: TextButton.styleFrom(foregroundColor: AppColors.mintGreen),
            ),
          ),
        ],
      ],
    );
  }
}

/// "Progress trend" chart + "Last session scores" grid — the left column
/// on tablet/desktop, the top block on mobile.
class _TrendAndScores extends StatelessWidget {
  final SessionModel? latest;
  final List<SessionModel> trend;
  final Responsive r;

  const _TrendAndScores({
    required this.latest,
    required this.trend,
    required this.r,
  });

  int _average(SessionModel s) {
    final n = s.notes!;
    return n.averageScore!.round();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: SectionHeader(
                title: 'Progress trend',
                icon: Icons.show_chart_outlined,
              ),
            ),
            if (trend.length >= 2)
              DeltaBadge(
                delta: (_average(trend.last) - _average(trend.first))
                    .toDouble(),
                r: r,
                suffix: '',
                unit: ' pts',
              ),
          ],
        ),

        r.gapH(6),
        if (latest == null)
          const EmptyHint(message: 'No session notes yet')
        else ...[
          Text(
            'Last ${trend.length} session${trend.length == 1 ? '' : 's'} · average of assessed domains',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(12),
            ),
          ),

          r.gapH(16),

          if (trend.length < 2)
            const EmptyHint(message: 'Not enough sessions yet to chart a trend')
          else
            _TrendChart(trend: trend, r: r),
          Material(
            color: Colors.transparent,
            child: ExpansionTile(
              key: const PageStorageKey('parent-session-measurements'),
              title: const Text('Session measurements (0–10)'),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final session in trend)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '${AppDateUtils.formatDate(session.scheduledAt)}: ${session.notes!.averageScore!.toStringAsFixed(1)} / 10 · average of assessed domains',
                    ),
                  ),
              ],
            ),
          ),

          r.gapH(24),

          Container(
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Last session scores',
                        style: TextStyle(
                          fontSize: r.sp(15, tablet: 16, desktop: 17),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      AppDateUtils.formatDate(latest!.scheduledAt),
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: r.sp(11.5),
                      ),
                    ),
                  ],
                ),

                if (latest!.notes!.mood.isNotEmpty) ...[
                  r.gapH(10),
                  MoodBadge(mood: latest!.notes!.mood, responsive: r),
                ],

                r.gapH(12),

                Wrap(
                  spacing: r.w(8),
                  runSpacing: r.h(8),
                  children: [
                    _ScoreChip(
                      label: 'Attention',
                      score: latest!.notes!.attentionScore,
                      r: r,
                    ),
                    _ScoreChip(
                      label: 'Communication',
                      score: latest!.notes!.communicationScore,
                      r: r,
                    ),
                    _ScoreChip(
                      label: 'Motor Skills',
                      score: latest!.notes!.motorScore,
                      r: r,
                    ),
                    _ScoreChip(
                      label: 'Behavior',
                      score: latest!.notes!.behaviorScore,
                      r: r,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// One "label: X/10" pill, colored by [scoreBandColor] — the compact
/// dashboard-metric treatment for a session's domain scores, replacing
/// the old fixed-aspect `ScoreTile` grid (four boxes with a title, a bar,
/// and a number each — a lot of box for one small piece of information).
class _ScoreChip extends StatelessWidget {
  final String label;
  final int? score;
  final Responsive r;

  const _ScoreChip({required this.label, required this.score, required this.r});

  @override
  Widget build(BuildContext context) {
    final color = scoreBandColor(score);

    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.w(11), vertical: r.h(6)),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: r.borderRadius(8),
      ),
      child: Text(
        score == null ? '$label: Not assessed' : '$label: $score/10',
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: r.sp(12, tablet: 12.5, desktop: 13),
        ),
      ),
    );
  }
}

/// Assessment overview + domain breakdown + strengths/focus — the right
/// column on tablet/desktop, the lower block on mobile.
class _AssessmentSection extends StatelessWidget {
  final AssessmentSnapshot snapshot;
  final List<MapEntry<String, double>> domainEntries;
  final Map<String, double>? previousDomainScores;
  final Responsive r;

  const _AssessmentSection({
    required this.snapshot,
    required this.domainEntries,
    required this.previousDomainScores,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Assessment overview',
          icon: Icons.fact_check_outlined,
        ),

        r.gapH(12),

        _AssessmentOverviewCard(snapshot: snapshot),

        if (domainEntries.isNotEmpty) ...[
          r.gapH(24),

          Text(
            'Domain breakdown',
            style: TextStyle(
              fontSize: r.sp(15, tablet: 16, desktop: 17),
              fontWeight: FontWeight.w700,
            ),
          ),

          r.gapH(12),

          // A vertical list of compact rows (not a fixed-aspect grid) —
          // content-driven height instead of forcing every domain, short
          // name or long, into an identical box with leftover empty space.
          Column(
            children: [
              for (final entry in domainEntries)
                Padding(
                  padding: EdgeInsets.only(bottom: r.h(9)),
                  child: DomainScoreRow(
                    domainKey: entry.key,
                    score: entry.value,
                    previousScore: previousDomainScores?[entry.key] != null
                        ? (previousDomainScores![entry.key]! > 0
                              ? previousDomainScores![entry.key]
                              : null)
                        : null,
                  ),
                ),
            ],
          ),
        ],

        if (domainEntries.isNotEmpty) ...[
          r.gapH(24),
          StrengthsAndFocus(domainEntries: domainEntries),
        ],
      ],
    );
  }
}

/// Session-average trend as a proper line+area chart (fl_chart, already an
/// app dependency — no new package) instead of the old hand-rolled
/// `Container` bar row, per the approved design's "Overall trend" card.
class _TrendChart extends StatelessWidget {
  final List<SessionModel> trend;
  final Responsive r;

  const _TrendChart({required this.trend, required this.r});

  int _average(SessionModel s) {
    final n = s.notes!;
    return n.averageScore!.round();
  }

  @override
  Widget build(BuildContext context) {
    final spots = [
      for (var i = 0; i < trend.length; i++)
        FlSpot(i.toDouble(), _average(trend[i]).toDouble()),
    ];
    final latestScore = spots.last.y;
    final color = scoreBandColor(latestScore.round());

    return Container(
      padding: r.allPadding(16, tablet: 18, desktop: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 18),
        border: Border.all(color: AppColors.divider),
      ),
      child: SizedBox(
        height: r.h(140, tablet: 160, desktop: 180),
        child: LineChart(
          LineChartData(
            minY: 0,
            maxY: 10,
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: 2.5,
              getDrawingHorizontalLine: (_) =>
                  FlLine(color: AppColors.divider, strokeWidth: 1),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              leftTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 22,
                  interval: 1,
                  getTitlesWidget: (value, meta) {
                    final i = value.round();
                    if (i < 0 || i >= trend.length)
                      return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        AppDateUtils.formatShortDate(trend[i].scheduledAt),
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: r.sp(9.5),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => AppColors.textPrimary,
                getTooltipItems: (touchedSpots) => touchedSpots
                    .map(
                      (s) => LineTooltipItem(
                        '${s.y.round()}/10',
                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: true,
                curveSmoothness: 0.25,
                color: color,
                barWidth: 2.5,
                dotData: FlDotData(
                  show: true,
                  getDotPainter: (spot, percent, bar, index) =>
                      FlDotCirclePainter(
                        radius: 3.5,
                        color: color,
                        strokeWidth: 2,
                        strokeColor: AppColors.surface,
                      ),
                ),
                belowBarData: BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      color.withValues(alpha: 0.22),
                      color.withValues(alpha: 0.02),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Risk badge + overall score % + developmental quotient for the child's
/// latest assessment snapshot.
class _AssessmentOverviewCard extends StatelessWidget {
  final AssessmentSnapshot snapshot;

  const _AssessmentOverviewCard({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final color = riskColor(snapshot.riskLevel);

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
                '${assessmentTypeLabel(snapshot.type)} · ${AppDateUtils.formatDate(snapshot.date)}',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: r.sp(11.5),
                ),
              ),
            ],
          ),

          r.gapH(16),

          Row(
            children: [
              Expanded(
                child: _StatBlock(
                  label: 'Overall score',
                  value: '${snapshot.overallScorePct.round()}%',
                  r: r,
                ),
              ),
              Expanded(
                child: _StatBlock(
                  label: 'Developmental quotient',
                  value: snapshot.developmentalQuotient.round().toString(),
                  r: r,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatBlock extends StatelessWidget {
  final String label;
  final String value;
  final Responsive r;

  const _StatBlock({required this.label, required this.value, required this.r});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: r.sp(20, tablet: 22, desktop: 24),
            fontWeight: FontWeight.w800,
          ),
        ),
        r.gapH(2),
        Text(
          label,
          style: TextStyle(color: AppColors.textSecondary, fontSize: r.sp(12)),
        ),
      ],
    );
  }
}
