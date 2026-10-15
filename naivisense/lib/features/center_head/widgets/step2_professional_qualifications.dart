import 'package:flutter/material.dart';
import 'package:naivisense/features/center_head/widgets/chip_group.dart';
import 'package:naivisense/features/center_head/widgets/enrollment_section_card.dart';
import 'package:naivisense/features/center_head/widgets/form_label.dart';
import 'package:naivisense/features/center_head/widgets/two_column_row.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

class Step2ProfessionalQualifications extends StatelessWidget {
  final TextEditingController qualificationController;
  final TextEditingController licenseController;
  final TextEditingController organizationController;
  final TextEditingController certificationController;

  final int yearsExperience;
  final ValueChanged<double> onYearsChanged;

  final List<String> workplaceOptions;
  final String workplaceType;
  final ValueChanged<String> onWorkplaceChanged;

  final List<String> certifications;
  final VoidCallback onAddCertification;
  final ValueChanged<String> onRemoveCertification;

  const Step2ProfessionalQualifications({
    super.key,
    required this.qualificationController,
    required this.licenseController,
    required this.organizationController,
    required this.certificationController,
    required this.yearsExperience,
    required this.onYearsChanged,
    required this.workplaceOptions,
    required this.workplaceType,
    required this.onWorkplaceChanged,
    required this.certifications,
    required this.onAddCertification,
    required this.onRemoveCertification,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final professional = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TwoColumnRow(
          left: TextFormField(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            controller: qualificationController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Highest Degree / Qualification *',
              hintText: 'e.g. M.Sc. Speech-Language Pathology',
              prefixIcon: Icon(Icons.menu_book_outlined),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Required' : null,
          ),
          right: TextFormField(
            controller: licenseController,
            decoration: const InputDecoration(
              labelText: 'License / Registration No. (optional)',
              prefixIcon: Icon(Icons.verified_outlined),
            ),
          ),
        ),

        r.gapH(20, tablet: 22, desktop: 24),

        FormLabel(text: 'Years of Experience: $yearsExperience'),

        Slider(
          value: yearsExperience.toDouble(),
          min: 0,
          max: 30,
          divisions: 30,
          activeColor: AppColors.primaryBlue,
          onChanged: onYearsChanged,
        ),
      ],
    );

    final additional = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const FormLabel(text: 'Workplace Type *'),

        r.gapH(8, tablet: 10, desktop: 12),

        ChipGroup(
          options: workplaceOptions,
          selected: {workplaceType},
          single: true,
          onTap: onWorkplaceChanged,
          display: (v) => v[0].toUpperCase() + v.substring(1),
        ),

        r.gapH(20, tablet: 22, desktop: 24),

        TextFormField(
          controller: organizationController,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Organization / Clinic Name (optional)',
            prefixIcon: Icon(Icons.business_outlined),
          ),
        ),

        r.gapH(20, tablet: 22, desktop: 24),

        const FormLabel(text: 'Certifications (add one at a time)'),

        r.gapH(8, tablet: 10, desktop: 12),

        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: certificationController,
                decoration: const InputDecoration(
                  hintText: 'e.g. Certified ABA Therapist',
                ),
              ),
            ),

            r.gapW(8, tablet: 10, desktop: 12),

            TextButton.icon(
              onPressed: onAddCertification,
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
          ],
        ),

        if (certifications.isNotEmpty) ...[
          r.gapH(8, tablet: 10, desktop: 12),

          Wrap(
            spacing: r.w(8, tablet: 10, desktop: 12),
            runSpacing: r.h(8, tablet: 10, desktop: 12),
            children: certifications
                .map(
                  (c) => Chip(
                    label: Text(
                      c,
                      style: TextStyle(
                        fontSize: r.sp(12, tablet: 12.5, desktop: 13),
                      ),
                    ),
                    deleteIconColor: AppColors.textSecondary,
                    onDeleted: () => onRemoveCertification(c),
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );

    // Two cards, always stacked (not side by side on desktop) — the
    // wizard's own content column is already width-capped, so splitting
    // it into two side-by-side cards squeezed each one down to roughly
    // half that (already-narrow) width, and the "Qualification | License"
    // pair *inside* each card split that again — labels like "Highest
    // Degree / Qualification *" had nowhere near enough room and got
    // clipped. Stacking gives each card, and the fields inside it, the
    // full column width instead.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        EnrollmentSectionCard(
          title: 'Professional Details',
          icon: Icons.school_outlined,
          child: professional,
        ),
        r.gapH(16, tablet: 18, desktop: 20),
        EnrollmentSectionCard(
          title: 'Additional Details',
          icon: Icons.info_outline,
          child: additional,
        ),
      ],
    );
  }
}
