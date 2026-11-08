import '../../therapist/providers/therapist_provider.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/repositories/reports_repository.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import '../../../shared/widgets/trend_chart.dart';
import '../providers/reports_provider.dart';

/// The Therapist "Reports" feature — there's no dedicated design mockup
/// for this screen (confirmed against the approved Claude Design file,
/// which covers Home/Sessions/Children/Assessment/Plans/AI but not
/// Reports); this rebuild brings it onto the same `Responsive` utility
/// and chrome conventions (the AppBar "Home" shortcut) already
/// established across the rest of the redesigned Therapist app, rather
/// than the ad hoc LayoutBuilder/MediaQuery scaling it had before — the
/// same fix already applied to `assessment_result_screen.dart`.
///
/// A real, pre-existing bug fixed here: the previous version computed
/// `DateTime.now()` directly inside `build()` to key the report's date
/// range. Since `ref.watch`ing a `FutureProvider.family` with a
/// millisecond-precision `DateTime` key means every distinct value is a
/// *new* provider instance, and every time that new instance resolved to
/// data it triggered a rebuild — which computed a *new* `now()` and
/// watched yet another fresh instance — the screen never stopped
/// refetching (confirmed directly: a stub repository was hit 9+ times in
/// under half a second with no user interaction). Computing the date
/// range once in `initState` fixes this without changing what's fetched.
class WeeklyReportScreen extends ConsumerStatefulWidget {
  final String childId;
  final String childName;

  const WeeklyReportScreen({
    super.key,
    required this.childId,
    required this.childName,
  });

  @override
  ConsumerState<WeeklyReportScreen> createState() => _WeeklyReportScreenState();
}

class _WeeklyReportScreenState extends ConsumerState<WeeklyReportScreen> {
  late final DateTime _to = DateTime.now();
  late final DateTime _from = _to.subtract(const Duration(days: 30));

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final params = ReportParams(childId: widget.childId, from: _from, to: _to);
    final report = ref.watch(progressReportProvider(params));

