import 'package:flutter/material.dart';
import 'package:naivisense/shared/widgets/brand_logo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/therapist_overview.dart';
import 'package:naivisense/data/models/user.dart';
import '../widgets/google_calendar_card.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';
import 'package:naivisense/features/center_head/widgets/center_head_management_tabs.dart';
import 'package:naivisense/features/center_head/widgets/center_head_sidebar_rail.dart';
import 'package:naivisense/features/center_head/widgets/gradient_header.dart';
import 'package:naivisense/features/center_head/screens/notifications_screen.dart';
import 'package:naivisense/features/center_head/screens/profile_screen.dart';
import 'package:naivisense/features/center_head/screens/verification_queue_screen.dart';
import 'package:naivisense/features/center_head/widgets/quick_actions_section.dart';
import 'package:naivisense/features/center_head/widgets/recent_activity_section.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/naivi_refresh_indicator.dart';
import '../../../features/auth/providers/auth_provider.dart';
import '../providers/center_head_provider.dart';

class CentreOverviewScreen extends ConsumerWidget {
  const CentreOverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);
    final user = ref.watch(authProvider).valueOrNull?.user;
    final children = ref.watch(centerChildrenProvider);
    final therapists = ref.watch(therapistsOverviewProvider);
    final parents = ref.watch(allParentsProvider);
    final paymentsSummary = ref.watch(centerPaymentsSummaryProvider);
    final pendingVerifications = ref.watch(centerPendingVerificationsProvider);

    Future<void> onCalendar() async {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const GoogleCalendarScreen()),
      );
    }

    void onPayments() => context.push('/center-head/payments');

    void onVerificationQueue() => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const VerificationQueueScreen()),
    );

    void onNotifications() => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NotificationsScreen()),
    );

    void onSettings() => context.push('/center-head/settings');

    void onProfile() => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CenterHeadProfileScreen()),
    );

    void onLogout() => ref.read(authProvider.notifier).logout();

    Future<void> onRefresh() async {
      ref.invalidate(centerChildrenProvider);
      ref.invalidate(therapistsOverviewProvider);
      ref.invalidate(allParentsProvider);
      ref.invalidate(centerPaymentsSummaryProvider);
      ref.invalidate(centerPendingVerificationsProvider);
      ref.invalidate(centreRecentSessionsProvider);
      await Future.wait(
        [
          ref.read(centerChildrenProvider.future),
          ref.read(therapistsOverviewProvider.future),
          ref.read(allParentsProvider.future),
          ref.read(centerPaymentsSummaryProvider.future),
          ref.read(centerPendingVerificationsProvider.future),
          ref.read(centreRecentSessionsProvider.future),
        ].map(
          (read) =>
              read.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (r.isMobile) {
          return _MobileScaffold(
            r: r,
            userName: user?.name ?? '',
            onCalendar: onCalendar,
            onPayments: onPayments,
            onVerificationQueue: onVerificationQueue,
            onNotifications: onNotifications,
            onSettings: onSettings,
            onProfile: onProfile,
            onLogout: onLogout,
            onRefresh: onRefresh,
            children: children,
            therapists: therapists,
            parents: parents,
            paymentsSummary: paymentsSummary,
            pendingVerifications: pendingVerifications,
          );
        }

        return _RailScaffold(
          r: r,
          userName: user?.name ?? '',
          onCalendar: onCalendar,
          onPayments: onPayments,
          onVerificationQueue: onVerificationQueue,
          onNotifications: onNotifications,
          onSettings: onSettings,
          onProfile: onProfile,
          onLogout: onLogout,
          onRefresh: onRefresh,
          children: children,
          therapists: therapists,
          parents: parents,
          paymentsSummary: paymentsSummary,
          pendingVerifications: pendingVerifications,
        );
      },
    );
  }
}

class _MobileScaffold extends StatelessWidget {
  final Responsive r;
  final String userName;
  final VoidCallback onCalendar;
  final VoidCallback onPayments;
  final VoidCallback onVerificationQueue;
  final VoidCallback onNotifications;
  final VoidCallback onSettings;
  final VoidCallback onProfile;
  final VoidCallback onLogout;
  final Future<void> Function() onRefresh;
  final AsyncValue<List<ChildModel>> children;
  final AsyncValue<List<TherapistOverview>> therapists;
  final AsyncValue<List<UserModel>> parents;
  final AsyncValue<Map<String, dynamic>> paymentsSummary;
  final AsyncValue<List<VerificationItem>> pendingVerifications;

  const _MobileScaffold({
    required this.r,
    required this.userName,
    required this.onCalendar,
    required this.onPayments,
    required this.onVerificationQueue,
    required this.onNotifications,
    required this.onSettings,
    required this.onProfile,
    required this.onLogout,
    required this.onRefresh,
    required this.children,
    required this.therapists,
    required this.parents,
    required this.paymentsSummary,
    required this.pendingVerifications,
  });

