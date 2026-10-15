import 'package:flutter/material.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/editable_diet_plan.dart';

class EditableFoodTile extends StatefulWidget {
  const EditableFoodTile({
    super.key,
    required this.food,
    required this.onDelete,
    required this.onChanged,
    this.dense = false,
  });

  final EditableFood food;
  final VoidCallback onDelete;

  /// Called whenever the food data changes.
  final VoidCallback onChanged;

  final bool dense;

  @override
  State<EditableFoodTile> createState() => _EditableFoodTileState();
}

class _EditableFoodTileState extends State<EditableFoodTile> {
  late final TextEditingController _nameController;
  late final TextEditingController _quantityController;

  @override
  void initState() {
    super.initState();

    _nameController = TextEditingController(text: widget.food.name);

    _quantityController = TextEditingController(text: widget.food.quantity);
  }

  @override
  void didUpdateWidget(covariant EditableFoodTile oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.food != widget.food) {
      if (_nameController.text != widget.food.name) {
        _nameController.text = widget.food.name;
      }

      if (_quantityController.text != widget.food.quantity) {
        _quantityController.text = widget.food.quantity;
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _quantityController.dispose();

    super.dispose();
  }

  InputDecoration _decoration({required String label, String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  Widget _foodNameField() {
    return TextField(
      controller: _nameController,
      decoration: _decoration(label: 'Food Name'),
      onChanged: (value) {
        widget.food.name = value;

        /// Propagate change to EditableMeals
        /// and eventually to DietPlanProvider.
        widget.onChanged();
      },
    );
  }

  Widget _quantityField() {
    return TextField(
      controller: _quantityController,
      decoration: _decoration(
        label: 'Quantity',
        hint: '2 Rotis / 150 ml / 1 Bowl',
      ),
      onChanged: (value) {
        widget.food.quantity = value;

        /// Propagate change to EditableMeals
        /// and eventually to DietPlanProvider.
        widget.onChanged();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    // MOBILE
    if (!widget.dense) {
      return Container(
        margin: EdgeInsets.only(bottom: r.h(1.5, tablet: 1.6, desktop: 1.8)),
        padding: EdgeInsets.all(r.w(3, tablet: 2.5, desktop: 2.2)),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(
            r.radius(12, tablet: 14, desktop: 16),
          ),
          border: Border.all(color: AppColors.divider),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Text(
                  'Food',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: r.sp(13, tablet: 14, desktop: 15),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Delete food',
                  splashRadius: 18,
                  onPressed: widget.onDelete,
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ],
            ),

            _foodNameField(),

            r.gapH(1.5, tablet: 1.6, desktop: 1.8),

            _quantityField(),
          ],
        ),
      );
    }

    // TABLET & DESKTOP
    return Container(
      margin: EdgeInsets.only(bottom: r.h(1.2, tablet: 1.4, desktop: 1.5)),
      padding: EdgeInsets.all(r.w(2.2, tablet: 2.1, desktop: 2)),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(
          r.radius(12, tablet: 14, desktop: 14),
        ),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(flex: 5, child: _foodNameField()),

          r.gapW(1.2, tablet: 1.4, desktop: 1.6),

          Expanded(flex: 4, child: _quantityField()),

          SizedBox(width: r.w(1, tablet: 1.2, desktop: 1.4)),

          IconButton(
            tooltip: 'Delete food',
            splashRadius: 18,
            onPressed: widget.onDelete,
            icon: const Icon(Icons.delete_outline, color: Colors.red),
          ),
        ],
      ),
    );
  }
}
