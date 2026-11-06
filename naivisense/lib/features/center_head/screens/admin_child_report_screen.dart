import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/data/models/alert.dart';
import 'package:naivisense/features/center_head/widgets/active_plan_section.dart';
import 'package:naivisense/features/center_head/widgets/alerts_section.dart';
import 'package:naivisense/features/center_head/widgets/assessment_section.dart';
import 'package:naivisense/features/center_head/widgets/diet_plan_section.dart';
import 'package:naivisense/features/center_head/widgets/next_session_card.dart';
import 'package:naivisense/features/center_head/widgets/progress_charts_section.dart';
import 'package:naivisense/features/center_head/widgets/quick_stats_section.dart';
import 'package:naivisense/features/center_head/widgets/scheduled_sessions_section.dart';
import 'package:naivisense/features/center_head/widgets/session_history_section.dart';
import 'package:naivisense/features/center_head/widgets/staff_section.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/naivi_refresh_indicator.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/child.dart';
import '../../../data/models/session.dart';
import '../../../features/assessments/providers/assessment_provider.dart';
import '../providers/center_head_provider.dart';
import 'package:naivisense/features/parent/screens/chatbot_screen.dart';

String _shortIdOrFallback(String id, String fallback) {
  if (id.isEmpty) return fallback;
  return id.length <= 8 ? id : id.substring(0, 8);
}

const _tabs = [
  Tab(text: 'Overview', icon: Icon(Icons.dashboard_outlined)),
  Tab(text: 'Progress', icon: Icon(Icons.show_chart_outlined)),
  Tab(text: 'Plans', icon: Icon(Icons.assignment_outlined)),
  Tab(text: 'History & Alerts', icon: Icon(Icons.history)),
];

// Text-only mirror of `_tabs` (same 4 tabs, same order) for the mobile
// hero's tab row, which is fused into the gradient at a fixed 46px height
// — matching the real design reference's plain-text tab row (no room for
// an icon at that height). "History & Alerts" is shortened to "History"
// here specifically so all 4 labels fit an equal-width, non-scrollable
// row at 390px with no overflow — tablet keeps `_tabs`' full label and
// icons, unchanged.
const _mobileTabs = [
  Tab(text: 'Overview'),
  Tab(text: 'Progress'),
  Tab(text: 'Plans'),
  Tab(text: 'History'),
];

/// Restyled to match `TherapistChildProfileScreen`/`ChildDetailScreen`
/// (Parent)'s shape: a `DefaultTabController`-driven tab set — the same
/// `ChildHeroAppBar` + a pinned `TabBar` via `NestedScrollView` on
/// mobile/tablet, a persistent identity+tab rail on desktop — instead of
/// the previous flat 2-column/adaptive-pair/stacked layouts. The 9 real
/// sections this screen already had are unchanged, just regrouped into 4
/// tabs (Overview/Progress/Plans/History & Alerts) instead of always
/// rendered together. `DiagnosisSection` is dropped: `ChildHeroAppBar`'s
/// floating card (mobile/tablet) and `_DesktopChildRail` (desktop) both
/// already show severity + diagnosis pills, so the standalone card would
/// only repeat it.
class AdminChildReportScreen extends ConsumerWidget {
  final ChildModel child;

  const AdminChildReportScreen({super.key, required this.child});

