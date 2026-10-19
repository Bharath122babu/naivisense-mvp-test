import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';

/// Consolidated SectionHeader used across Center Head, Parent, and Therapist features.
class SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color? color;
  final bool boxed;

  const SectionHeader({
    super.key,
    required this.title,
    required this.icon,
    this.color,
    this.boxed = true,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final iconColor = color ?? AppColors.primaryBlue;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (boxed) ...[
          Container(
            padding: EdgeInsets.all(r.w(8, tablet: 9, desktop: 10)),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.10),
              borderRadius: r.borderRadius(10, tablet: 12, desktop: 14),
            ),
            child: Icon(
              icon,
              color: iconColor,
              size: r.icon(18, tablet: 20, desktop: 22),
            ),
          ),
          r.gapW(10, tablet: 12, desktop: 14),
        ] else ...[
          Icon(icon, size: 19, color: iconColor),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: r.sp(18, tablet: 20, desktop: 22),
                ) ??
                TextStyle(
                  fontSize: r.sp(18, tablet: 20, desktop: 22),
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
          ),
        ),
      ],
    );
  }
}
