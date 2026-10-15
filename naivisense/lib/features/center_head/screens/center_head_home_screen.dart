import 'reference_jobs_screen.dart';
import '../../sessions/session_hub.dart';
import 'dart:ui' show lerpDouble;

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
import '../../../features/auth/providers/auth_provider.dart';
import '../providers/center_head_provider.dart';

/// Concept 2 (upgraded) from the "Center Head Dashboard Concepts" canvas:
/// the top `AppBar` becomes a hover-to-expand left rail
/// (`CenterHeadSidebarRail`) and Therapist/Parent/Children Management
/// collapse into one tabbed panel (`CenterHeadManagementTabs`) — but
/// only on tablet/desktop, where hovering with a mouse/trackpad is
/// possible at all. Mobile keeps today's exact `AppBar` +
/// stacked-sections layout, byte-for-byte — confirmed with the user
/// before building this, since there's no such thing as "hover" on a
/// touchscreen.
///
/// The 6 real actions the old AppBar exposed (Calendar/Payments/
/// Verification/Notifications/Settings/Profile/Logout) are defined once
/// as local callbacks and reused by BOTH layouts — same routes, same
/// `ref.read(...)` calls, same behavior either way, just two different
/// places to trigger them from.
class CenterHeadHomeScreen extends ConsumerWidget {
  const CenterHeadHomeScreen({super.key});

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

/// Mobile: the 7 actions move off the `AppBar` into a `Drawer`, opened
/// via a 3-dot icon at the top-left — a plain icon row across the top
/// was crowding the title on narrow screens. Everything below the
/// `AppBar` (`CustomScrollView`, all sections) is unchanged from
/// before this task.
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

