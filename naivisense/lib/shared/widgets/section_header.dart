import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/responsive.dart';

/// Standardized section header component for all clinical and dashboard screens.
class AppSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final bool iconContainer;
  final Widget? action;
  final String? badgeText;
  final Color? badgeColor;
  final EdgeInsetsGeometry? padding;

  const AppSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.iconContainer = true,
    this.action,
    this.badgeText,
    this.badgeColor,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final effectiveColor = iconColor ?? AppColors.primaryBlue;

    Widget? leadingIcon;
    if (icon != null) {
      if (iconContainer) {
        leadingIcon = Container(
          padding: r.allPadding(AppSpacing.xs, tablet: 9, desktop: 10),
          decoration: BoxDecoration(
            color: effectiveColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(AppRadius.sm + 2),
          ),
          child: Icon(
            icon,
            color: effectiveColor,
            size: r.icon(18, tablet: 20, desktop: 22),
          ),
        );
      } else {
        leadingIcon = Icon(
          icon,
          color: effectiveColor,
          size: r.icon(20, tablet: 22, desktop: 24),
        );
      }
    }

    return Padding(
      padding: padding ?? EdgeInsets.symmetric(vertical: r.h(4, tablet: 6)),
      child: Row(
        crossAxisAlignment: subtitle != null
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          if (leadingIcon != null) ...[
            leadingIcon,
            r.gapW(AppSpacing.sm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'NaiviIntro',
                          fontSize: r.sp(18, tablet: 20, desktop: 21),
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    if (badgeText != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                          vertical: AppSpacing.xxxs,
                        ),
                        decoration: BoxDecoration(
                          color: (badgeColor ?? AppColors.primaryBlue).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: Text(
                          badgeText!,
                          style: TextStyle(
                            fontFamily: 'NaiviIntro',
                            fontSize: r.sp(11, tablet: 12),
                            fontWeight: FontWeight.w600,
                            color: badgeColor ?? AppColors.primaryBlue,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontFamily: 'NaiviIntro',
                      fontSize: r.sp(13, tablet: 14),
                      fontWeight: FontWeight.normal,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: AppSpacing.sm),
            action!,
          ],
        ],
      ),
    );
  }
}