  @override
  Widget build(BuildContext context) {
    final firstName = userName.trim().isEmpty
        ? 'there'
        : userName.trim().split(' ').first;

    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: _CenterHeadDrawer(
        userName: userName,
        onCalendar: onCalendar,
        onPayments: onPayments,
        onVerificationQueue: onVerificationQueue,
        onNotifications: onNotifications,
        onSettings: onSettings,
        onProfile: onProfile,
        onLogout: onLogout,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: r.isDesktop ? 1200 : r.maxWidth,
            ),
            child: NaiviRefreshIndicator(
              onRefresh: onRefresh,
              child: CustomScrollView(
                slivers: [
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _MobileHeaderDelegate(r: r, firstName: firstName),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(
                      horizontal: r.horizontalPadding,
                      vertical: r.verticalPadding,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        QuickActionsSection(
                          onEnrollTherapist: () =>
                              context.push('/center-head/enroll-therapist'),
                          onRegisterParent: () =>
                              context.push('/center-head/enroll-parent'),
                          onEnrollChild: () =>
                              context.push('/center-head/enroll'),
                        ),
                        r.gapH(24, tablet: 28, desktop: 32),
                        const RecentActivitySection(),
                        r.gapH(24, tablet: 28, desktop: 32),
                        CenterHeadManagementTabs(
                          therapists: therapists,
                          parents: parents,
                          children: children,
                        ),
                        r.gapH(24, tablet: 28, desktop: 32),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Responsive r;
  final String firstName;
  const _MobileHeaderDelegate({required this.r, required this.firstName});
  @override
  double get minExtent =>
      80 + (MediaQuery.textScalerOf(r.context).scale(1) - 1).clamp(0, 2) * 36;
  @override
  double get maxExtent => minExtent;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => Container(
    decoration: const BoxDecoration(gradient: AppColors.centerHeadGradient),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Open centre menu',
          onPressed: () => Scaffold.of(context).openDrawer(),
          icon: const Icon(Icons.menu, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hi, $firstName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                AppDateUtils.formatFullDate(DateTime.now()),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  @override
  bool shouldRebuild(covariant _MobileHeaderDelegate old) =>
      old.r != r || old.firstName != firstName;
}

class _CenterHeadDrawer extends StatelessWidget {
  final String userName;
  final VoidCallback onCalendar;
  final VoidCallback onPayments;
  final VoidCallback onVerificationQueue;
  final VoidCallback onNotifications;
  final VoidCallback onSettings;
  final VoidCallback onProfile;
  final VoidCallback onLogout;

  const _CenterHeadDrawer({
    required this.userName,
    required this.onCalendar,
    required this.onPayments,
    required this.onVerificationQueue,
    required this.onNotifications,
    required this.onSettings,
    required this.onProfile,
    required this.onLogout,
  });

  void _select(BuildContext context, VoidCallback action) {
    Navigator.of(context).pop();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final accent = AppColors.centerHeadGradient.colors.first;

    return Drawer(
      width: (MediaQuery.sizeOf(context).width - 32).clamp(0.0, 360.0),
      backgroundColor: AppColors.surface,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: r.h(18)),
          child: ListView(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(r.w(16), 0, r.w(16), r.h(18)),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: AppColors.centerHeadGradient,
                        borderRadius: r.borderRadius(10),
                      ),
                      child: const BrandLogo(size: 34, radius: 10),
                    ),
                    r.gapW(11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'NaiviSense',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: r.sp(15.5),
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'Centre Head',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: r.sp(11.5),
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              _DrawerItem(
                icon: Icons.dashboard_outlined,
                label: 'Dashboard',
                active: true,
                r: r,
              ),
              _DrawerItem(
                icon: Icons.calendar_month_outlined,
                label: 'Google Calendar',
                r: r,
                onTap: () => _select(context, onCalendar),
              ),
              _DrawerItem(
                icon: Icons.payments_outlined,
                label: 'Payments',
                r: r,
                onTap: () => _select(context, onPayments),
              ),
              _DrawerItem(
                icon: Icons.fact_check_outlined,
                label: 'Verification Queue',
                r: r,
                onTap: () => _select(context, onVerificationQueue),
              ),
              _DrawerItem(
                icon: Icons.notifications_outlined,
                label: 'Notifications',
                r: r,
                onTap: () => _select(context, onNotifications),
              ),
              _DrawerItem(
                icon: Icons.settings_outlined,
                label: 'Settings',
                r: r,
                onTap: () => _select(context, onSettings),
              ),

              Padding(
                padding: EdgeInsets.symmetric(horizontal: r.w(16)),
                child: Container(height: 1, color: AppColors.divider),
              ),
              r.gapH(6),

              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _select(context, onProfile),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: r.w(16),
                      vertical: r.h(10),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: r.avatar(17),
                          backgroundColor: accent.withValues(alpha: .15),
                          child: Text(
                            userName.trim().isNotEmpty
                                ? userName.trim()[0].toUpperCase()
                                : '?',
                            style: TextStyle(
                              color: accent,
                              fontWeight: FontWeight.bold,
                              fontSize: r.sp(13),
                            ),
                          ),
                        ),
                        r.gapW(11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                userName.trim().isEmpty
                                    ? 'Centre Head'
                                    : userName.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: r.sp(13),
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                'My Profile',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: r.sp(11),
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              _DrawerItem(
                icon: Icons.logout,
                label: 'Logout',
                r: r,
                color: AppColors.softCoral,
                onTap: () => _select(context, onLogout),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Responsive r;
  final bool active;
  final VoidCallback? onTap;
  final Color? color;

  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.r,
    this.active = false,
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.centerHeadGradient.colors.first;
    final fg = color ?? (active ? accent : AppColors.textSecondary);
    final labelFg = color ?? (active ? accent : AppColors.textPrimary);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: r.w(10), vertical: r.h(2)),
      child: Material(
        color: active ? accent.withValues(alpha: .10) : Colors.transparent,
        borderRadius: r.borderRadius(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: r.borderRadius(10),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: r.w(12),
              vertical: r.h(12),
            ),
            child: Row(
              children: [
                Icon(icon, size: r.icon(20), color: fg),
                r.gapW(14),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: r.sp(14.5),
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: labelFg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RailScaffold extends StatelessWidget {
  final Responsive r;
  final String userName;
  final VoidCallback onCalendar;
  final VoidCallback onPayments;
  final VoidCallback onVerificationQueue;
  final VoidCallback onNotifications;
  final VoidCallback onSettings;
  final VoidCallback onProfile;
  final VoidCallback onLogout;
  final Future<void> Function() onRefresh;
  final AsyncValue<List<ChildModel>> children;
  final AsyncValue<List<TherapistOverview>> therapists;
  final AsyncValue<List<UserModel>> parents;
  final AsyncValue<Map<String, dynamic>> paymentsSummary;
  final AsyncValue<List<VerificationItem>> pendingVerifications;

  const _RailScaffold({
    required this.r,
    required this.userName,
    required this.onCalendar,
    required this.onPayments,
    required this.onVerificationQueue,
    required this.onNotifications,
    required this.onSettings,
    required this.onProfile,
    required this.onLogout,
    required this.onRefresh,
    required this.children,
    required this.therapists,
    required this.parents,
    required this.paymentsSummary,
    required this.pendingVerifications,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned(
              left: CenterHeadSidebarRail.collapsedWidth,
              top: 0,
              right: 0,
              bottom: 0,
              child: NaiviRefreshIndicator(
                onRefresh: onRefresh,
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.symmetric(
                        horizontal: r.horizontalPadding,
                        vertical: r.verticalPadding,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: r.isDesktop ? 1200 : r.maxWidth,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                GradientHeader(
                                  name: userName,
                                  children: children,
                                  therapists: therapists,
                                  parents: parents,
                                  paymentsSummary: paymentsSummary,
                                  pendingVerifications: pendingVerifications,
                                ),

                                r.gapH(24, tablet: 28, desktop: 32),

                                r.isDesktop
                                    ? Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            flex: 2,
                                            child: QuickActionsSection(
                                              onEnrollTherapist: () => context.push(
                                                '/center-head/enroll-therapist',
                                              ),
                                              onRegisterParent: () =>
                                                  context.push(
                                                    '/center-head/enroll-parent',
                                                  ),
                                              onEnrollChild: () => context.push(
                                                '/center-head/enroll',
                                              ),
                                            ),
                                          ),
                                          r.gapW(28),
                                          const Expanded(
                                            flex: 1,
                                            child: RecentActivitySection(),
                                          ),
                                        ],
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          QuickActionsSection(
                                            onEnrollTherapist: () => context.push(
                                              '/center-head/enroll-therapist',
                                            ),
                                            onRegisterParent: () =>
                                                context.push(
                                                  '/center-head/enroll-parent',
                                                ),
                                            onEnrollChild: () => context.push(
                                              '/center-head/enroll',
                                            ),
                                          ),
                                          r.gapH(28),
                                          const RecentActivitySection(),
                                        ],
                                      ),

                                r.gapH(24, tablet: 28, desktop: 32),

                                CenterHeadManagementTabs(
                                  therapists: therapists,
                                  parents: parents,
                                  children: children,
                                ),

                                r.gapH(24, tablet: 28, desktop: 32),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: CenterHeadSidebarRail(
                userName: userName,
                onCalendar: onCalendar,
                onPayments: onPayments,
                onVerificationQueue: onVerificationQueue,
                onNotifications: onNotifications,
                onSettings: onSettings,
                onProfile: onProfile,
                onLogout: onLogout,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