    // No separate `AppBar` — its one real function (opening the drawer)
    // now lives in `_MobileCollapsibleHeaderDelegate`, a *pinned,
    // collapsing* sliver at the top of the same `CustomScrollView` as
    // the rest of the page. It replaces what used to be two separate
    // pieces here — a plain pinned top bar (menu icon only) sitting
    // above a `GradientHeader` card that just scrolled away with
    // everything else — with one purple hero that starts full-size
    // (date/greeting/tagline, matching what `GradientHeader` still
    // shows on tablet/desktop) and shrinks into a slim pinned bar
    // (menu icon + "Hi {name}") as the page scrolls, instead of
    // disappearing. Tablet/desktop (`_RailScaffold`) are untouched —
    // they keep the plain, non-collapsing `GradientHeader` exactly as
    // before; this collapsing behavior is mobile-only.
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
        // Needed now that there's no `AppBar` reserving the status-bar
        // inset for us.
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: r.isDesktop ? 1200 : r.maxWidth,
            ),
            child: RefreshIndicator(
              onRefresh: onRefresh,
              child: CustomScrollView(
                slivers: [
                  SliverPersistentHeader(
                    pinned: true,
                    // `_MobileCollapsibleHeaderDelegate` calls
                    // `Scaffold.of` using its own `build(context, ...)`
                    // argument, not this outer `_MobileScaffold.build`
                    // context — that outer context is *above* the
                    // `Scaffold` being built right here (same reason the
                    // old `AppBar.leading` needed a `Builder`), so
                    // closing over it would throw "Scaffold.of() called
                    // with a context that does not contain a Scaffold".
                    delegate: _MobileCollapsibleHeaderDelegate(
                      r: r,
                      firstName: firstName,
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(
                      horizontal: r.horizontalPadding,
                      vertical: r.verticalPadding,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        const SessionHubButton(),
                        OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ReferenceJobsScreen(),
                            ),
                          ),
                          icon: const Icon(Icons.menu_book_outlined),
                          label: const Text('AI reference guidance'),
                        ),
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
                        // Same tabbed panel tablet/desktop already use
                        // (`CenterHeadManagementTabs`) instead of stacking
                        // all 3 full sections one after another — was a
                        // very long scroll to reach Parents/Children, and
                        // built every card in all 3 sections up front even
                        // though only one is ever visible at a time. This
                        // widget already defaults to Therapists, renders
                        // only the selected tab, and builds each section
                        // lazily the first time its tab is opened.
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

/// Mobile: the collapsing purple hero — "Option C" from the mobile
/// dashboard concept exploration. Pinned (`pinned: true` on its
/// `SliverPersistentHeader`) at the top of `_MobileScaffold`'s
/// `CustomScrollView`, so — like the plain top bar it replaces — it
/// never scrolls out of view; unlike that plain bar, it also carries the
/// full greeting instead of leaving it to a separately-scrolling
/// `GradientHeader` card. At scroll offset 0 it's full height, showing
/// the same date/greeting/tagline `GradientHeader` shows on
/// tablet/desktop, with the menu icon above it. As the page scrolls, it
/// shrinks down to [minExtent]: a slim purple bar with just the menu
/// icon and a single-line "Hi {name}".
///
/// Laid out with `Positioned` children inside a `Stack` (not a
/// `Column`), specifically so a large system text-scale setting clips
/// gracefully instead of throwing a `RenderFlex overflowed` — the fixed
/// `minExtent`/`maxExtent` a `SliverPersistentHeaderDelegate` requires
/// can't grow to fit arbitrarily large text the way the old
/// `Column`-based `GradientHeader` could when it was just a normal
/// scrolling list item content-sizing itself.
class _MobileCollapsibleHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Responsive r;
  final String firstName;

  const _MobileCollapsibleHeaderDelegate({
    required this.r,
    required this.firstName,
  });

  static const double _collapsedHeight = 58;
  static const double _expandedHeight = 172;

  @override
  double get minExtent => _collapsedHeight;

  @override
  double get maxExtent => _expandedHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final currentExtent = (maxExtent - shrinkOffset).clamp(
      minExtent,
      maxExtent,
    );
    // 0 = fully expanded, 1 = fully collapsed.
    final t = ((maxExtent - currentExtent) / (maxExtent - minExtent)).clamp(
      0.0,
      1.0,
    );
    // Crossfade around the midpoint rather than linearly over the whole
    // transition, so the expanded and collapsed text are never both
    // half-visible on top of each other for the full scroll range.
    final expandedOpacity = (1 - t * 2).clamp(0.0, 1.0);
    final collapsedOpacity = ((t - 0.5) * 2).clamp(0.0, 1.0);
    final cornerRadius = lerpDouble(16, 0, t)!;
    final iconTop = lerpDouble(16, (minExtent - r.icon(22)) / 2, t)!;

    return Container(
      height: currentExtent,
      decoration: BoxDecoration(
        gradient: AppColors.centerHeadGradient,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(cornerRadius),
          bottomRight: Radius.circular(cornerRadius),
        ),
        boxShadow: t > 0.5
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .18),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      // Clips both text layers to the current (possibly shrinking)
      // height instead of letting either overflow the box.
      child: ClipRect(
        child: Stack(
          children: [
            Positioned(
              left: r.horizontalPadding,
              right: r.horizontalPadding,
              top: 50,
              child: IgnorePointer(
                ignoring: t > 0,
                child: Opacity(
                  opacity: expandedOpacity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        AppDateUtils.formatFullDate(DateTime.now()),
                        style: TextStyle(
                          color: Colors.white70,
                          fontWeight: FontWeight.w500,
                          fontSize: r.sp(13),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Hi, $firstName',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: r.sp(24),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Here's what's happening at your centre today.",
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: r.sp(14),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // `height: minExtent` here — not `top: 0, bottom: 0` — is the
            // fix for a real drift bug: the container's own top edge is
            // screen-fixed while it's pinned, but its *bottom* edge keeps
            // moving up as it shrinks from `maxExtent` to `minExtent`, so
            // centering within the full (still-shrinking) container kept
            // sliding this text upward for the whole rest of the scroll
            // even after it had already faded fully in. Centering within
            // a box that's always exactly `minExtent` tall — the same
            // band the collapsed bar ends at, and the menu icon's own row
            // — pins its position from the moment it starts fading in.
            Positioned(
              left: r.horizontalPadding + r.icon(22) + 12,
              right: r.horizontalPadding,
              top: 0,
              height: minExtent,
              child: IgnorePointer(
                ignoring: t < 1,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Opacity(
                      opacity: collapsedOpacity,
                      child: Text(
                        'Hi, $firstName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: r.sp(16),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // The menu icon itself is never faded — only its vertical
            // position interpolates, from the top of the expanded card
            // to vertically centered in the slim collapsed bar.
            Positioned(
              left: r.horizontalPadding,
              top: iconTop,
              // `Scaffold.of` needs a descendant context — this
              // `build` method's own `context` is already below the
              // `Scaffold` `_MobileScaffold` creates, same reason the
              // old `AppBar.leading` needed a `Builder`.
              child: InkWell(
                onTap: () => Scaffold.of(context).openDrawer(),
                borderRadius: r.borderRadius(8),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    Icons.menu,
                    color: Colors.white,
                    size: r.icon(22),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _MobileCollapsibleHeaderDelegate oldDelegate) =>
      oldDelegate.r != r || oldDelegate.firstName != firstName;
}

/// The mobile nav menu — the same 6 real actions
/// (Calendar/Payments/Verification/Notifications/Settings/Profile),
/// Dashboard and Logout as `CenterHeadSidebarRail`'s expanded content,
/// just laid out as a plain static list (no hover, nothing to
/// animate — a `Drawer` is either open or closed) instead of an
/// icon-only rail that grows on hover. Tapping any item closes the
/// drawer first, then fires the same callback the desktop rail uses.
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
      // Flutter's default `Drawer` width (304dp) reads as "almost the
      // whole screen" on a narrow phone — cap it at half the screen width
      // instead, so the dashboard behind it stays visibly present.
      width: MediaQuery.sizeOf(context).width * 0.5,
      backgroundColor: AppColors.surface,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: r.h(18)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                    // `Expanded` + ellipsis: needed now that the drawer is
                    // capped at half the screen width instead of Flutter's
                    // wider (304dp) default — without it this brand
                    // lockup can overflow on a narrow phone.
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

              const Spacer(),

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

/// Tablet/desktop: no `AppBar` — `CenterHeadSidebarRail` floats over the
/// content instead. The content's left inset is fixed at
/// `CenterHeadSidebarRail.collapsedWidth` at all times, so the rail
/// expanding on hover never shifts or resizes it (a `Stack`, not a
/// `Row` — the rail is a true overlay).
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
              child: RefreshIndicator(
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
                                const SessionHubButton(),
                                OutlinedButton.icon(
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const ReferenceJobsScreen(),
                                    ),
                                  ),
                                  icon: const Icon(Icons.menu_book_outlined),
                                  label: const Text('AI reference guidance'),
                                ),
                                GradientHeader(
                                  name: userName,
                                  children: children,
                                  therapists: therapists,
                                  parents: parents,
                                  paymentsSummary: paymentsSummary,
                                  pendingVerifications: pendingVerifications,
                                ),

                                r.gapH(24, tablet: 28, desktop: 32),

                                // Side-by-side only on desktop, matching the
                                // approved design (only ever shown at desktop
                                // width) — at tablet width, QuickActionsSection's
                                // own aspect-ratio-derived grid cells need more
                                // width than half the row leaves them, so it
                                // stays full-width and stacked there instead
                                // (same order/spacing tablet already used
                                // before this task).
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
