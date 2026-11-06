import '../../sessions/session_hub.dart';
import 'package:naivisense/shared/widgets/account_menu.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:flutter/material.dart';
import 'package:naivisense/shared/widgets/brand_logo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:naivisense/data/repositories/home_plans_repository.dart';
import 'package:naivisense/features/parent/widget/parent_child_card.dart';
import 'package:naivisense/features/parent/widget/parent_home_header.dart';
import 'package:naivisense/features/parent/widget/parent_stats_section.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/child.dart';
import '../../../features/auth/providers/auth_provider.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import '../providers/parent_provider.dart';

class ParentHomeScreen extends ConsumerWidget {
  const ParentHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(parentTodayClockProvider);
    final responsive = Responsive(context);

    final user = ref.watch(authProvider).valueOrNull?.user;
    final children = ref.watch(parentChildrenProvider);
    final childList = children.valueOrNull ?? const <ChildModel>[];

    // No provider aggregates "next session across all children" or "tasks
    // left this week" — both are fanned out here from the same per-child
    // providers `ParentChildCard` already watches independently, exactly
    // the way the old screen's grid already fanned out per card. Riverpod
    // dedupes identical (provider, childId) watches, so this doesn't cause
    // extra requests beyond what the cards below already trigger.
    NextUpSummary? nextUp;
    var tasksLeft = 0;
    var activePlans = 0;
    var openAlerts = 0;

    for (final child in childList) {
      final sessions = ref.watch(parentUpcomingSessionsProvider(child.id));
      final upcoming = sessions.valueOrNull
          ?.where((s) => s.scheduledAt.isAfter(DateTime.now()))
          .toList();
      upcoming?.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

      if (upcoming != null && upcoming.isNotEmpty) {
        final candidate = upcoming.first;
        if (nextUp == null ||
            candidate.scheduledAt.isBefore(nextUp.scheduledAt)) {
          nextUp = NextUpSummary(
            childName: child.name.split(' ').first,
            sessionLabel:
                '${candidate.typeLabel} with ${child.therapistName ?? "your therapist"}',
            scheduledAt: candidate.scheduledAt,
          );
        }
      }

      final plan = ref.watch(parentActivePlanProvider(child.id));
      final planValue = plan.valueOrNull;
      if (planValue != null) {
        activePlans++;
        final logs =
            ref.watch(parentTaskLogsProvider(child.id)).valueOrNull ?? const [];
        tasksLeft += tasksForToday(
          planValue,
          logs,
        ).where((entry) => !entry.logged).length;
      }

      final alerts = ref.watch(parentAlertsProvider(child.id));
      openAlerts +=
          alerts.valueOrNull?.where((a) => a.status == 'open').length ?? 0;
    }

    void doRefresh() => ref.invalidate(parentChildrenProvider);

    // `Responsive.maxWidth` (900 on desktop) is meant for content centered
    // on a bare background — the mobile/tablet case here. On desktop this
    // content pane already sits next to the sidebar (already width-bounded
    // by the Row/Expanded split), so capping it again at 900 left large
    // empty margins inside that pane instead of using the space. No cap
    // there — just the existing responsive horizontal padding — lets the
    // header/stats/child-grid actually use the available desktop width.
    final contentMaxWidth = responsive.isDesktop
        ? double.infinity
        : responsive.maxWidth;

