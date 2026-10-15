import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/features/assessments/data/assessment_domains.dart';

/// Shared assessment-display primitives — used by both the Progress tab
/// (`child_detail_progress_tab.dart`) and the Full Assessment Report
/// (`assessment_report_screen.dart`). Kept in one file, imported by both,
/// rather than one importing the other — those two already need to
/// reference each other's widgets ("View Full Report" pushes the report;
/// the report reuses the tab's domain/strength/delta widgets), which would
/// otherwise be a circular import between them.

/// Severity-band color for an assessment domain's 0–100 score, matching
/// the same 3-tier thresholds `assessment_result_screen.dart` and the
/// backend's own `risk_level` use (green ≥70, amber ≥40, red <40) — the
/// color always comes from the score itself, never from a fixed per-domain
/// palette (the "Domain colour reads as severity" bug the approved
/// redesign calls out: a fixed color per domain name would render a poor
/// Communication score in reassuring mint just because Communication
/// happens to be mint elsewhere).
Color pctSeverityColor(double pct) {
  if (pct >= 70) return AppColors.mintGreen;
  if (pct >= 40) return AppColors.warmYellow;
  return AppColors.softCoral;
}

String pctSeverityLabel(double pct) {
  if (pct >= 70) return 'Typical';
  if (pct >= 40) return 'Mild';
  return 'Moderate';
}

/// Domain metadata (title/icon) lookup, reusing the same source of truth
/// the therapist-facing assessment screens use — no new domain labels.
AssessmentDomain? domainMeta(String key) {
  for (final d in kAssessmentDomains) {
    if (d.key == key) return d;
  }
  return null;
}

/// Same risk-level → color/label convention as
/// `assessment_result_screen.dart`'s `_riskColor`/`_riskLabel`.
Color riskColor(String risk) => switch (risk) {
  'green' => AppColors.mintGreen,
  'red' => AppColors.softCoral,
  _ => AppColors.warmYellow,
};

String riskLabel(String risk) => switch (risk) {
  'green' => 'Low Risk',
  'red' => 'High Risk',
  _ => 'Moderate Risk',
};

String assessmentTypeLabel(String type) => switch (type) {
  'initial' => 'Initial assessment',
  'monthly' => 'Monthly assessment',
  'quarterly' => 'Quarterly assessment',
  _ => 'Assessment',
};

/// One assessment domain as a compact row — replaces the old fixed-aspect
/// `GridView` tile, which forced every domain (a one-word name or a much
/// longer one) into the same box shape and left visible empty space for
/// short content. A row is content-driven: name, current score + severity
/// badge, a thin progress bar, and — when available — the previous score
/// as a small secondary caption, matching the approved design's domain
/// list treatment. Used by both the Progress tab's "Domain breakdown" and
/// the Full Assessment Report's "Domain Performance" section.
class DomainScoreRow extends StatelessWidget {
  final String domainKey;
  final double? score;
  final double? previousScore;
  // Centre Head's Assessment Report reuses this row without its leading
  // domain icon (per an explicit "no icons" request there) — defaults to
  // `true` so Parent's own Progress tab / Assessment Report screen (this
  // widget's original callers) render exactly as before.
  final bool showIcon;

