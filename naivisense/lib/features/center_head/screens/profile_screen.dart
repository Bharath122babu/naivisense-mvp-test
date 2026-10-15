import 'package:naivisense/shared/widgets/account_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'centre_profile_screen.dart';
import '../widgets/google_calendar_card.dart';

/// Centre Head's own Profile screen — read-only. Editing (name via
/// `PATCH /users/me`) was removed: a Centre Head's own credentials
/// aren't meant to be self-editable here, so the inline edit toggle,
/// form and save/cancel flow this screen used to have are gone —
/// `authProvider`'s already-cached `UserModel` is just displayed as-is.
class CenterHeadProfileScreen extends ConsumerWidget {
  const CenterHeadProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);
    final user = ref.watch(authProvider).valueOrNull?.user;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        actions: [
          const AccountMenu(),
          IconButton(
            tooltip: 'Centre settings',
            icon: const Icon(Icons.business_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CentreProfileScreen(),
              ),
            ),
          ),
        ],
        title: Text(
          'My Profile',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: r.sp(18, tablet: 20, desktop: 22),
          ),
        ),
        backgroundColor: AppColors.surface,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: user == null
            ? Center(
                child: Text(
                  'Not signed in',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: r.sp(14),
                  ),
                ),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: r.isMobile ? double.infinity : 560,
                  ),
                  child: SingleChildScrollView(
                    padding: r.allPadding(16, tablet: 24, desktop: 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _IdentityCard(user: user, r: r),
                        r.gapH(16, tablet: 18, desktop: 20),
                        _InfoCard(user: user, r: r),
                        r.gapH(16),
                        const GoogleCalendarCard(),
                        if (user.centreCode != null)
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: SelectableText(
                              "Centre ID: ${user.centreCode}",
                            ),
                          ),
                        r.gapH(16, tablet: 18, desktop: 20),
                        _LogoutButton(r: r),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _IdentityCard extends StatelessWidget {
  final UserModel user;
  final Responsive r;

  const _IdentityCard({required this.user, required this.r});

  @override
  Widget build(BuildContext context) {
    const accent = AppColors.centerHeadGradient;

    return Container(
      width: double.infinity,
      padding: r.allPadding(20, tablet: 24, desktop: 26),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(16, tablet: 16, desktop: 16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          Container(
            width: r.w(76, tablet: 84, desktop: 88),
            height: r.w(76, tablet: 84, desktop: 88),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.colors.first.withValues(alpha: 0.15),
            ),
            child: Center(
              child: Text(
                user.name.isEmpty ? '?' : user.name[0].toUpperCase(),
                style: TextStyle(
                  fontSize: r.sp(28, tablet: 30, desktop: 32),
                  fontWeight: FontWeight.bold,
                  color: accent.colors.first,
                ),
              ),
            ),
          ),
          r.gapH(12, tablet: 14, desktop: 14),
          Text(
            user.name.isEmpty ? '—' : user.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: r.sp(17, tablet: 19, desktop: 20),
              fontWeight: FontWeight.w700,
            ),
          ),
          r.gapH(8, tablet: 9, desktop: 10),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: r.w(12, tablet: 13, desktop: 14),
              vertical: r.h(5, tablet: 6, desktop: 6),
            ),
            decoration: BoxDecoration(
              color: accent.colors.first.withValues(alpha: 0.12),
              borderRadius: r.borderRadius(20),
            ),
            child: Text(
              'Center Head',
              style: TextStyle(
                color: accent.colors.first,
                fontWeight: FontWeight.w600,
                fontSize: r.sp(12, tablet: 12.5, desktop: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final UserModel user;
  final Responsive r;

  const _InfoCard({required this.user, required this.r});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: r.allPadding(16, tablet: 18, desktop: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(16, tablet: 16, desktop: 16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Profile Information',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: r.sp(14.5, tablet: 15.5, desktop: 16),
            ),
          ),
          r.gapH(12, tablet: 14, desktop: 14),
          _ViewFields(user: user, r: r),
        ],
      ),
    );
  }
}

class _ViewFields extends StatelessWidget {
  final UserModel user;
  final Responsive r;

  const _ViewFields({required this.user, required this.r});

  @override
  Widget build(BuildContext context) {
    final rows = <(IconData, String, String)>[
      (Icons.badge_outlined, 'Name', user.name.isEmpty ? '—' : user.name),
      if (user.email != null && user.email!.isNotEmpty)
        (Icons.mail_outline, 'Email', user.email!),
      (Icons.call_outlined, 'Phone', user.phone.isEmpty ? '—' : user.phone),
    ];

    return Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) ...[r.gapH(4), const Divider(height: 1), r.gapH(4)],
          _InfoRow(
            icon: rows[i].$1,
            label: rows[i].$2,
            value: rows[i].$3,
            r: r,
          ),
        ],
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Responsive r;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: r.h(8, tablet: 9, desktop: 9)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: r.icon(17, tablet: 18, desktop: 18),
            color: AppColors.textSecondary,
          ),
          r.gapW(11, tablet: 12, desktop: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: r.sp(11, tablet: 11.5, desktop: 12),
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: r.sp(13.5, tablet: 14, desktop: 14.5),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LogoutButton extends StatelessWidget {
  final Responsive r;

  const _LogoutButton({required this.r});

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) => SizedBox(
        width: double.infinity,
        height: r.h(48, tablet: 50, desktop: 50),
        child: OutlinedButton.icon(
          onPressed: () => ref.read(authProvider.notifier).logout(),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.softCoral,
            side: BorderSide(color: AppColors.softCoral.withValues(alpha: 0.4)),
            shape: RoundedRectangleBorder(
              borderRadius: r.borderRadius(11, tablet: 11, desktop: 12),
            ),
          ),
          icon: Icon(Icons.logout, size: r.icon(18)),
          label: Text(
            'Log out',
            style: TextStyle(
              fontSize: r.sp(14, tablet: 14.5, desktop: 15),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
