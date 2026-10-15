import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/editable_diet_plan.dart';

class EditableCaregiver extends StatefulWidget {
  const EditableCaregiver({super.key, required this.plan});

  final EditableDietPlanModel plan;

  @override
  State<EditableCaregiver> createState() => _EditableCaregiverState();
}

class _EditableCaregiverState extends State<EditableCaregiver> {
  late final TextEditingController _communicationController;
  late final TextEditingController _rewardController;
  late final TextEditingController _routineController;
  late final TextEditingController _observationController;

  @override
  void initState() {
    super.initState();

    _communicationController = TextEditingController(
      text: widget.plan.caregiverInstructions.communication,
    );

    _rewardController = TextEditingController(
      text: widget.plan.caregiverInstructions.rewardSystem,
    );

    _routineController = TextEditingController(
      text: widget.plan.caregiverInstructions.routineSupport,
    );

    _observationController = TextEditingController(
      text: widget.plan.caregiverInstructions.observationPoints,
    );
  }

  @override
  void dispose() {
    _communicationController.dispose();
    _rewardController.dispose();
    _routineController.dispose();
    _observationController.dispose();
    super.dispose();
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
              Icons.family_restroom,
              color: AppColors.primaryBlue,
              size: r.icon(20),
            ),
            r.gapW(8),
            Expanded(
              child: Text(
                "Caregiver Instructions",
                style: TextStyle(fontSize: r.sp(16), fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),

        r.gapH(2),

        _field(
          controller: _communicationController,
          title: "Communication",
          onChanged: (value) {
            widget.plan.caregiverInstructions.communication = value;
          },
          r: r,
        ),

        r.gapH(2),

        _field(
          controller: _rewardController,
          title: "Reward System",
          onChanged: (value) {
            widget.plan.caregiverInstructions.rewardSystem = value;
          },
          r: r,
        ),

        r.gapH(2),

        _field(
          controller: _routineController,
          title: "Routine Support",
          onChanged: (value) {
            widget.plan.caregiverInstructions.routineSupport = value;
          },
          r: r,
        ),

        r.gapH(2),

        _field(
          controller: _observationController,
          title: "Observation Points",
          onChanged: (value) {
            widget.plan.caregiverInstructions.observationPoints = value;
          },
          r: r,
        ),
      ],
    );
  }

  Widget _field({
    required Responsive r,
    required String title,
    required TextEditingController controller,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: r.sp(13)),
        ),

        r.gapH(.6),

        TextFormField(
          controller: controller,
          minLines: 2,
          maxLines: 5,
          onChanged: onChanged,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ],
    );
  }
}