  Future<void> _refreshAll(WidgetRef ref) async {
    ref.invalidate(adminChildSessionsProvider(child.id));
    ref.invalidate(adminChildPlanProvider(child.id));
    ref.invalidate(adminChildDietPlanProvider(child.id));
    ref.invalidate(adminChildAlertsProvider(child.id));
    ref.invalidate(childAssessmentsProvider(child.id));
    await Future.wait(
      [
        ref.read(adminChildSessionsProvider(child.id).future),
        ref.read(adminChildPlanProvider(child.id).future),
        ref.read(adminChildDietPlanProvider(child.id).future),
        ref.read(adminChildAlertsProvider(child.id).future),
        ref.read(childAssessmentsProvider(child.id).future),
      ].map(
        (read) =>
            read.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    final sessions = ref.watch(adminChildSessionsProvider(child.id));
    final plan = ref.watch(adminChildPlanProvider(child.id));
    final dietPlan = ref.watch(adminChildDietPlanProvider(child.id));
    final alerts = ref.watch(adminChildAlertsProvider(child.id));
    final assessments = ref.watch(childAssessmentsProvider(child.id));

    // Built once here and handed to whichever breakpoint layout applies —
    // every section widget's own public API (AsyncValue props) is
    // unchanged from before this task; only how they're arranged differs.
    final nextSession = NextSessionCard(child: child, sessions: sessions);
    final quickStats = QuickStatsSection(sessions: sessions, alerts: alerts);
    final staff = StaffSection(
      child: child,
      sessions: sessions,
      shortIdOrFallback: _shortIdOrFallback,
    );
    final scheduledSessions = ScheduledSessionsSection(child: child);
    final assessmentSection = AssessmentSection(
      child: child,
      assessments: assessments,
    );
    final progressCharts = ProgressChartsSection(sessions: sessions);
    final activePlan = ActivePlanSection(plan: plan, child: child);
    final dietPlanSection = DietPlanSection(plan: dietPlan, child: child);
    final sessionHistory = SessionHistorySection(
      child: child,
      sessions: sessions,
    );
    final alertsSection = AlertsSection(alerts: alerts);

    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  ChatbotScreen(initialChild: child, clinical: true),
            ),
          ),
          icon: const Icon(Icons.auto_awesome),
          label: const Text('Child AI chat'),
        ),
        backgroundColor: AppColors.background,
        // Tablet now shares desktop's persistent left rail + vertical tab
        // list instead of the top gradient header + top tab bar — only
        // mobile still uses the collapsing top header (`!r.isMobile`, not
        // `r.isDesktop`). The rail/tab-rail widgets below already scale
        // their own text/spacing off `Responsive`'s tablet-vs-desktop
        // values, so this is purely a "which structural shell" choice.
        body: !r.isMobile
            ? SafeArea(
                child: _buildDesktopLayout(
                  ref,
                  r,
                  sessions: sessions,
                  alertsData: alerts,
                  staff: staff,
                  scheduledSessions: scheduledSessions,
                  assessments: assessmentSection,
                  progressCharts: progressCharts,
                  activePlan: activePlan,
                  dietPlan: dietPlanSection,
                  sessionHistory: sessionHistory,
                  alerts: alertsSection,
                ),
              )
            : _buildCompactLayout(
                ref,
                r,
                nextSession: nextSession,
                quickStats: quickStats,
                staff: staff,
                scheduledSessions: scheduledSessions,
                assessments: assessmentSection,
                progressCharts: progressCharts,
                activePlan: activePlan,
                dietPlan: dietPlanSection,
                sessionHistory: sessionHistory,
                alerts: alertsSection,
              ),
      ),
    );
  }

  /// Mobile keeps the child identity and tabs above one scrollable per tab.
  /// Wider screens use the persistent rail in `_buildDesktopLayout`.
  Widget _buildCompactLayout(
    WidgetRef ref,
    Responsive r, {
    required Widget nextSession,
    required Widget quickStats,
    required Widget staff,
    required Widget scheduledSessions,
    required Widget assessments,
    required Widget progressCharts,
    required Widget activePlan,
    required Widget dietPlan,
    required Widget sessionHistory,
    required Widget alerts,
  }) {
    // Pull-to-refresh — one `RefreshIndicator` per tab, wrapping each
    // tab's own scrollable directly, not the whole `NestedScrollView`.
    // A single `RefreshIndicator` around the `NestedScrollView` looks
    // right but never actually fires: the header's own scroll
    // coordination absorbs the initial downward drag before it reaches
    // the inner body, so the gesture silently did nothing — which is
    // exactly "refresh is not there".
    Widget refreshableTab(Widget child) {
      return NaiviRefreshIndicator(
        notificationPredicate: (notification) =>
            notification.metrics.axis == Axis.vertical,
        onRefresh: () async => _refreshAll(ref),
        child: _tabPadding(r, child),
      );
    }

    return Column(
      children: [
        Container(
          key: const Key('heroGradientClip'),
          decoration: const BoxDecoration(
            gradient: AppColors.centerHeadGradient,
          ),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      const BackButton(color: Colors.white),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              child.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 20,
                              ),
                            ),
                            Text(
                              '${child.ageYears} years · ${toTitleCase(child.severity)}',
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const TabBar(
                  tabs: _mobileTabs,
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white70,
                  indicatorColor: Colors.white,
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: TabBarView(
            children: [
              refreshableTab(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    nextSession,
                    r.gapH(24),
                    quickStats,
                    r.gapH(24),
                    staff,
                    r.gapH(24),
                    scheduledSessions,
                  ],
                ),
              ),
              refreshableTab(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [assessments, r.gapH(24), progressCharts],
                ),
              ),
              refreshableTab(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [activePlan, r.gapH(24), dietPlan],
                ),
              ),
              refreshableTab(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [sessionHistory, r.gapH(24), alerts],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Desktop: a persistent left pane holding identity, compact stats, and
  /// Next Session (the Session Snapshot "sticky summary" idea — the info
  /// that lives inline in the tab body on mobile/tablet, since there's no
  /// rail there) plus a vertical tab rail; a right pane with the active
  /// tab's content. Overview's own tab body only needs Care Team and
  /// Scheduled Sessions here —
  /// stats and Next Session already live in the rail, not repeated.
  Widget _buildDesktopLayout(
    WidgetRef ref,
    Responsive r, {
    required AsyncValue<List<SessionModel>> sessions,
    required AsyncValue<List<AlertModel>> alertsData,
    required Widget staff,
    required Widget scheduledSessions,
    required Widget assessments,
    required Widget progressCharts,
    required Widget activePlan,
    required Widget dietPlan,
    required Widget sessionHistory,
    required Widget alerts,
  }) {
    // Approved "Rich Rail" redesign: a real width rule — 22% of the
    // screen, capped at 320px so it doesn't keep growing on an
    // ultra-wide monitor — instead of a fixed 280px. 280px fixed was
    // already over a 25%-of-screen budget at tablet width (36.5% of
    // 768px) and right at the boundary line (768–1024px); 22% stays
    // comfortably under 25% at any width this layout applies to
    // (`!r.isMobile`, i.e. tablet included, per the earlier "tablet
    // shares desktop's rail" change), with no minimum floor — a floor
    // would risk exceeding 25% again at the smallest tablet widths,
    // which the content below degrades into gracefully (ellipsis/wrap)
    // rather than needing.
    final railWidth = (r.screenWidth * 0.22).clamp(0, 320).toDouble();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          key: const Key('desktopRailWidth'),
          width: railWidth,
          child: _DesktopChildRail(
            child: child,
            sessions: sessions,
            alerts: alertsData,
            onRefresh: () => _refreshAll(ref),
          ),
        ),
        Expanded(
          child: ColoredBox(
            color: AppColors.background,
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: TabBarView(
                children: [
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [staff, r.gapH(24), scheduledSessions],
                    ),
                  ),
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [assessments, r.gapH(24), progressCharts],
                    ),
                  ),
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [activePlan, r.gapH(24), dietPlan],
                    ),
                  ),
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [sessionHistory, r.gapH(24), alerts],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tabPadding(Responsive r, Widget child) {
    return SingleChildScrollView(
      // Without this, a tab whose content is shorter than the screen
      // (Plans, Progress) has nothing to overscroll — and with no
      // overscroll, the `RefreshIndicator` wrapping this whole
      // `NestedScrollView` in `_buildCompactLayout` never sees a pull
      // gesture to trigger on. This is what made pull-to-refresh appear
      // completely missing on mobile/tablet.
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.symmetric(
        horizontal: r.horizontalPadding,
        vertical: r.verticalPadding,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: r.isTablet ? double.infinity : r.maxWidth,
          ),
          child: Align(alignment: Alignment.topLeft, child: child),
        ),
      ),
    );
  }
}

