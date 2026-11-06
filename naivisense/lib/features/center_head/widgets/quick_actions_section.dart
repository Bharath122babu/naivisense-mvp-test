import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

/// Replaces the 3 stacked `FloatingActionButton.extended`s that used to
/// float over the child list — each borrowing a different role's colour
/// as a button fill (mint/purple/blue) and overlapping ~200px of the
/// screen. Same 3 destinations, same routes, now plain in-flow action
/// cards with one consistent neutral card style (icon tint is the only
/// colour cue, not the whole button), matching the bordered-card idiom
/// already used throughout the app (`ProfileCard`, entity cards).
class QuickActionsSection extends StatelessWidget {
  final VoidCallback onEnrollTherapist;
  final VoidCallback onRegisterParent;
  final VoidCallback onEnrollChild;

  const QuickActionsSection({
    super.key,
    required this.onEnrollTherapist,
    required this.onRegisterParent,
    required this.onEnrollChild,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final cards = [
      _QuickActionCard(
        icon: Icons.psychology_outlined,
        iconColor: AppColors.mintGreen,
        label: 'Enroll Therapist',
        subtitle: 'Add a new therapist to your centre',
        onTap: onEnrollTherapist,
        r: r,
      ),
      _QuickActionCard(
        icon: Icons.family_restroom,
        iconColor: const Color(0xFF9B59B6),
        label: 'Register Parent',
        subtitle: 'Create a parent account',
        onTap: onRegisterParent,
        r: r,
      ),
      _QuickActionCard(
        icon: Icons.person_add_outlined,
        iconColor: AppColors.primaryBlue,
        label: 'Enroll Child',
        subtitle: 'Start a new child enrollment',
        onTap: onEnrollChild,
        r: r,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Actions',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontSize: r.sp(18, tablet: 20, desktop: 22),
            fontWeight: FontWeight.w700,
          ),
        ),

        r.gapH(12, tablet: 14, desktop: 16),

        LayoutBuilder(
          builder: (context, constraints) {
            final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
            final columns = r.isMobile || largeText
                ? 1
                : (constraints.maxWidth / 260).floor().clamp(1, 3);
            const spacing = 14.0;
            final width =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final card in cards) SizedBox(width: width, child: card),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  final Responsive r;

  const _QuickActionCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.subtitle,
    required this.onTap,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: InkWell(
        onTap: onTap,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 16),
        child: Container(
          width: double.infinity,
          padding: r.allPadding(14, tablet: 16, desktop: 16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: r.borderRadius(14, tablet: 16, desktop: 16),
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            children: [
              Container(
                padding: r.allPadding(10, tablet: 11, desktop: 12),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: .12),
                  borderRadius: r.borderRadius(12),
                ),
                child: Icon(
                  icon,
                  color: iconColor,
                  size: r.icon(20, tablet: 22, desktop: 24),
                ),
              ),

              r.gapW(12, tablet: 14, desktop: 14),

              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: r.sp(14, tablet: 15, desktop: 15.5),
                      ),
                    ),
                    r.gapH(2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: r.sp(13, tablet: 13, desktop: 13),
                      ),
                    ),
                  ],
                ),
              ),

              Icon(
                Icons.chevron_right,
                color: AppColors.textSecondary,
                size: r.icon(20),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
