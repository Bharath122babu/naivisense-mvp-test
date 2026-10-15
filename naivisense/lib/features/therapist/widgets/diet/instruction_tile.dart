import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';

class InstructionTile extends StatelessWidget {
  const InstructionTile({super.key, required this.title, required this.values});

  final String title;
  final List<String> values;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) {
      return const SizedBox.shrink();
    }

    final r = Responsive(context);

    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: r.h(10)),
      padding: r.allPadding(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: r.sp(13),
              color: AppColors.primaryBlue,
            ),
          ),
          r.gapH(6),
          ...values.map(
            (item) => Padding(
              padding: EdgeInsets.only(bottom: r.h(4)),
              child: Text(
                "• $item",
                style: TextStyle(
                  fontSize: r.sp(13),
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
