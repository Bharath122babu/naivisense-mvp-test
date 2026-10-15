import 'package:flutter/material.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/features/therapist/widgets/child/instruction_group.dart';

class CaregiverInstructionsView extends StatelessWidget {
  const CaregiverInstructionsView({super.key, required this.instructions});

  final CaregiverInstructions instructions;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (instructions.communication.isNotEmpty)
          InstructionGroup(
            title: 'Communication',
            items: instructions.communication,
          ),

        if (instructions.rewardSystem.isNotEmpty)
          InstructionGroup(
            title: 'Reward System',
            items: instructions.rewardSystem,
          ),

        if (instructions.routineSupport.isNotEmpty)
          InstructionGroup(
            title: 'Routine Support',
            items: instructions.routineSupport,
          ),

        if (instructions.observationPoints.isNotEmpty)
          InstructionGroup(
            title: 'Observation Points',
            items: instructions.observationPoints,
          ),
      ],
    );
  }
}