    return Scaffold(
      backgroundColor: AppColors.background,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Text(
          '${widget.childName} — Progress Report',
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
            onPressed: () => Navigator.popUntil(context, (route) => route.isFirst),
            icon: Icon(Icons.home_outlined, size: r.icon(18, tablet: 19, desktop: 20)),
            label: const Text('Home'),
          ),
        ],
      ),
      body: SafeArea(
        child: report.when(
          loading: () => const sw.LoadingWidget(),
          error: (e, _) => sw.ErrorWidget(message: ErrorHandlerService.handle(e).message),
          data: (data) {
            final content = _ReportBody(childId: widget.childId, report: data, r: r);

            // Center and constrain content on tablet/desktop.
            if (r.isMobile) return content;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: content,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ReportBody extends ConsumerWidget {
  final String childId;
  final ProgressReport report;
  final Responsive r;

  const _ReportBody({
    required this.childId,
    required this.report,
    required this.r,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Weekly average-of-4-domains trend (same averaging approach the
    // Progress tab's session-level trend chart uses, applied per week),
    // 0-10 scale — same scale session-note scores already use elsewhere.
    final weeksWithScores = report.sessionsByWeek
        .where((w) => w.avgOverall != null)
        .toList();
    final values = weeksWithScores.map((w) => w.avgOverall!).toList();
    final labels = weeksWithScores.map((w) => 'Wk ${w.week}').toList();

    return ListView(
      padding: r.allPadding(16, tablet: 24, desktop: 24),
      children: [
        _SummaryRow(
          totalSessions: report.totalSessions,
          completedSessions: report.completedSessions,
          compliancePct: report.compliancePct,
          r: r,
        ),
        r.gapH(20, tablet: 24, desktop: 24),
        if (values.isNotEmpty) ...[
          AppCard(
            child: TrendChart(
              title: 'Weekly Domain Average',
              values: values,
              labels: labels,
            ),
          ),
          r.gapH(20, tablet: 24, desktop: 24),
        ],
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.workspace_premium_outlined, color: AppColors.emerald, size: r.icon(18)),
                  r.gapW(8),
                  Text(
                    'Multidisciplinary Milestone Wins',
                    style: TextStyle(
                      fontSize: r.sp(14),
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              r.gapH(10),
              Builder(
                builder: (context) {
                  final goals = ref.watch(therapistChildGoalsProvider(childId)).valueOrNull ?? const [];
                  final completedGoals = goals.where((g) => g.status == 'completed' || (g.progressPct != null && g.progressPct! >= 100)).toList();
                  if (completedGoals.isNotEmpty) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final goal in completedGoals)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              '• ${goal.title}${goal.targetDescription.trim().isNotEmpty ? ": " + goal.targetDescription : ""}',
                              style: TextStyle(
                                fontSize: r.sp(12),
                                color: AppColors.textSecondary,
                                height: 1.5,
                              ),
                            ),
                          ),
                      ],
                    );
                  }
                  return Text(
                    'No completed milestones recorded for this period yet. Goal achievements and milestone progress will appear here as therapy targets are completed.',
                    style: TextStyle(
                      fontSize: r.sp(12),
                      fontStyle: FontStyle.italic,
                      color: AppColors.textSecondary,
                      height: 1.5,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        r.gapH(20, tablet: 24, desktop: 24),
        AppCard(
          child: _ComplianceBar(pct: report.compliancePct, r: r),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final int totalSessions;
  final int completedSessions;
  final double compliancePct;
  final Responsive r;

  const _SummaryRow({
    required this.totalSessions,
    required this.completedSessions,
    required this.compliancePct,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    // Wrap (not Row) so a very narrow width can't overflow — each tile
    // sizes to a fraction of the available width instead of assuming a
    // fixed 2-up layout will always fit.
    return LayoutBuilder(
      builder: (context, constraints) {
        final tileWidth = r.isMobile
            ? (constraints.maxWidth - r.w(12)) / 2
            : (constraints.maxWidth - r.w(12, tablet: 16, desktop: 16)) / 2;

        return Wrap(
          spacing: r.w(12, tablet: 16, desktop: 16),
          runSpacing: r.h(12, tablet: 16, desktop: 16),
          children: [
            SizedBox(
              width: tileWidth,
              child: _KpiCard(
                label: 'Sessions',
                value: '$completedSessions/$totalSessions',
                r: r,
              ),
            ),
            SizedBox(
              width: tileWidth,
              child: _KpiCard(
                label: 'Compliance',
                value: '${compliancePct.round()}%',
                r: r,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final Responsive r;

  const _KpiCard({required this.label, required this.value, required this.r});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: r.symmetricPadding(
        horizontal: 12,
        horizontalTablet: 16,
        horizontalDesktop: 16,
        vertical: 16,
        verticalTablet: 20,
        verticalDesktop: 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            child: Text(
              value,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: AppColors.primaryBlue,
                fontSize: r.sp(26, tablet: 30, desktop: 32),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          r.gapH(6),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: r.sp(12, tablet: 13, desktop: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _ComplianceBar extends StatelessWidget {
  final double pct;
  final Responsive r;

  const _ComplianceBar({required this.pct, required this.r});

  @override
  Widget build(BuildContext context) {
    final color = pct >= 70
        ? AppColors.mintGreen
        : pct >= 40
        ? AppColors.warmYellow
        : AppColors.softCoral;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Home Plan Compliance',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontSize: r.sp(18, tablet: 20, desktop: 22),
          ),
        ),
        r.gapH(12, tablet: 16, desktop: 16),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: (pct / 100).clamp(0.0, 1.0),
                  minHeight: r.h(12, tablet: 14, desktop: 14),
                  backgroundColor: AppColors.divider,
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
            ),
            r.gapW(12, tablet: 16, desktop: 16),
            SizedBox(
              width: r.w(46, tablet: 50, desktop: 50),
              child: Text(
                '${pct.round()}%',
                textAlign: TextAlign.right,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: r.sp(13, tablet: 14, desktop: 14),
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
