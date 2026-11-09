import 'package:naivisense/core/utils/appointment_time.dart';
import 'package:naivisense/features/sessions/appointment_calendar.dart';
import 'package:naivisense/shared/widgets/account_menu.dart';
import 'package:flutter/material.dart';
import '../../../shared/widgets/brand_logo.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/responsive.dart';

/// Soonest upcoming session across all of a parent's children, computed by
/// [ParentHomeScreen] (no aggregate provider exists for this — see the
/// approved redesign plan's "Known data gaps" section). Null when nobody
/// has an upcoming session, in which case the "Next up" card is omitted.
class NextUpSummary {
  final String childName;
  final String sessionLabel;
  final DateTime scheduledAt;
  final DateTime? displayAt;
  final String? timezone;

  const NextUpSummary({
    required this.childName,
    required this.sessionLabel,
    required this.scheduledAt,
    this.displayAt,
    this.timezone,
  });
}

/// Parent Home gradient hero — design §3a of the approved redesign.
///
/// Fixes the "greeted twice" bug: the old screen showed "Hi, {name}" in the
/// AppBar *and* "Welcome Back / {name}" in this header right below it. Now
/// there is exactly one greeting, and the AppBar itself is gone — its
/// actions (AI assistant, logout) move into this header as icon buttons,
/// matching the design.
class ParentHomeHeader extends StatelessWidget {
  final String parentName;
  final NextUpSummary? nextUp;
  final VoidCallback? onAssistantTap;
  final VoidCallback onLogoutTap;
  final VoidCallback? onRefresh;

  const ParentHomeHeader({
    super.key,
    required this.parentName,
    this.onAssistantTap,
    required this.onLogoutTap,
    this.nextUp,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final greeting = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (r.isDesktop) ...[
          const BrandLogo(size: 40),
          const SizedBox(height: 12),
        ],
        Text(
          AppDateUtils.formatDate(DateTime.now()),
          style: TextStyle(
            color: Colors.white70,
            fontSize: r.sp(13, tablet: 14, desktop: 15),
            fontWeight: FontWeight.w500,
          ),
        ),

        r.gapH(5),

        Text(
          "Hi $parentName",
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: r.sp(28, tablet: 32, desktop: 36),
          ),
        ),
      ],
    );

    final nextUpCard = nextUp == null
        ? null
        : Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(
              horizontal: r.w(16),
              vertical: r.h(14),
            ),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .16),
              borderRadius: r.borderRadius(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Next up',
                  style: TextStyle(color: Colors.white70, fontSize: r.sp(12.5)),
                ),

                r.gapH(4),

                Text(
                  '${nextUp!.childName} · ${nextUp!.sessionLabel}',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: r.sp(15),
                  ),
                ),

                r.gapH(3),

                Text(
                  '${appointmentDate(nextUp!.displayAt ?? nextUp!.scheduledAt)} · '
                  '${appointmentTime(nextUp!.displayAt ?? nextUp!.scheduledAt)} · ${nextUp!.timezone ?? 'local time'}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .9),
                    fontSize: r.sp(13),
                  ),
                ),
              ],
            ),
          );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Appointments',
          icon: const Icon(Icons.calendar_month_outlined, color: Colors.white),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => const AppointmentCalendar(),
            ),
          ),
        ),
        if (onRefresh != null)
          IconButton(
            tooltip: 'Refresh care data',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh, color: Colors.white),
          ),
        const AccountMenu(color: Colors.white),
        if (onAssistantTap != null)
          _HeaderIconButton(
            icon: Icons.auto_awesome_outlined,
            tooltip: 'AI Assistant',
            onTap: onAssistantTap!,
            r: r,
          ),
        r.gapW(8),
        _HeaderIconButton(
          icon: Icons.logout,
          tooltip: 'Logout',
          onTap: onLogoutTap,
          r: r,
        ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        r.w(20, tablet: 24, desktop: 28),
        r.h(16, tablet: 18, desktop: 20),
        r.w(20, tablet: 24, desktop: 28),
        r.h(20, tablet: 24, desktop: 28),
      ),
      decoration: BoxDecoration(
        gradient: AppColors.parentGradient,
        borderRadius: r.borderRadius(18, tablet: 20, desktop: 24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withValues(alpha: .12),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      // Desktop: greeting and "Next up" sit side by side (design's 2-column
      // header for the sidebar dashboard) instead of stacked — same two
      // pieces of content, just a different arrangement for the extra
      // width. Mobile/tablet keep the already-approved stacked layout.
      child: r.isDesktop && MediaQuery.textScalerOf(context).scale(1) <= 1.3
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: greeting),
                r.gapW(20),
                if (nextUpCard != null)
                  Expanded(child: nextUpCard)
                else
                  const Spacer(),
                r.gapW(8),
                actions,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (MediaQuery.sizeOf(context).width < 480 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.3) ...[
                  Align(alignment: Alignment.centerRight, child: actions),
                  const SizedBox(height: 12),
                  greeting,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: greeting),
                      actions,
                    ],
                  ),
                if (nextUpCard != null) ...[r.gapH(18), nextUpCard],
              ],
            ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Responsive r;

  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        fixedSize: const Size(48, 48),
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withValues(alpha: .12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
      icon: Icon(icon, size: 22),
    );
  }
}
