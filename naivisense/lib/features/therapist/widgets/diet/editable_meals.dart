import 'package:flutter/material.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/editable_diet_plan.dart';
import 'package:naivisense/features/therapist/widgets/diet/basic_information_section.dart';
import 'package:naivisense/features/therapist/widgets/diet/days_section.dart';
import 'package:naivisense/features/therapist/widgets/diet/foods_section.dart';
import 'package:naivisense/features/therapist/widgets/diet/section_card.dart';

class EditableMeals extends StatefulWidget {
  const EditableMeals({
    super.key,
    required this.plan,
    required this.onPlanChanged,
  });

  final EditableDietPlanModel plan;

  /// Sends the latest edited plan to the parent.
  final ValueChanged<EditableDietPlanModel> onPlanChanged;

  @override
  State<EditableMeals> createState() => _EditableMealsState();
}

class _EditableMealsState extends State<EditableMeals> {
  /// Call this whenever anything inside the editable plan changes.
  void _notifyPlanChanged() {
    widget.onPlanChanged(widget.plan);
  }

  void _addMeal() {
    setState(() {
      widget.plan.meals.add(
        EditableMeal(
          mealId: DateTime.now().microsecondsSinceEpoch.toString(),
          name: '',
          mealTime: 'Breakfast',
          scheduledTime: '08:00',
          description: '',
          foods: [],
          instructions: '',
          caloriesApprox: 0,
          frequency: 'Daily',
          daysOfWeek: [
            'Monday',
            'Tuesday',
            'Wednesday',
            'Thursday',
            'Friday',
            'Saturday',
            'Sunday',
          ],
        ),
      );
    });

    _notifyPlanChanged();
  }

  void _deleteMeal(int index) {
    setState(() {
      widget.plan.meals.removeAt(index);
    });

    _notifyPlanChanged();
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.restaurant_menu,
              color: AppColors.primaryBlue,
              size: r.icon(18, tablet: 20, desktop: 22),
            ),
            r.gapW(8, tablet: 10, desktop: 12),
            Expanded(
              child: Text(
                'Meals',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: r.sp(14, tablet: 15, desktop: 16),
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: _addMeal,
              icon: const Icon(Icons.add),
              label: const Text('Add Meal'),
            ),
          ],
        ),

        r.gapH(2, tablet: 2.2, desktop: 2.4),

        ...List.generate(widget.plan.meals.length, (index) {
          final meal = widget.plan.meals[index];

          return Padding(
            padding: EdgeInsets.only(bottom: r.h(2, tablet: 2.2, desktop: 2.4)),
            child: _EditableMealCard(
              key: ValueKey(meal.mealId),
              meal: meal,
              onChanged: _notifyPlanChanged,
              onDelete: () => _deleteMeal(index),
            ),
          );
        }),
      ],
    );
  }
}

class _EditableMealCard extends StatefulWidget {
  const _EditableMealCard({
    super.key,
    required this.meal,
    required this.onDelete,
    required this.onChanged,
  });

  final EditableMeal meal;
  final VoidCallback onDelete;

  /// Called whenever anything in this meal changes.
  final VoidCallback onChanged;

  @override
  State<_EditableMealCard> createState() => _EditableMealCardState();
}

class _EditableMealCardState extends State<_EditableMealCard> {
  late final TextEditingController _nameController;
  late final TextEditingController _timeController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _instructionsController;
  late final TextEditingController _calorieController;

  final List<String> mealTypes = const [
    'Breakfast',
    'Morning Snack',
    'Lunch',
    'Evening Snack',
    'Dinner',
    'Bedtime',
  ];

  final List<String> frequencies = const [
    'Daily',
    'Alternate Days',
    'Weekly',
    'Custom',
  ];

  String _normalizeMealType(String value) {
    final v = value.trim().toLowerCase();

    switch (v) {
      case 'breakfast':
        return 'Breakfast';

      case 'lunch':
        return 'Lunch';

      case 'dinner':
        return 'Dinner';

      case 'morning snack':
        return 'Morning Snack';

      case 'evening snack':
        return 'Evening Snack';

      case 'bedtime':
        return 'Bedtime';

      case 'snack':
        final name = widget.meal.name.toLowerCase();

        if (name.contains('evening')) {
          return 'Evening Snack';
        }

        if (name.contains('bedtime')) {
          return 'Bedtime';
        }

        return 'Morning Snack';

      default:
        return 'Breakfast';
    }
  }

