import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';

class InfoCard extends StatelessWidget {
  const InfoCard({
    super.key,
    required this.title,
    required this.description,
    this.icon,
    this.iconColor,
  });

  final String title;
  final String description;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: r.h(1)),
      padding: EdgeInsets.all(r.w(3)),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title.trim().isNotEmpty)
            Row(
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: r.sp(18),
                    color: iconColor ?? AppColors.primaryBlue,
                  ),
                  SizedBox(width: r.w(2)),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: r.sp(14),
                    ),
                  ),
                ),
              ],
            ),

          if (title.trim().isNotEmpty) SizedBox(height: r.h(0.5)),

          Text(
            description,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(13),
            ),
          ),
        ],
      ),
    );
  }
}
