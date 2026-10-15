import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';

class StepDot extends StatelessWidget {
  final int index;
  final bool done;
  final bool current;

  const StepDot({
    super.key,
    required this.index,
    required this.done,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      width: r.w(22, tablet: 24, desktop: 26),
      height: r.w(22, tablet: 24, desktop: 26),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done || current ? AppColors.primaryBlue : AppColors.background,
        border: Border.all(
          color: done || current ? AppColors.primaryBlue : AppColors.divider,
          width: 1.5,
        ),
      ),
      child: Center(
        child: done
            ? Icon(
                Icons.check,
                color: Colors.white,
                size: r.icon(12, tablet: 13, desktop: 14),
              )
            : Text(
                '$index',
                style: TextStyle(
                  fontSize: r.sp(11, tablet: 12, desktop: 12.5),
                  fontWeight: FontWeight.w600,
                  color: current ? Colors.white : AppColors.textSecondary,
                ),
              ),
      ),
    );
  }
}
