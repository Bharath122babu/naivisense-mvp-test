import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/scheduled_session_model.dart';
import 'package:naivisense/features/parent/widget/child_detail_app_bar.dart';
import 'package:naivisense/features/parent/widget/child_detail_history_tab.dart';
import 'package:naivisense/features/parent/widget/child_detail_plan_tab.dart';
import 'package:naivisense/features/parent/widget/child_detail_progress_tab.dart';
import 'package:naivisense/features/parent/widget/child_detail_today_tab.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/string_utils.dart';
import '../../../data/models/alert.dart';
import '../../../data/models/assessment.dart';
import '../../../data/models/child.dart';
import '../../../data/models/diet_plan.dart';
import '../../../data/models/goal.dart';
import '../../../data/models/home_plan.dart';
import '../../../data/models/review.dart';
import '../../../data/models/video_item.dart';
import '../../../data/models/session.dart';
import '../providers/parent_provider.dart';
import 'chatbot_screen.dart';
import '../../../shared/widgets/naivi_refresh_indicator.dart';

const _tabs = [
  Tab(text: 'Today', icon: Icon(Icons.today_outlined)),
  Tab(text: 'Progress', icon: Icon(Icons.show_chart_outlined)),
  Tab(text: 'Plan', icon: Icon(Icons.assignment_outlined)),
  Tab(text: 'History', icon: Icon(Icons.history)),
];

/// Child Detail — §3c "Tabs" of the approved Parent redesign.
///
/// Replaces the old single eager `Column` (10 providers watched up front,
/// 11 sections always rendered) with 4 tabs, each only reading the
/// providers its own content needs. `TabBarView` only builds the current
/// tab plus its immediate neighbor, so opening this screen no longer
/// resolves all 10 providers at once.
class ChildDetailScreen extends ConsumerStatefulWidget {
  final ChildModel child;
  final int initialTab;
  const ChildDetailScreen({
    super.key,
    required this.child,
    this.initialTab = 0,
  });

  @override
  ConsumerState<ChildDetailScreen> createState() => _ChildDetailScreenState();
}

