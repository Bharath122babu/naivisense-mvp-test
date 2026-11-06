import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/features/assessments/providers/assessment_provider.dart';
import 'package:naivisense/features/therapist/widgets/child/child_profile_app_bar.dart';
import 'package:naivisense/features/therapist/widgets/child/tabs/therapist_history_tab.dart';
import 'package:naivisense/features/therapist/widgets/child/tabs/therapist_plan_tab.dart';
import 'package:naivisense/features/therapist/widgets/child/tabs/therapist_progress_tab.dart';
import 'package:naivisense/features/therapist/widgets/child/tabs/therapist_today_tab.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/ai_draft.dart';
import '../../../data/models/child.dart';
import '../../../data/models/diet_plan.dart';
import '../../../data/models/goal.dart';
import '../../../data/models/home_plan.dart';
import '../../../data/models/review.dart';
import '../../../data/models/session.dart';
import '../../../data/models/video_item.dart';
import '../providers/therapist_provider.dart';

const _tabs = [
  Tab(text: 'Today', icon: Icon(Icons.today_outlined)),
  Tab(text: 'Progress', icon: Icon(Icons.show_chart_outlined)),
  Tab(text: 'Plan', icon: Icon(Icons.assignment_outlined)),
  Tab(text: 'History', icon: Icon(Icons.history)),
];

/// Restyled to match `ChildDetailScreen` (Parent)'s shape: a
/// `DefaultTabController`-driven Today/Progress/Plan/History tab set —
/// `ChildProfileAppBar` + a pinned `TabBar` via `NestedScrollView` on
/// mobile/tablet, a persistent icon+info rail on desktop — instead of one
/// long stacked scroll. Every Therapist-specific provider/action this
/// screen already had (10 `AsyncValue`/state watches, the refresh-all
/// `RefreshIndicator`) is unchanged, just threaded into 4 tab widgets
/// instead of one flat `_buildContent`.
class TherapistChildProfileScreen extends ConsumerWidget {
  final ChildModel child;

  const TherapistChildProfileScreen({super.key, required this.child});

  Future<void> _refreshAll(WidgetRef ref) async {
    ref.invalidate(therapistChildSessionsProvider(child.id));
    ref.invalidate(therapistChildNextSessionProvider(child.id));
    ref.invalidate(therapistChildPlanProvider(child.id));
    ref.invalidate(therapistChildDietPlanProvider(child.id));
    ref.invalidate(childAssessmentsProvider(child.id));
    ref.invalidate(therapistChildGoalsProvider(child.id));
    ref.invalidate(therapistChildReviewsProvider(child.id));
    ref.invalidate(therapistChildVideosProvider(child.id));
    ref.invalidate(therapistAiDraftsProvider(child.id));
    ref.invalidate(therapistSessionNotesProvider);

    await Future.wait(
      [
        ref.read(therapistChildSessionsProvider(child.id).future),
        ref.read(therapistChildNextSessionProvider(child.id).future),
        ref.read(therapistChildPlanProvider(child.id).future),
        ref.read(therapistChildDietPlanProvider(child.id).future),
        ref.read(childAssessmentsProvider(child.id).future),
        ref.read(therapistChildGoalsProvider(child.id).future),
        ref.read(therapistChildReviewsProvider(child.id).future),
        ref.read(therapistChildVideosProvider(child.id).future),
        ref.read(therapistAiDraftsProvider(child.id).future),
        ref.read(therapistSessionNotesProvider.future),
      ].map(
        (read) =>
            read.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    final sessions = ref.watch(therapistChildSessionsProvider(child.id));
    final nextSession = ref.watch(therapistChildNextSessionProvider(child.id));
    final activeHomePlan = ref.watch(therapistChildPlanProvider(child.id));
    final approvedDietPlan = ref.watch(
      therapistChildDietPlanProvider(child.id),
    );
    final homePlanDraftState = ref.watch(homePlanProvider);
    final dietPlanDraftState = ref.watch(dietPlanProvider);
    final assessments = ref.watch(childAssessmentsProvider(child.id));
    final goals = ref.watch(therapistChildGoalsProvider(child.id));
    final reviews = ref.watch(therapistChildReviewsProvider(child.id));
    final videos = ref.watch(therapistChildVideosProvider(child.id));
    final aiDrafts = ref.watch(therapistAiDraftsProvider(child.id));

    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        backgroundColor: AppColors.background,
        resizeToAvoidBottomInset: true,
        body: r.isDesktop
            ? SafeArea(
                child: _buildDesktopLayout(
                  context,
                  ref,
                  r,
                  sessions,
                  nextSession,
                  activeHomePlan,
                  homePlanDraftState,
                  approvedDietPlan,
                  dietPlanDraftState,
                  assessments,
                  goals,
                  reviews,
                  videos,
                  aiDrafts,
                ),
              )
            : _buildCompactLayout(
                ref,
                r,
                sessions,
                nextSession,
                activeHomePlan,
                homePlanDraftState,
                approvedDietPlan,
                dietPlanDraftState,
                assessments,
                goals,
                reviews,
                videos,
                aiDrafts,
              ),
      ),
    );
  }

