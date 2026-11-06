import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';

class SeveritySelector extends StatelessWidget {
  const SeveritySelector({
    super.key,
    required this.severities,
    required this.selectedSeverity,
    required this.onChanged,
  });
  final List<(String, String, Color)> severities;
  final String selectedSeverity;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns =
          constraints.maxWidth >= 700 &&
              MediaQuery.textScalerOf(context).scale(1) <= 1.3
          ? 4
          : 2;
      const gap = 12.0;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final severity in severities)
            SizedBox(
              width: width,
              child: Semantics(
                selected: severity.$1 == selectedSeverity,
                child: OutlinedButton(
                  onPressed: () => onChanged(severity.$1),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 80),
                    foregroundColor: AppColors.textPrimary,
                    backgroundColor: severity.$1 == selectedSeverity
                        ? severity.$3.withValues(alpha: .08)
                        : AppColors.surface,
                    padding: const EdgeInsets.all(12),
                    side: BorderSide(
                      color: severity.$1 == selectedSeverity
                          ? AppColors.primaryBlue
                          : AppColors.controlBorder,
                      width: severity.$1 == selectedSeverity ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        severity.$1 == selectedSeverity
                            ? Icons.check_circle
                            : Icons.circle_outlined,
                        size: 20,
                      ),
                      const SizedBox(height: 8),
                      Text(severity.$2, textAlign: TextAlign.center),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
