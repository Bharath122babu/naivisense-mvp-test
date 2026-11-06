import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';

class AlertTypeGrid extends StatelessWidget {
  final List<(String, IconData, String)> alertTypes;
  final String selectedAlertType;
  final ValueChanged<String> onChanged;
  const AlertTypeGrid({
    super.key,
    required this.alertTypes,
    required this.selectedAlertType,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final columns = width < 240
          ? 1
          : width < 600
          ? 2
          : width < 1024
          ? 3
          : 4;
      const spacing = 12.0;
      final tileWidth = (width - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final (value, icon, label) in alertTypes)
            SizedBox(
              width: tileWidth,
              child: Semantics(
                selected: selectedAlertType == value,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 88),
                    padding: const EdgeInsets.all(12),
                    foregroundColor: selectedAlertType == value
                        ? AppColors.primaryBlue
                        : AppColors.textPrimary,
                    backgroundColor: selectedAlertType == value
                        ? AppColors.primaryBlue.withValues(alpha: .08)
                        : AppColors.surface,
                    side: BorderSide(
                      color: selectedAlertType == value
                          ? AppColors.primaryBlue
                          : AppColors.controlBorder,
                      width: selectedAlertType == value ? 2 : 1,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => onChanged(value),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        selectedAlertType == value
                            ? Icons.check_circle_outline
                            : icon,
                        size: 24,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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
