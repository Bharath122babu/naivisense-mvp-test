import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/center_head/widgets/section_title.dart';

/// Bordered card wrapper for one enrollment-wizard step/section, matching
/// the design language already established across Dashboard/Children/
/// Therapist/Parent Management/Payments/Profile (`AppColors.surface` +
/// `AppColors.divider` border, rounded corners). Enrollment steps
/// previously rendered their content directly on the page background
/// with no containment at all — this is purely a visual wrapper; it does
/// not touch any field, validator, or submission logic.
class EnrollmentSectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const EnrollmentSectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Container(
      width: double.infinity,
      padding: r.allPadding(12, tablet: 14, desktop: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(12, tablet: 13, desktop: 14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(text: title, icon: icon),
          r.gapH(10, tablet: 11, desktop: 12),
          child,
        ],
      ),
    );
  }
}
