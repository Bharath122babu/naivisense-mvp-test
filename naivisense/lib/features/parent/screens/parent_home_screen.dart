import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/child.dart';
import '../../../data/models/session.dart';
import '../../../data/models/alert.dart';
import '../../../data/models/attendance_record.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../features/auth/providers/auth_provider.dart';
import '../../../features/parent/providers/parent_provider.dart';
import '../../../features/parent/widget/parent_child_card.dart';
import '../../../features/parent/widget/parent_home_header.dart';
import '../../../features/parent/widget/parent_stats_section.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import '../../../shared/widgets/naivi_refresh_indicator.dart';
import '../../sessions/session_hub.dart';

class ParentHomeScreen extends ConsumerWidget {
  const ParentHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(parentTodayClockProvider);
    final responsive = Responsive(context);

    final user = ref.watch(authProvider).valueOrNull?.user;
    final children = ref.watch(parentChildrenProvider);
    final childList = children.valueOrNull ?? const <ChildModel>[];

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

    Future<void> doRefresh() async {
      ref.invalidate(parentChildrenProvider);
      final freshChildren = await ref
          .read(parentChildrenProvider.future)
          .catchError((_) => <ChildModel>[]);

      final futures = <Future<void>>[];
      for (final child in freshChildren) {
        ref.invalidate(parentUpcomingSessionsProvider(child.id));
        ref.invalidate(parentActivePlanProvider(child.id));
        ref.invalidate(parentTaskLogsProvider(child.id));
        ref.invalidate(parentAlertsProvider(child.id));
        ref.invalidate(parentScheduledSessionProvider(child.id));
        ref.invalidate(parentPendingAttendanceProvider(child.id));

        futures.add(
          ref
              .read(parentUpcomingSessionsProvider(child.id).future)
              .catchError((_) => <SessionModel>[]),
        );
        futures.add(
          ref.read(parentActivePlanProvider(child.id).future).catchError((_) => null),
        );
        futures.add(
          ref.read(parentTaskLogsProvider(child.id).future).catchError((_) => <dynamic>[]),
        );
        futures.add(
          ref.read(parentAlertsProvider(child.id).future).catchError((_) => <AlertModel>[]),
        );
        futures.add(
          ref.read(parentScheduledSessionProvider(child.id).future).catchError((_) => null),
        );
        futures.add(
          ref
              .read(parentPendingAttendanceProvider(child.id).future)
              .catchError((_) => <AttendanceRecord>[]),
        );
      }

      if (futures.isNotEmpty) {
        await Future.wait(futures);
      }
    }

    final contentMaxWidth = responsive.isDesktop
        ? double.infinity
        : responsive.maxWidth;

    final scrollBody = NaiviRefreshIndicator(
      onRefresh: doRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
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
                        skipLoadingOnReload: true,
                        loading: () => const sw.ChildGridSkeleton(count: 3),
                        error: (e, _) => sw.AppErrorState.fromException(
                          e,
                          onRetry: doRefresh,
                        ),
                        data: (list) {
                          if (list.isEmpty) {
                            return sw.AppEmptyState.noChildren(
                              onAction: doRefresh,
                              actionLabel: 'Refresh',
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
      width: 76,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.divider, width: 1)),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            const SizedBox(height: 16),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primaryBlue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.favorite_rounded,
                color: AppColors.primaryBlue,
                size: 22,
              ),
            ),
            const SizedBox(height: 24),
            _SidebarIconButton(
              icon: Icons.home_rounded,
              tooltip: 'Home',
              isActive: true,
              onTap: () {},
            ),
            const SizedBox(height: 12),
            _SidebarIconButton(
              icon: Icons.smart_toy_outlined,
              tooltip: 'Care Assistant',
              isActive: false,
              onTap: onAssistantTap,
            ),
            const SizedBox(height: 12),
            _SidebarIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh',
              isActive: false,
              onTap: onRefreshTap,
            ),
            const Spacer(),
            _SidebarIconButton(
              icon: Icons.logout_rounded,
              tooltip: 'Log out',
              isActive: false,
              onTap: onLogoutTap,
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _SidebarIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isActive;
  final VoidCallback onTap;

  const _SidebarIconButton({
    required this.icon,
    required this.tooltip,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isActive ? AppColors.primaryBlue : AppColors.textSecondary;
    final bg = isActive
        ? AppColors.primaryBlue.withValues(alpha: 0.12)
        : Colors.transparent;

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
      ),
    );
  }
}
