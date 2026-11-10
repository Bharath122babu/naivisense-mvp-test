import '../../../core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:naivisense/core/utils/responsive.dart';

class ChipGroup extends StatelessWidget {
  final List<String> options;
  final Set<String> selected;
  final void Function(String) onTap;
  final bool single;
  final bool enabled;
  final String Function(String)? display;
  final String? validator;

  const ChipGroup({
    super.key,
    required this.options,
    required this.selected,
    required this.onTap,
    this.single = false,
    this.enabled = true,
    this.display,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: r.w(8, tablet: 10, desktop: 12),
          runSpacing: r.h(8, tablet: 10, desktop: 12),
          children: options.map((opt) {
            final isSelected = selected.contains(opt);
            final label = display?.call(opt) ?? opt;

            return FilterChip(
              label: Text(label),
              selected: isSelected,
              selectedColor: AppColors.primaryBlue.withValues(alpha: .12),
              backgroundColor: AppColors.background,
              side: BorderSide(
                color: isSelected ? AppColors.primaryBlue : AppColors.divider,
              ),
              labelStyle: TextStyle(
                color: isSelected
                    ? AppColors.primaryBlue
                    : AppColors.textSecondary,
              ),
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: enabled ? (_) => onTap(opt) : null,
            );
          }).toList(),
        ),

        if (validator != null) ...[
          SizedBox(height: r.h(6)),
          Text(
            validator!,
            style: TextStyle(
              color: AppColors.softCoral,
              fontSize: r.sp(12, tablet: 12.5, desktop: 13),
            ),
          ),
        ],
      ],
    );
  }
}
