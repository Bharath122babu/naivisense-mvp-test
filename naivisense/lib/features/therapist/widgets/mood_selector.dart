import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';

class MoodSelector extends StatelessWidget {
  const MoodSelector({
    super.key,
    required this.selectedMood,
    required this.onChanged,
    required this.moodData,
  });
  final String selectedMood;
  final ValueChanged<String> onChanged;
  final List<Map<String, dynamic>> moodData;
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
          for (final mood in moodData)
            SizedBox(
              width: width,
              child: Semantics(
                selected: selectedMood == mood['key'],
                child: OutlinedButton(
                  onPressed: () => onChanged(mood['key'] as String),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 104),
                    padding: const EdgeInsets.all(12),
                    foregroundColor: AppColors.textPrimary,
                    backgroundColor: selectedMood == mood['key']
                        ? AppColors.primaryBlue.withValues(alpha: .08)
                        : AppColors.surface,
                    side: BorderSide(
                      color: selectedMood == mood['key']
                          ? AppColors.primaryBlue
                          : AppColors.controlBorder,
                      width: selectedMood == mood['key'] ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExcludeSemantics(
                        child: Text(
                          mood['emoji'] as String,
                          style: const TextStyle(fontSize: 28),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        mood['label'] as String,
                        textAlign: TextAlign.center,
                      ),
                      if (selectedMood == mood['key'])
                        const Icon(Icons.check, size: 20),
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