  String _normalizeFrequency(String value) {
    final v = value.trim().toLowerCase();

    switch (v) {
      case 'daily':
        return 'Daily';

      case 'alternate_days':
      case 'alternate days':
        return 'Alternate Days';

      case 'weekly':
        return 'Weekly';

      case 'custom':
        return 'Custom';

      default:
        return 'Daily';
    }
  }

  /// Updates the parent EditableMeals and then the Riverpod state.
  void _mealChanged() {
    widget.onChanged();
  }

  @override
  void initState() {
    super.initState();

    widget.meal.mealTime = _normalizeMealType(widget.meal.mealTime);
    widget.meal.frequency = _normalizeFrequency(widget.meal.frequency);

    _nameController = TextEditingController(text: widget.meal.name);

    _timeController = TextEditingController(text: widget.meal.scheduledTime);

    _descriptionController = TextEditingController(
      text: widget.meal.description ?? '',
    );

    _instructionsController = TextEditingController(
      text: widget.meal.instructions ?? '',
    );

    _calorieController = TextEditingController(
      text: widget.meal.caloriesApprox.toString(),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _timeController.dispose();
    _descriptionController.dispose();
    _instructionsController.dispose();
    _calorieController.dispose();

    super.dispose();
  }

  Future<void> _pickTime() async {
    final currentTime = widget.meal.scheduledTime.split(':');

    final hour = int.tryParse(currentTime.first) ?? 8;

    final minute = currentTime.length > 1
        ? int.tryParse(currentTime[1]) ?? 0
        : 0;

    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: hour, minute: minute),
    );

    if (picked == null || !mounted) return;

    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:'
        '${picked.minute.toString().padLeft(2, '0')}';

    setState(() {
      _timeController.text = formatted;
      widget.meal.scheduledTime = formatted;
    });

    _mealChanged();
  }

  void _addFood() {
    setState(() {
      widget.meal.foods.add(EditableFood());
    });

    _mealChanged();
  }

  void _deleteFood(int index) {
    setState(() {
      widget.meal.foods.removeAt(index);
    });

    _mealChanged();
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Card(
      elevation: 0,
      child: Padding(
        padding: EdgeInsets.all(r.w(3, tablet: 2.8, desktop: 2.6)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Meal',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: r.sp(14, tablet: 15, desktop: 16),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Delete meal',
                  onPressed: widget.onDelete,
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ],
            ),

            r.gapH(1.4, tablet: 1.6, desktop: 1.8),

            // Basic Information (2-column fields + Days of Week, which
            // stays visually attached to the fields it describes) always
            // spans the full meal-card width, with Foods below it — never
            // side-by-side. Side-by-side was what squeezed both sections
            // into narrow columns in the first place.
            SectionCard(
              title: 'Basic Information',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildBasicInformation(),

                  r.gapH(2, tablet: 2.2, desktop: 2.4),

                  Text(
                    'Days of Week',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: r.sp(13, tablet: 14, desktop: 15),
                    ),
                  ),

                  r.gapH(1, tablet: 1.1, desktop: 1.2),

                  DaysSection(meal: widget.meal, onChanged: _mealChanged),
                ],
              ),
            ),

            r.gapH(1.6, tablet: 1.8, desktop: 2),

            SectionCard(title: 'Foods', child: _buildFoods(!r.isMobile)),
          ],
        ),
      ),
    );
  }

  Widget _buildBasicInformation() {
    return BasicInformationSection(
      meal: widget.meal,
      nameController: _nameController,
      timeController: _timeController,
      calorieController: _calorieController,
      mealTypes: mealTypes,
      frequencies: frequencies,

      onChanged: _mealChanged,

      onMealTypeChanged: (value) {
        setState(() {
          widget.meal.mealTime = value;
        });

        _mealChanged();
      },

      onFrequencyChanged: (value) {
        setState(() {
          widget.meal.frequency = value;
        });

        _mealChanged();
      },

      onTimePicked: _pickTime,

      onCaloriesChanged: (value) {
        widget.meal.caloriesApprox = int.tryParse(value) ?? 0;

        _mealChanged();
      },
    );
  }

  Widget _buildFoods(bool useDenseRows) {
    return FoodsSection(
      meal: widget.meal,
      useDenseRows: useDenseRows,

      onChanged: _mealChanged,

      onAddFood: _addFood,

      onDeleteFood: _deleteFood,
    );
  }
}