  const DomainScoreRow({
    super.key,
    required this.domainKey,
    required this.score,
    this.previousScore,
    this.showIcon = true,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final meta = domainMeta(domainKey);
    final color = score == null
        ? AppColors.textSecondary
        : pctSeverityColor(score!);
    final progress = ((score ?? 0) / 100).clamp(0.0, 1.0);

    return Container(
      width: double.infinity,
      padding: r.allPadding(12, tablet: 13, desktop: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(12, tablet: 13, desktop: 14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (showIcon) ...[
                Icon(
                  meta?.icon ?? Icons.circle_outlined,
                  size: r.icon(15),
                  color: color,
                ),
                r.gapW(8),
              ],
              Expanded(
                child: Text(
                  meta?.title ?? domainKey,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: r.sp(13, tablet: 13.5, desktop: 14),
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              r.gapW(8),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(8),
                  vertical: r.h(3),
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: r.borderRadius(8),
                ),
                child: Text(
                  score == null
                      ? 'Not assessed'
                      : '${score!.round()}% · ${pctSeverityLabel(score!)}',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontSize: r.sp(11, tablet: 11.5, desktop: 12),
                  ),
                ),
              ),
            ],
          ),

          r.gapH(8),

          ClipRRect(
            borderRadius: BorderRadius.circular(r.radius(4)),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: r.h(6, tablet: 6.5, desktop: 7),
              backgroundColor: AppColors.card,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),

          if (previousScore != null) ...[
            r.gapH(5),
            Text(
              'Previous: ${previousScore!.round()}%',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: r.sp(10.5, tablet: 11, desktop: 11.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One compact domain tag — used by [StrengthsAndFocus].
class DomainChip extends StatelessWidget {
  final String domainKey;
  final Color color;
  // See `DomainScoreRow.showIcon` — same reasoning, same default.
  final bool showIcon;

  const DomainChip({
    super.key,
    required this.domainKey,
    required this.color,
    this.showIcon = true,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final meta = domainMeta(domainKey);

    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.w(10), vertical: r.h(6)),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: r.borderRadius(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon) ...[
            Icon(
              meta?.icon ?? Icons.circle_outlined,
              size: r.icon(12),
              color: color,
            ),
            r.gapW(5),
          ],
          // Flexible + maxLines/ellipsis: a `mainAxisSize.min` Row still
          // gets a bounded max-width from its parent `Wrap` (Wrap
          // constrains each child's width, it doesn't give them unbounded
          // space) — a longer domain title with neither could overflow
          // instead of just wrapping to a narrower chip.
          Flexible(
            child: Text(
              meta?.title ?? domainKey,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontSize: r.sp(11.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Domains ≥70% ("Strengths") and <40% ("Areas needing focus") — same
/// thresholds `assessment_result_screen.dart` uses, purely derived from
/// already-loaded domain scores, nothing invented.
class StrengthsAndFocus extends StatelessWidget {
  final List<MapEntry<String, double>> domainEntries;
  // See `DomainScoreRow.showIcon` — threaded down to each `DomainChip`.
  final bool showIcons;

  const StrengthsAndFocus({
    super.key,
    required this.domainEntries,
    this.showIcons = true,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final strengths = domainEntries.where((e) => e.value >= 70).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final focus = domainEntries.where((e) => e.value < 40).toList()
      ..sort((a, b) => a.value.compareTo(b.value));

    if (strengths.isEmpty && focus.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (strengths.isNotEmpty) ...[
          Text(
            'Strengths',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: r.sp(15, tablet: 16, desktop: 17),
              color: AppColors.mintGreen,
            ),
          ),
          r.gapH(10),
          Wrap(
            spacing: r.w(8),
            runSpacing: r.h(8),
            children: [
              for (final e in strengths)
                DomainChip(
                  domainKey: e.key,
                  color: AppColors.mintGreen,
                  showIcon: showIcons,
                ),
            ],
          ),
        ],

        if (strengths.isNotEmpty && focus.isNotEmpty) r.gapH(20),

        if (focus.isNotEmpty) ...[
          Text(
            'Areas needing focus',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: r.sp(15, tablet: 16, desktop: 17),
              color: AppColors.softCoral,
            ),
          ),
          r.gapH(10),
          Wrap(
            spacing: r.w(8),
            runSpacing: r.h(8),
            children: [
              for (final e in focus)
                DomainChip(
                  domainKey: e.key,
                  color: AppColors.softCoral,
                  showIcon: showIcons,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Per-domain score deltas between the latest and previous assessment
/// snapshots, for domains scored in both. Only rendered where called with
/// both snapshots present — no placeholder comparison is shown.
class SinceLastAssessment extends StatelessWidget {
  final AssessmentSnapshot latest;
  final AssessmentSnapshot previous;

  const SinceLastAssessment({
    super.key,
    required this.latest,
    required this.previous,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final latestMap = latest.domainScores.toKeyedMap();
    final previousMap = previous.domainScores.toKeyedMap();

    final deltas = <MapEntry<String, double>>[];
    for (final key in latestMap.keys) {
      final l = latestMap[key] ?? 0;
      final p = previousMap[key] ?? 0;
      if (l > 0 && p > 0) deltas.add(MapEntry(key, l - p));
    }
    deltas.sort((a, b) => b.value.abs().compareTo(a.value.abs()));
    final top = deltas.take(6).toList();

    final overallDelta = latest.overallScorePct - previous.overallScorePct;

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
          Row(
            children: [
              Text(
                'Overall score',
                style: TextStyle(
                  fontSize: r.sp(13),
                  color: AppColors.textSecondary,
                ),
              ),
              const Spacer(),
              DeltaBadge(delta: overallDelta, r: r),
            ],
          ),

          if (top.isNotEmpty) ...[
            r.gapH(14),
            Divider(height: 1, color: AppColors.divider),
            r.gapH(14),
            for (var i = 0; i < top.length; i++) ...[
              if (i > 0) r.gapH(10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      domainMeta(top[i].key)?.title ?? top[i].key,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: r.sp(12.5)),
                    ),
                  ),
                  DeltaBadge(delta: top[i].value, r: r),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Improved/declined/unchanged delta pill — green with an up arrow, coral
/// with a down arrow, or a neutral "No change". [suffix] is appended
/// straight after the number (default `%`, for assessment percentage-point
/// deltas); [unit] is appended after that with a leading space (e.g.
/// `' pts'` for a raw 0–10 score-point delta, where a bare `%` would
/// misleadingly imply a percentage).
class DeltaBadge extends StatelessWidget {
  final double delta;
  final Responsive r;
  final String suffix;
  final String unit;

  const DeltaBadge({
    super.key,
    required this.delta,
    required this.r,
    this.suffix = '%',
    this.unit = '',
  });

  @override
  Widget build(BuildContext context) {
    final rounded = delta.round();
    final improved = rounded > 0;
    final unchanged = rounded == 0;
    final color = unchanged
        ? AppColors.textSecondary
        : (improved ? AppColors.mintGreen : AppColors.softCoral);
    final icon = unchanged
        ? Icons.remove
        : (improved ? Icons.arrow_upward : Icons.arrow_downward);
    final text = unchanged
        ? 'No change'
        : '${improved ? '+' : ''}$rounded$suffix$unit';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: r.icon(14), color: color),
        r.gapW(4),
        Text(
          text,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: r.sp(12.5),
          ),
        ),
      ],
    );
  }
}
