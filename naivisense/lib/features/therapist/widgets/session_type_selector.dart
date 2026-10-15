import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';

class SessionTypeSelector extends StatelessWidget {
  final List<Map<String, dynamic>> sessionTypes;
  final String selectedType;
  final ValueChanged<String> onSelected;

  const SessionTypeSelector({
    super.key,
    required this.sessionTypes,
    required this.selectedType,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final responsive = Responsive(context);

    // Vertical icon-over-label card, matching `SessionModeSelector`'s
    // established pattern for its own (2-option) selector, instead of a
    // horizontal icon+label row squeezed into a short, wide cell — that
    // was the actual cause of the "text unreadable, compressed" look.
    // 2 columns at every breakpoint keeps each card comfortably wide
    // even where this selector sits in a half-page column (tablet/
    // desktop's left column, paired with Session Mode).
    final childAspectRatio = responsive.w(1, tablet: 1.15, desktop: 1.3);

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: responsive.h(10, tablet: 12, desktop: 14),
      crossAxisSpacing: responsive.w(10, tablet: 12, desktop: 14),
      childAspectRatio: childAspectRatio,
      children: sessionTypes.map((type) {
        final key = type['key'] as String;
        final label = type['label'] as String;
        final icon = type['icon'] as IconData;

        final selected = selectedType == key;

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => onSelected(key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: EdgeInsets.symmetric(
                horizontal: responsive.w(8, tablet: 10, desktop: 12),
                vertical: responsive.h(12, tablet: 14, desktop: 16),
              ),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.primaryBlue.withValues(alpha: 0.1)
                    : AppColors.surface,
                border: Border.all(
                  color: selected ? AppColors.primaryBlue : AppColors.divider,
                  width: selected ? 1.5 : 1,
                ),
                borderRadius: BorderRadius.circular(
                  responsive.radius(12, tablet: 14, desktop: 16),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: responsive.icon(22, tablet: 24, desktop: 26),
                    color: selected
                        ? AppColors.primaryBlue
                        : AppColors.textSecondary,
                  ),

                  responsive.gapH(6, tablet: 8, desktop: 10),

                  Text(
                    label,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: responsive.sp(12, tablet: 13, desktop: 14),
                      fontWeight: selected
                          ? FontWeight.w600
                          : FontWeight.normal,
                      color: selected
                          ? AppColors.primaryBlue
                          : AppColors.textSecondary,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
