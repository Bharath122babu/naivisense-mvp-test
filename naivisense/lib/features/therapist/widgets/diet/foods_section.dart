import 'package:flutter/material.dart';

import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/editable_diet_plan.dart';
import 'package:naivisense/features/therapist/widgets/diet/editable_food_tile.dart';

class FoodsSection extends StatelessWidget {
  const FoodsSection({
    super.key,
    required this.meal,
    required this.useDenseRows,
    required this.onAddFood,
    required this.onDeleteFood,
    required this.onChanged,
  });

  final EditableMeal meal;
  final bool useDenseRows;
  final VoidCallback onAddFood;
  final ValueChanged<int> onDeleteFood;

  /// Called whenever any food value changes.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...List.generate(
          meal.foods.length,
          (index) => EditableFoodTile(
            key: ValueKey(meal.foods[index].hashCode),
            food: meal.foods[index],
            dense: useDenseRows,

            onChanged: onChanged,

            onDelete: () => onDeleteFood(index),
          ),
        ),

        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: onAddFood,
            icon: const Icon(Icons.add),
            label: const Text('Add Food'),
          ),
        ),

        if (meal.foods.isEmpty) r.gapH(0.2),
      ],
    );
  }
}
