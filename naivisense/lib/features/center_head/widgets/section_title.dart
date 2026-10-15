import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';

class SectionTitle extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color? color;
  final Color? iconColor;

  const SectionTitle({
    super.key,
    required this.text,
    required this.icon,
    this.color,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Row(
      children: [
        Icon(
          icon,
          color: iconColor ?? AppColors.primaryBlue,
          size: r.icon(17, tablet: 18, desktop: 19),
        ),

        SizedBox(width: r.w(6, tablet: 7, desktop: 8)),

        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: r.sp(14, tablet: 15, desktop: 16),
              fontWeight: FontWeight.w600,
              color: color ?? AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