  Widget _buildCompactLayout(
    WidgetRef ref,
    Responsive r,
    AsyncValue<List<SessionModel>> sessions,
    AsyncValue<SessionModel?> nextSession,
    AsyncValue<HomePlanModel?> activeHomePlan,
    HomePlanState homePlanDraftState,
    AsyncValue<DietPlanModel?> approvedDietPlan,
    DietPlanState dietPlanDraftState,
    AsyncValue<dynamic> assessments,
    AsyncValue<List<GoalModel>> goals,
    AsyncValue<List<ReviewModel>> reviews,
    AsyncValue<List<VideoItemModel>> videos,
    AsyncValue<List<AiDraftModel>> aiDrafts,
  ) {
    return NaiviRefreshIndicator(
      onRefresh: () => _refreshAll(ref),
      child: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          ChildProfileAppBar(child: child),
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
              TherapistTodayTab(
                child: child,
                sessions: sessions,
                nextSession: nextSession,
              ),
            ),
            _tabPadding(
              r,
              TherapistProgressTab(
                child: child,
                assessments: assessments,
                sessions: sessions,
              ),
            ),
            _tabPadding(
              r,
              TherapistPlanTab(
                child: child,
                activeHomePlan: activeHomePlan,
                homePlanDraftState: homePlanDraftState,
                approvedDietPlan: approvedDietPlan,
                dietPlanDraftState: dietPlanDraftState,
                goals: goals,
                aiDrafts: aiDrafts,
              ),
            ),
            _tabPadding(
              r,
              TherapistHistoryTab(
                child: child,
                sessions: sessions,
                reviews: reviews,
                videos: videos,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopLayout(
    BuildContext context,
    WidgetRef ref,
    Responsive r,
    AsyncValue<List<SessionModel>> sessions,
    AsyncValue<SessionModel?> nextSession,
    AsyncValue<HomePlanModel?> activeHomePlan,
    HomePlanState homePlanDraftState,
    AsyncValue<DietPlanModel?> approvedDietPlan,
    DietPlanState dietPlanDraftState,
    AsyncValue<dynamic> assessments,
    AsyncValue<List<GoalModel>> goals,
    AsyncValue<List<ReviewModel>> reviews,
    AsyncValue<List<VideoItemModel>> videos,
    AsyncValue<List<AiDraftModel>> aiDrafts,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 280,
          child: _DesktopChildRail(
            child: child,
            onRefresh: () => _refreshAll(ref),
          ),
        ),
        Expanded(
          child: ColoredBox(
            color: AppColors.background,
            // No maxWidth cap — this pane is already width-bounded by the
            // 280px rail + Expanded split, same fix already applied to
            // Parent Home's and Parent Child Detail's analogous panes.
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: TabBarView(
                children: [
                  SingleChildScrollView(
                    child: TherapistTodayTab(
                      child: child,
                      sessions: sessions,
                      nextSession: nextSession,
                    ),
                  ),
                  SingleChildScrollView(
                    child: TherapistProgressTab(
                      child: child,
                      assessments: assessments,
                      sessions: sessions,
                    ),
                  ),
                  SingleChildScrollView(
                    child: TherapistPlanTab(
                      child: child,
                      activeHomePlan: activeHomePlan,
                      homePlanDraftState: homePlanDraftState,
                      approvedDietPlan: approvedDietPlan,
                      dietPlanDraftState: dietPlanDraftState,
                      goals: goals,
                      aiDrafts: aiDrafts,
                    ),
                  ),
                  SingleChildScrollView(
                    child: TherapistHistoryTab(
                      child: child,
                      sessions: sessions,
                      reviews: reviews,
                      videos: videos,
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
      padding: EdgeInsets.symmetric(
        horizontal: r.horizontalPadding,
        vertical: r.verticalPadding,
      ),
      child: Center(
        child: ConstrainedBox(
          // Mobile and tablet both stay uncapped here (mobile's own
          // `r.maxWidth` already resolves to infinity) — a cap left unused
          // width on tablet's two-column Plan-tab split otherwise, the
          // same class of bug already fixed on the Parent side.
          constraints: BoxConstraints(
            maxWidth: r.isTablet ? double.infinity : r.maxWidth,
          ),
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
        labelColor: AppColors.therapistGradient.colors.last,
        unselectedLabelColor: AppColors.textSecondary,
        indicatorColor: AppColors.therapistGradient.colors.last,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate oldDelegate) =>
      oldDelegate is! _PinnedTabBarDelegate ||
      oldDelegate.textScale != textScale;
}

/// Desktop-only persistent info + tab rail — the same avatar/name/age/
/// severity/diagnosis content `ChildProfileAppBar`'s floating card
/// already shows (a collapsing hero doesn't suit a tall desktop
/// viewport), plus the vertical tab list. No pinned bottom action here:
/// unlike Parent's tab-independent "Raise an alert," Therapist's
/// equivalent primary action (Add Session) already sits at the top of
/// the default-selected Today tab.
class _DesktopChildRail extends StatelessWidget {
  final ChildModel child;
  final VoidCallback onRefresh;

  const _DesktopChildRail({required this.child, required this.onRefresh});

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
        gradient: AppColors.therapistGradient,
        border: Border(right: BorderSide(color: AppColors.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const BackButton(color: Colors.white),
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
              child.name.isEmpty ? '?' : child.name[0].toUpperCase(),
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
