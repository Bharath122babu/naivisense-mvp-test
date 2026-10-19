import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/shared/widgets/brand_logo.dart';

/// Navigation drawer for mobile layouts in Center Head dashboard.
class CenterHeadDrawer extends StatelessWidget {
  final String userName;
  final VoidCallback onCalendar;
  final VoidCallback onPayments;
  final VoidCallback onVerificationQueue;
  final VoidCallback onNotifications;
  final VoidCallback onSettings;
  final VoidCallback onProfile;
  final VoidCallback onLogout;

  const CenterHeadDrawer({
    super.key,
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

              DrawerItem(
                icon: Icons.dashboard_outlined,
                label: 'Dashboard',
                active: true,
                r: r,
              ),
              DrawerItem(
                icon: Icons.calendar_month_outlined,
                label: 'Google Calendar',
                r: r,
                onTap: () => _select(context, onCalendar),
              ),
              DrawerItem(
                icon: Icons.payments_outlined,
                label: 'Payments',
                r: r,
                onTap: () => _select(context, onPayments),
              ),
              DrawerItem(
                icon: Icons.fact_check_outlined,
                label: 'Verification Queue',
                r: r,
                onTap: () => _select(context, onVerificationQueue),
              ),
              DrawerItem(
                icon: Icons.notifications_outlined,
                label: 'Notifications',
                r: r,
                onTap: () => _select(context, onNotifications),
              ),
              DrawerItem(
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

              DrawerItem(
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

class DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Responsive r;
  final bool active;
  final VoidCallback? onTap;
  final Color? color;

  const DrawerItem({
    super.key,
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
