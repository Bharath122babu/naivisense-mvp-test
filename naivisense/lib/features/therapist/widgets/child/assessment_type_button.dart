import 'package:flutter/material.dart';
import 'package:naivisense/core/utils/responsive.dart';

class AssessmentTypeButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  /// Solid `color` fill with white text/icon — matches the approved
  /// design's primary action (Initial/Monthly Reassessment). Defaults to
  /// false (the original tint/outline look) so every existing caller is
  /// unaffected.
  final bool filled;

  const AssessmentTypeButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    final responsive = Responsive(context);
    final fg = filled ? Colors.white : color;

    return InkWell(
      onTap: onTap,
      borderRadius: responsive.borderRadius(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(
          horizontal: responsive.w(16, tablet: 18, desktop: 20),
          vertical: responsive.h(14, tablet: 16, desktop: 18),
        ),
        decoration: BoxDecoration(
          color: filled ? color : color.withValues(alpha: 0.08),
          borderRadius: responsive.borderRadius(14),
          border: filled
              ? null
              : Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: fg, size: responsive.icon(20, tablet: 22, desktop: 24)),

            responsive.gapW(10),

            Expanded(
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fg,
                  fontWeight: FontWeight.w600,
                  fontSize: responsive.sp(13, tablet: 14, desktop: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