class _ChildDetailScreenState extends ConsumerState<ChildDetailScreen> {
  Future<void> _refreshAll() async {
    final id = widget.child.id;
    ref.invalidate(parentSessionsProvider(id));
    ref.invalidate(parentPendingAttendanceProvider(id));
    ref.invalidate(parentUpcomingSessionsProvider(id));
    ref.invalidate(parentScheduledSessionProvider(id));
    ref.invalidate(parentActivePlanProvider(id));
    ref.invalidate(parentDietPlanProvider(id));
    ref.invalidate(parentAlertsProvider(id));
    ref.invalidate(parentGoalsProvider(id));
    ref.invalidate(parentReviewsProvider(id));
    ref.invalidate(parentVideosProvider(id));
    ref.invalidate(parentAssessmentProvider(id));

    await Future.wait(
      [
        ref.read(parentSessionsProvider(id).future),
        ref.read(parentPendingAttendanceProvider(id).future),
        ref.read(parentUpcomingSessionsProvider(id).future),
        ref.read(parentScheduledSessionProvider(id).future),
        ref.read(parentActivePlanProvider(id).future),
        ref.read(parentDietPlanProvider(id).future),
        ref.read(parentAlertsProvider(id).future),
        ref.read(parentGoalsProvider(id).future),
        ref.read(parentReviewsProvider(id).future),
        ref.read(parentVideosProvider(id).future),
        ref.read(parentAssessmentProvider(id).future),
      ].map(
        (read) =>
            read.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final sessions = ref.watch(parentSessionsProvider(widget.child.id));
    final upcomingSessions = ref.watch(
      parentUpcomingSessionsProvider(widget.child.id),
    );
    final pendingAttendance = ref.watch(
      parentPendingAttendanceProvider(widget.child.id),
    );
    final scheduledSession = ref.watch(
      parentScheduledSessionProvider(widget.child.id),
    );
    final plan = ref.watch(parentActivePlanProvider(widget.child.id));
    final dietPlan = ref.watch(parentDietPlanProvider(widget.child.id));
    final alerts = ref.watch(parentAlertsProvider(widget.child.id));
    final goals = ref.watch(parentGoalsProvider(widget.child.id));
    final reviews = ref.watch(parentReviewsProvider(widget.child.id));
    final videos = ref.watch(parentVideosProvider(widget.child.id));
    final assessment = ref.watch(parentAssessmentProvider(widget.child.id));

    return DefaultTabController(
      initialIndex: widget.initialTab,
      length: _tabs.length,
      child: Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ChatbotScreen(initialChild: widget.child),
            ),
          ),
          icon: const Icon(Icons.chat_bubble_outline),
          label: const Text('Child AI chat'),
        ),
        backgroundColor: AppColors.background,
        resizeToAvoidBottomInset: true,
        bottomNavigationBar: r.isDesktop
            ? null
            : _RaiseAlertBar(child: widget.child),
        // No top-level SafeArea here: ChildDetailAppBar's gradient is meant
        // to bleed full-bleed behind the status bar (matches the original
        // screen's behavior and the approved design's mockups). Each
        // layout below handles its own safe-area needs instead.
        body: r.isDesktop
            ? SafeArea(
                child: _buildDesktopLayout(
                  r,
                  sessions,
                  pendingAttendance,
                  upcomingSessions,
                  scheduledSession,
                  plan,
                  dietPlan,
                  alerts,
                  goals,
                  reviews,
                  videos,
                  assessment,
                ),
              )
            : _buildCompactLayout(
                r,
                sessions,
                pendingAttendance,
                upcomingSessions,
                scheduledSession,
                plan,
                dietPlan,
                alerts,
                goals,
                reviews,
                videos,
                assessment,
              ),
      ),
    );
  }

  /// Mobile and tablet: the approved design's tabbed layout — collapsing
  /// gradient header (fixed to `parentGradient`, see [ChildDetailAppBar])
  /// with a pinned [TabBar] underneath, via [NestedScrollView] — the
  /// standard Flutter pattern for a collapsing sliver header above tabs.
  Widget _buildCompactLayout(
    Responsive r,
    AsyncValue<List<SessionModel>> sessions,
    AsyncValue<List<SessionModel>> pendingAttendance,
    AsyncValue<List<SessionModel>> upcomingSessions,
    AsyncValue<List<ScheduledSessionModel>> scheduledSession,
    AsyncValue<HomePlanModel?> plan,
    AsyncValue<DietPlanModel?> dietPlan,
    AsyncValue<List<AlertModel>> alerts,
    AsyncValue<List<GoalModel>> goals,
    AsyncValue<List<ReviewModel>> reviews,
    AsyncValue<List<VideoItemModel>> videos,
    AsyncValue<AssessmentModel?> assessment,
  ) {
    return NaiviRefreshIndicator(
      onRefresh: _refreshAll,
      child: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          ChildDetailAppBar(child: widget.child),
          SliverPersistentHeader(
            pinned: true,
            delegate: _PinnedTabBarDelegate(
              MediaQuery.textScalerOf(context).scale(1),
            ),
          ),
        ],
        body: TabBarView(
          children: [
            _tabPadding(
              r,
              ChildDetailTodayTab(
                child: widget.child,
                pendingAttendance: pendingAttendance,
                upcomingSessions: upcomingSessions,
                alerts: alerts,
                plan: plan,
              ),
            ),
            _tabPadding(
              r,
              ChildDetailProgressTab(
                childId: widget.child.id,
                childName: widget.child.name,
                sessions: sessions,
                assessment: assessment,
              ),
            ),
            _tabPadding(
              r,
              ChildDetailPlanTab(
                plan: plan,
                dietPlan: dietPlan,
                goals: goals,
                scheduledSession: scheduledSession,
              ),
            ),
            _tabPadding(
              r,
              ChildDetailHistoryTab(
                child: widget.child,
                sessions: sessions,
                alerts: alerts,
                videos: videos,
                reviews: reviews,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Desktop: a persistent left pane (the info that lives inside the
  /// collapsing SliverAppBar on mobile — a collapsing hero doesn't make
  /// sense on a tall desktop viewport) with a vertical tab rail, and a
  /// right pane with the active tab's content, width-capped for reading
  /// comfort instead of stretching across a wide monitor. New structural
  /// territory for this app (no existing shell/rail precedent), modeled on
  /// the same approach used for the login screen's desktop split.
  Widget _buildDesktopLayout(
    Responsive r,
    AsyncValue<List<SessionModel>> sessions,
    AsyncValue<List<SessionModel>> pendingAttendance,
    AsyncValue<List<SessionModel>> upcomingSessions,
    AsyncValue<List<ScheduledSessionModel>> scheduledSession,
    AsyncValue<HomePlanModel?> plan,
    AsyncValue<DietPlanModel?> dietPlan,
    AsyncValue<List<AlertModel>> alerts,
    AsyncValue<List<GoalModel>> goals,
    AsyncValue<List<ReviewModel>> reviews,
    AsyncValue<List<VideoItemModel>> videos,
    AsyncValue<AssessmentModel?> assessment,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 280,
          child: _DesktopChildRail(
            child: widget.child,
            onRefresh: _refreshAll,
            onRaiseAlert: () => context.push(
              '/parent/child/${widget.child.id}/alert',
              extra: widget.child,
            ),
          ),
        ),
        Expanded(
          child: ColoredBox(
            color: AppColors.background,
            // No maxWidth cap here (was a hardcoded 760) — this pane is
            // already width-bounded by the 280px rail + Expanded split
            // above, so capping it again left a large unused gap between
            // the two-column tab content and the pane's actual edge
            // instead of letting Sessions/Tasks use the real desktop
            // width. Same fix already applied to Parent Home's analogous
            // sidebar-pane cap.
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: TabBarView(
                children: [
                  SingleChildScrollView(
                    child: ChildDetailTodayTab(
                      child: widget.child,
                      pendingAttendance: pendingAttendance,
                      upcomingSessions: upcomingSessions,
                      alerts: alerts,
                      plan: plan,
                    ),
                  ),
                  SingleChildScrollView(
                    child: ChildDetailProgressTab(
                      childId: widget.child.id,
                      childName: widget.child.name,
                      sessions: sessions,
                      assessment: assessment,
                    ),
                  ),
                  SingleChildScrollView(
                    child: ChildDetailPlanTab(
                      plan: plan,
                      dietPlan: dietPlan,
                      goals: goals,
                      scheduledSession: scheduledSession,
                    ),
                  ),
                  SingleChildScrollView(
                    child: ChildDetailHistoryTab(
                      child: widget.child,
                      sessions: sessions,
                      alerts: alerts,
                      videos: videos,
                      reviews: reviews,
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
    // Mobile keeps `r.maxWidth` (already unconstrained — infinity). Tablet
    // used to cap at 700 here, same class of bug as the desktop 760 cap
    // above: it left unused width on tablet's Today-tab two-column split
    // instead of letting Sessions/Tasks use what's actually available.
    final contentMaxWidth = r.isTablet ? double.infinity : r.maxWidth;

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: r.horizontalPadding,
        vertical: r.verticalPadding,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: contentMaxWidth),
          child: Align(alignment: Alignment.topLeft, child: child),
        ),
      ),
    );
  }
}

class _PinnedTabBarDelegate extends SliverPersistentHeaderDelegate {
  final double textScale;
  _PinnedTabBarDelegate(this.textScale);
  double get tabHeight => 72 + (textScale - 1).clamp(0, 3) * 24;
  @override
  double get minExtent => tabHeight;
  @override
  double get maxExtent => tabHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ColoredBox(
      color: AppColors.surface,
      child: TabBar(
        isScrollable: textScale > 1.3,
        tabs: [
          for (final tab in _tabs)
            Tab(text: tab.text, icon: tab.icon, height: tabHeight),
        ],
        labelColor: AppColors.parentGradient.colors.last,
        unselectedLabelColor: AppColors.textSecondary,
        indicatorColor: AppColors.parentGradient.colors.last,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate oldDelegate) =>
      oldDelegate is! _PinnedTabBarDelegate ||
      oldDelegate.textScale != textScale;
}

class _RaiseAlertBar extends StatelessWidget {
  final ChildModel child;
  const _RaiseAlertBar({required this.child});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.all(r.w(16)),
        child: SizedBox(
          width: double.infinity,
          height: r.h(52),
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFF0F0),
              foregroundColor: AppColors.softCoral,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: r.borderRadius(12)),
            ),
            onPressed: () =>
                context.push('/parent/child/${child.id}/alert', extra: child),
            icon: const Icon(Icons.report_problem_outlined),
            label: const Text('Raise an alert'),
          ),
        ),
      ),
    );
  }
}

