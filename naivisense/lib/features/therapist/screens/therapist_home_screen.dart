import '../../sessions/session_hub.dart';
import 'package:flutter/material.dart';
import 'package:naivisense/shared/widgets/brand_logo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/features/therapist/widgets/build_children_list.dart';
import 'package:naivisense/features/therapist/widgets/build_today_sessions.dart';
import 'package:naivisense/features/therapist/widgets/home/therapist_home_header.dart';
import 'package:naivisense/features/therapist/widgets/home/therapist_stats_section.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/therapist_provider.dart';
import 'create_session_screen.dart';
import 'therapist_profile_screen.dart';

/// Restyled to match `ParentHomeScreen`'s shell exactly: a
/// `SliverSafeArea` header + `SliverToBoxAdapter` content inside a
/// `CustomScrollView`, and — desktop only — a persistent icon sidebar
/// instead of the same mobile column simply stretched wider. Every
/// Therapist-specific data point/action below is unchanged; only the
/// screen's own composition (header shape, a new stats section, desktop
/// layout) changes to match Parent's visual system.
class TherapistHomeScreen extends ConsumerWidget {
  const TherapistHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final responsive = Responsive(context);

    final children = ref.watch(therapistChildrenProvider);
    final sessions = ref.watch(therapistSessionsProvider);
    final pending = ref.watch(therapistPendingVerificationsProvider);

    Future<void> doRefresh() async {
      ref.invalidate(therapistChildrenProvider);
      ref.invalidate(therapistSessionsProvider);
      ref.invalidate(therapistPendingVerificationsProvider);

      await Future.wait(
        [
          ref.read(therapistChildrenProvider.future),
          ref.read(therapistSessionsProvider.future),
          ref.read(therapistPendingVerificationsProvider.future),
        ].map(
          (read) =>
              read.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
        ),
      );
    }

    Future<void> openCreateSession() async {
      final created = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => const CreateSessionScreen()),
      );
      if (created == true && context.mounted) {
        ref.invalidate(therapistSessionsProvider);
      }
    }

    // Same reasoning as ParentHomeScreen's `contentMaxWidth`: on desktop
    // the content pane already sits next to the sidebar (bounded by the
    // Row/Expanded split below), so capping it again left large empty
    // margins instead of using the space. No cap there, just the
    // existing responsive horizontal padding.
    final contentMaxWidth = responsive.isDesktop
        ? double.infinity
        : responsive.maxWidth;

    final scrollBody = NaiviRefreshIndicator(
      onRefresh: doRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: contentMaxWidth),
                  child: Padding(
                    padding: EdgeInsets.all(responsive.horizontalPadding),
                    child: TherapistHomeHeader(
                      children: children,
                      sessions: sessions,
                      pending: pending,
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
                      TherapistStatsSection(
                        children: children,
                        sessions: sessions,
                        pending: pending,
                      ),

                      responsive.gapH(16),
                      const Center(child: SessionHubButton()),

                      responsive.gapH(24),

                      TodaySessions(sessions: sessions, children: children),

                      responsive.gapH(12, tablet: 16, desktop: 20),

                      PendingVerificationSection(pending: pending),

                      responsive.gapH(12, tablet: 16, desktop: 20),

                      ChildrenListSection(
                        children: children,
                        sessions: sessions,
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

    final isMobile = responsive.isMobile;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: !isMobile
          ? Row(
              children: [
                _DesktopSidebar(
                  onRefreshTap: doRefresh,
                  onNewSessionTap: openCreateSession,
                  onLogoutTap: () => ref.read(authProvider.notifier).logout(),
                ),
                Expanded(child: SafeArea(left: false, child: scrollBody)),
              ],
            )
          : SafeArea(child: scrollBody),
      bottomNavigationBar: isMobile
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: NavigationBar(
                selectedIndex: 0,
                elevation: 0,
                backgroundColor: Colors.transparent,
                indicatorColor: AppColors.primaryBlue.withValues(alpha: 0.12),
                onDestinationSelected: (index) {
                  if (index == 0) {
                    // Current sessions tab
                  } else if (index == 1) {
                    openCreateSession();
                  } else if (index == 2) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const TherapistProfileScreen(),
                      ),
                    );
                  } else if (index == 3) {
                    doRefresh();
                  }
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.calendar_today_outlined),
                    selectedIcon: Icon(Icons.calendar_today, color: AppColors.primaryBlue),
                    label: 'Sessions',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.add_circle_outline),
                    selectedIcon: Icon(Icons.add_circle, color: AppColors.primaryBlue),
                    label: 'New Session',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.person_outline),
                    selectedIcon: Icon(Icons.person, color: AppColors.primaryBlue),
                    label: 'Profile',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.refresh_rounded),
                    selectedIcon: Icon(Icons.refresh_rounded, color: AppColors.primaryBlue),
                    label: 'Refresh',
                  ),
                ],
              ),
            )
          : null,
      floatingActionButton: isMobile ? null : null,
    );
  }
}

/// Desktop-only persistent icon sidebar — matches `_DesktopSidebar` in
/// `parent_home_screen.dart` 1:1 (same width/colors/shape), scoped to
/// what actually has a route today for Therapist: Home (active), a
/// manual Refresh (pull-to-refresh doesn't suit a desktop/mouse layout,
/// same reasoning Parent's sidebar already uses), Profile, a "New
/// Session" action (replacing the FAB on this breakpoint, since a
/// floating button reads as a mobile pattern and Parent's own desktop
/// sidebar has no floating action button either), and Logout.
class _DesktopSidebar extends StatelessWidget {
  final VoidCallback onRefreshTap;
  final Future<void> Function() onNewSessionTap;
  final VoidCallback onLogoutTap;

  const _DesktopSidebar({
    required this.onRefreshTap,
    required this.onNewSessionTap,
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
                  gradient: AppColors.therapistGradient,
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
              Builder(
                builder: (context) => _SidebarIcon(
                  icon: Icons.person_outline,
                  tooltip: 'My Profile',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const TherapistProfileScreen(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _SidebarIcon(
                icon: Icons.add_circle_outline,
                tooltip: 'New Session',
                onTap: onNewSessionTap,
              ),

              const Spacer(),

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
                ? AppColors.primaryBlue.withValues(alpha: .14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(13),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 20,
            color: active ? AppColors.primaryBlue : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
