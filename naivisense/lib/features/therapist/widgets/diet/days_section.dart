import 'package:flutter/material.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/editable_diet_plan.dart';

class DaysSection extends StatelessWidget {
  const DaysSection({super.key, required this.meal, required this.onChanged});

  final EditableMeal meal;

  /// Called whenever selected days change.
  final VoidCallback onChanged;

  static const List<String> days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Wrap(
      spacing: r.w(2, tablet: 2.2, desktop: 2.4),
      runSpacing: r.h(1, tablet: 1.1, desktop: 1.2),
      children: days.map((day) {
        final selected = meal.daysOfWeek.contains(day);

        return FilterChip(
          selected: selected,
          label: Text(day.substring(0, 3)),
          onSelected: (value) {
            if (value) {
              if (!meal.daysOfWeek.contains(day)) {
                meal.daysOfWeek.add(day);
              }
            } else {
              meal.daysOfWeek.remove(day);
            }

            // Notify EditableMealCard → EditableMeals → Provider
            onChanged();
          },
        );
      }).toList(),
    );
  }
}