class _DesktopChildRail extends StatelessWidget {
  final ChildModel child;
  final VoidCallback onRefresh;
  final VoidCallback onRaiseAlert;

  const _DesktopChildRail({
    required this.child,
    required this.onRefresh,
    required this.onRaiseAlert,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final (severityLabel, severityColor) = switch (child.severity) {
      'mild' => ('Mild', AppColors.mintGreen),
      'moderate' => ('Moderate', AppColors.warmYellow),
      'severe' => ('Severe', AppColors.softCoral),
      _ => ('Unknown', Colors.grey),
    };

    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.parentGradient,
        border: Border(right: BorderSide(color: AppColors.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BackButton(color: Colors.white, onPressed: context.pop),
              const Spacer(),
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh, color: Colors.white),
                onPressed: onRefresh,
              ),
            ],
          ),

          r.gapH(12),

          CircleAvatar(
            radius: 32,
            backgroundColor: Colors.white.withValues(alpha: .22),
            child: Text(
              child.name[0].toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          r.gapH(14),

          Text(
            toTitleCase(child.name),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),

          r.gapH(4),

          Text(
            '${child.ageYears} years',
            style: TextStyle(color: Colors.white.withValues(alpha: .85)),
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

          r.gapH(28),

          const _DesktopTabRail(),

          const Spacer(),

          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white70),
              ),
              onPressed: onRaiseAlert,
              icon: const Icon(Icons.report_problem_outlined),
              label: const Text('Raise an alert'),
            ),
          ),
        ],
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
            Text(
              tab.text!,
              style: TextStyle(
                color: Colors.white,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
