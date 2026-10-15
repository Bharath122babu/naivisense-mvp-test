import 'package:flutter/material.dart';
import 'package:naivisense/features/center_head/widgets/chip_group.dart';
import 'package:naivisense/features/center_head/widgets/enrollment_section_card.dart';
import 'package:naivisense/features/center_head/widgets/form_label.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

class Step3Specialization extends StatelessWidget {
  final List<String> therapyMethodOptions;
  final Set<String> therapyMethods;
  final ValueChanged<String> onTherapyMethodTap;

  final List<String> conditionOptions;
  final Set<String> conditionsHandled;
  final ValueChanged<String> onConditionTap;

  final List<String> ageGroupOptions;
  final Set<String> ageGroups;
  final ValueChanged<String> onAgeGroupTap;

  const Step3Specialization({
    super.key,
    required this.therapyMethodOptions,
    required this.therapyMethods,
    required this.onTherapyMethodTap,
    required this.conditionOptions,
    required this.conditionsHandled,
    required this.onConditionTap,
    required this.ageGroupOptions,
    required this.ageGroups,
    required this.onAgeGroupTap,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    // All 3 groups are chip multi-selects — kept full-width (a `Wrap`
    // benefits from available width, not narrowing into a column), just
    // card-contained + desktop max-width capped by the screen. No forced
    // 2-column split here: there's nothing that pairs.
    return EnrollmentSectionCard(
      title: 'Specialization',
      icon: Icons.psychology_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Define what this therapist treats and who they work with.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(13, tablet: 14, desktop: 15),
            ),
          ),

          r.gapH(20, tablet: 22, desktop: 24),

          const FormLabel(text: 'Therapy Methods * (select all that apply)'),

          r.gapH(8, tablet: 10, desktop: 12),

          ChipGroup(
            options: therapyMethodOptions,
            selected: therapyMethods,
            onTap: onTherapyMethodTap,
            validator: therapyMethods.isEmpty
                ? 'Select at least one method'
                : null,
          ),

          r.gapH(20, tablet: 22, desktop: 24),

          const FormLabel(text: 'Conditions Handled (select all that apply)'),

          r.gapH(8, tablet: 10, desktop: 12),

          ChipGroup(
            options: conditionOptions,
            selected: conditionsHandled,
            onTap: onConditionTap,
          ),

          r.gapH(20, tablet: 22, desktop: 24),

          const FormLabel(text: 'Age Groups Served'),

          r.gapH(8, tablet: 10, desktop: 12),

          ChipGroup(
            options: ageGroupOptions,
            selected: ageGroups,
            onTap: onAgeGroupTap,
          ),
        ],
      ),
    );
  }
}
