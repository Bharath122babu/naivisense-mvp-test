import 'package:flutter/material.dart';

import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/editable_diet_plan.dart';
import 'package:naivisense/features/therapist/widgets/diet/responsive_field_pair.dart';

class BasicInformationSection extends StatelessWidget {
  const BasicInformationSection({
    super.key,
    required this.meal,
    required this.nameController,
    required this.timeController,
    required this.calorieController,
    required this.mealTypes,
    required this.frequencies,
    required this.onMealTypeChanged,
    required this.onFrequencyChanged,
    required this.onTimePicked,
    required this.onCaloriesChanged,
    required this.onChanged,
  });

  final EditableMeal meal;

  final TextEditingController nameController;
  final TextEditingController timeController;
  final TextEditingController calorieController;

  final List<String> mealTypes;
  final List<String> frequencies;

  final ValueChanged<String> onMealTypeChanged;
  final ValueChanged<String> onFrequencyChanged;

  final Future<void> Function() onTimePicked;

  final ValueChanged<String> onCaloriesChanged;

  /// Notifies the parent that this meal was edited.
  final VoidCallback onChanged;

  InputDecoration _decoration(String label) {
    return InputDecoration(
      labelText: label,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  Widget _mealName() {
    return TextField(
      controller: nameController,
      decoration: _decoration('Meal Name'),
      onChanged: (value) {
        meal.name = value;

        // Notify parent/provider
        onChanged();
      },
    );
  }

  Widget _mealType() {
    return DropdownButtonFormField<String>(
      isExpanded: true,
      itemHeight: null,
      value: mealTypes.contains(meal.mealTime)
          ? meal.mealTime
          : mealTypes.first,
      decoration: _decoration('Meal Type'),
      items: mealTypes
          .map(
            (value) => DropdownMenuItem<String>(
              value: value,
              child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (value) {
        if (value == null) return;

        meal.mealTime = value;

        onMealTypeChanged(value);
        onChanged();
      },
    );
  }

  Widget _scheduledTime(BuildContext context, Responsive r) {
    return TextField(
      controller: timeController,
      readOnly: true,
      decoration: _decoration('Scheduled Time').copyWith(
        suffixIcon: IconButton(
          tooltip: 'Choose time',
          splashRadius: 18,
          icon: Icon(
            Icons.schedule_rounded,
            size: r.sp(18, tablet: 19, desktop: 20),
          ),
          onPressed: () async {
            await onTimePicked();

            // The parent callback should update meal.scheduledTime.
            // Notify after the picker completes.
            onChanged();
          },
        ),
      ),
    );
  }

  Widget _frequency() {
    return DropdownButtonFormField<String>(
      isExpanded: true,
      itemHeight: null,
      value: frequencies.contains(meal.frequency)
          ? meal.frequency
          : frequencies.first,
      decoration: _decoration('Frequency'),
      items: frequencies
          .map(
            (value) => DropdownMenuItem<String>(
              value: value,
              child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (value) {
        if (value == null) return;

        meal.frequency = value;

        onFrequencyChanged(value);
        onChanged();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    // Two columns at every breakpoint — Basic Information no longer shares
    // its row with Foods (see `_EditableMealCard`), so it always has the
    // full meal-card width to work with, and each column comfortably fits
    // a labeled field even on mobile.
    return Column(
      children: [
        ResponsiveFieldPair(first: _mealName(), second: _mealType()),

        r.gapH(1.8, tablet: 2, desktop: 2),

        ResponsiveFieldPair(
          first: _scheduledTime(context, r),
          second: _frequency(),
        ),
      ],
    );
  }
}