    final scrollBody = RefreshIndicator(
      onRefresh: () async => doRefresh(),

      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,

        slivers: [
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: SessionHubButton(),
            ),
          ),
          SliverSafeArea(
            bottom: false,
            // Sidebar (desktop only) already provides left-edge safe area
            // and its own vertical padding, so the header's top padding
            // here still applies but the outer SafeArea only needs to
            // guard the notch/status-bar side, same as before.
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: contentMaxWidth),
                  child: Padding(
                    padding: EdgeInsets.all(responsive.horizontalPadding),
                    child: ParentHomeHeader(
                      parentName: user?.name.split(' ').first ?? 'Parent',
                      nextUp: nextUp,
                      onAssistantTap: () => context.go('/parent/chatbot'),
                      onLogoutTap: () =>
                          ref.read(authProvider.notifier).logout(),
                    ),
                  ),
                ),
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: contentMaxWidth),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: responsive.horizontalPadding,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ParentStatsSection(
                        tasksLeft: tasksLeft,
                        activePlans: activePlans,
                        openAlerts: openAlerts,
                        childCount: childList.length,
                      ),

                      responsive.gapH(28),

                      Text(
                        "Your Children",
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: responsive.sp(
                                24,
                                tablet: 28,
                                desktop: 30,
                              ),
                            ),
                      ),

                      responsive.gapH(18),

                      children.when(
                        loading: () => const sw.LoadingWidget(),

                        error: (e, _) => sw.ErrorWidget(
                          message: ErrorHandlerService.handle(e).message,
                        ),

                        data: (list) {
                          if (list.isEmpty) {
                            return const sw.EmptyWidget(
                              message: "No children registered yet",
                              icon: Icons.child_care,
                            );
                          }

                          final crossAxisCount = responsive.isMobile
                              ? 1
                              : responsive.isTablet
                              ? 2
                              : 3;

                          return GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),

                            itemCount: list.length,

                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossAxisCount,
                                  crossAxisSpacing: responsive.w(16),
                                  mainAxisSpacing: responsive.h(16),

                                  childAspectRatio: responsive.isMobile
                                      ? 0.95
                                      : responsive.isTablet
                                      ? 0.85
                                      : 0.80,
                                ),

                            itemBuilder: (context, index) {
                              final ChildModel child = list[index];
                              return ParentChildCard(child: child);
                            },
                          );
                        },
                      ),

                      responsive.gapH(32),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: responsive.isDesktop
          ? Row(
              children: [
                _DesktopSidebar(
                  onAssistantTap: () => context.go('/parent/chatbot'),
                  onRefreshTap: doRefresh,
                  onLogoutTap: () => ref.read(authProvider.notifier).logout(),
                ),
                Expanded(child: SafeArea(left: false, child: scrollBody)),
              ],
            )
          : scrollBody,
    );
  }
}

/// Desktop-only persistent icon sidebar — establishes the same navigation
/// concept the approved design reuses for Child Detail's desktop rail
/// (`_DesktopChildRail` in `child_detail_screen.dart`). Scoped to what
/// actually has a route today: this screen (home, already active), the
/// assistant, and logout — the design's alerts/settings icons aren't added
/// since there's no alerts-list or settings route to send them to.
class _DesktopSidebar extends StatelessWidget {
  final VoidCallback onAssistantTap;
  final VoidCallback onRefreshTap;
  final VoidCallback onLogoutTap;

  const _DesktopSidebar({
    required this.onAssistantTap,
    required this.onRefreshTap,
    required this.onLogoutTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 84,
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.divider)),
      ),
      child: SafeArea(
        right: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: AppColors.parentGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const BrandLogo(size: 40),
              ),

              const SizedBox(height: 34),

              _SidebarIcon(
                icon: Icons.home_outlined,
                tooltip: 'Home',
                active: true,
              ),
              const SizedBox(height: 10),
              _SidebarIcon(
                icon: Icons.refresh,
                tooltip: 'Refresh',
                onTap: onRefreshTap,
              ),
              const SizedBox(height: 10),
              _SidebarIcon(
                icon: Icons.auto_awesome_outlined,
                tooltip: 'AI Assistant',
                onTap: onAssistantTap,
              ),

              const Spacer(),
              const AccountMenu(),

              _SidebarIcon(
                icon: Icons.logout,
                tooltip: 'Logout',
                onTap: onLogoutTap,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool active;

  const _SidebarIcon({
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: active
                ? AppColors.mintGreen.withValues(alpha: .14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(13),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 20,
            color: active ? const Color(0xFF14664A) : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