class _DesktopChildRail extends StatelessWidget {
  final ChildModel child;
  final AsyncValue<List<SessionModel>> sessions;
  final AsyncValue<List<AlertModel>> alerts;
  final VoidCallback onRefresh;

  const _DesktopChildRail({
    required this.child,
    required this.sessions,
    required this.alerts,
    required this.onRefresh,
  });

  // Same resolution `SessionHistorySection`/`NextSessionCard` already use
  // — `SessionModel` only carries `therapistId`, so the name comes from
  // the already-loaded `child.therapists` list, not a new lookup.
  String _railTherapistName(String therapistId) {
    if (therapistId.isEmpty) return 'Not assigned';
    for (final t in child.therapists) {
      if (t.therapistId == therapistId) {
        if (t.therapistName != null && t.therapistName!.isNotEmpty)
          return t.therapistName!;
        break;
      }
    }
    return therapistId.length <= 8 ? therapistId : therapistId.substring(0, 8);
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    // Same numbers `QuickStatsSection` computes for mobile/tablet, and
    // the same `nextUpcomingSession` this screen's Overview tab already
    // uses — the rail is the Session Snapshot "sticky summary" for
    // desktop, not a second source of truth.
    final totalSessions = sessions.valueOrNull?.length ?? 0;
    final completedSessions =
        sessions.valueOrNull?.where((s) => s.status == 'completed').length ?? 0;
    final openAlerts =
        alerts.valueOrNull?.where((a) => a.status == 'open').length ?? 0;
    final next = nextUpcomingSession(sessions.valueOrNull);

    final (severityLabel, severityColor) = switch (child.severity) {
      'mild' => ('Mild', AppColors.mintGreen),
      'moderate' => ('Moderate', AppColors.warmYellow),
      'severe' => ('Severe', AppColors.softCoral),
      _ => ('Unknown', Colors.grey),
    };

    return Container(
      decoration: const BoxDecoration(gradient: AppColors.centerHeadGradient),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      // Scrollable on its own, independent of the content pane beside it —
      // now that tablet shares this rail too (narrower/shorter viewports
      // than desktop), the identity block + stats + Next Session + the
      // 4-item tab list can genuinely exceed the available height (a long
      // name wrapping, several diagnosis chips, no upcoming session
      // empty-state text all add up) and this `Column` had nothing to do
      // about it but overflow. `Spacer()` is gone with it — it only made
      // sense when the column's height was bounded by its parent; here it
      // would just error/collapse against a scrollable's unbounded height.
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Compact, fixed-footprint icon buttons — the default `BackButton`
            // and `IconButton` 48x48 tap targets (96px together) don't fit
            // the 25%-capped rail's content width at the narrowest supported
            // tablet size (600px screen → ~84px of content here), which is
            // exactly what caused this row to overflow. Shrinking the tap
            // targets (not the rail's percentage budget) is the fix.
            Row(
              children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh, color: Colors.white),
                  onPressed: onRefresh,
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),

            r.gapH(16),

            // Approved "Rich Rail" redesign: avatar sits beside the name/age
            // now, not stacked above it — the "Admin View" badge is gone
            // (it never earned its place, and removing it gives this row
            // room), and this is the same avatar-beside-identity grouping
            // the mobile header already settled on.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 27,
                  backgroundColor: Colors.white.withValues(alpha: .22),
                  child: Text(
                    child.name.isNotEmpty ? child.name[0].toUpperCase() : '?',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                r.gapW(10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        toTitleCase(child.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${child.ageYears} years',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .85),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            r.gapH(12),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: severityColor.withValues(alpha: .22),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    severityLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                ...child.diagnosis.map(
                  (d) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Text(
                      d,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),

            r.gapH(20),

            // Session Snapshot: the rail is desktop's "sticky summary" —
            // same 3 of the 4 Overview numbers (Team is already visible via
            // this screen's own tab rail below) plus Next Session, both
            // already computed above from data this screen already fetches.
            Row(
              children: [
                Expanded(
                  child: _RailStat(value: '$totalSessions', label: 'Sessions'),
                ),
                r.gapW(8),
                Expanded(
                  child: _RailStat(value: '$completedSessions', label: 'Done'),
                ),
                r.gapW(8),
                Expanded(
                  child: _RailStat(value: '$openAlerts', label: 'Alerts'),
                ),
              ],
            ),

            r.gapH(12),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: next == null
                  ? Text(
                      'No upcoming session scheduled',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .85),
                        fontSize: 11.5,
                        fontStyle: FontStyle.italic,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'NEXT SESSION',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .75),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: .4,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          next.typeLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${AppDateUtils.formatDate(next.scheduledAt)} · ${AppDateUtils.formatTime(next.scheduledAt)}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .85),
                            fontSize: 11,
                          ),
                        ),
                        // Duration + mode — the rail's own Next Session card
                        // previously left these out even though the fuller
                        // Overview-tab version already showed them; same
                        // real `SessionModel` fields either way.
                        Text(
                          '${next.durationMin} min · ${next.mode == 'online' ? 'Online' : 'Offline'}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .85),
                            fontSize: 11,
                          ),
                        ),
                        Text(
                          _railTherapistName(next.therapistId),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .85),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
            ),

            r.gapH(16),

            const _DesktopTabRail(),

            r.gapH(16),
          ],
        ),
      ),
    );
  }
}

class _DesktopTabRail extends StatelessWidget {
  const _DesktopTabRail();

  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < _tabs.length; i++)
              _RailItem(
                tab: _tabs[i],
                selected: controller.index == i,
                onTap: () => controller.animateTo(i),
              ),
          ],
        );
      },
    );
  }
}

/// One compact on-gradient stat tile for the desktop rail's Session
/// Snapshot summary — visually distinct from `QuickStatsSection`'s own
/// tiles (that widget is designed for a white/bordered surface, not a
/// translucent-on-purple one) but the same numbers.
class _RailStat extends StatelessWidget {
  final String value;
  final String label;

  const _RailStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: Colors.white.withValues(alpha: .8),
              fontSize: 6.5,
              fontWeight: FontWeight.w700,
              letterSpacing: .3,
            ),
          ),
        ],
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  final Tab tab;
  final bool selected;
  final VoidCallback onTap;

  const _RailItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white.withValues(alpha: .18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            IconTheme(
              data: const IconThemeData(color: Colors.white, size: 18),
              child: tab.icon!,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tab.text!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
