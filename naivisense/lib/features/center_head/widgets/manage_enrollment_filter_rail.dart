import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import 'manage_enrollment_row.dart';

/// Desktop-only persistent left filter rail for the Manage Enrollments
/// table — search + a Type list (All/Children/Therapists/Parents) with
/// live counts, same shape as `PaymentsFilterRail`. Single-select, filters
/// the already-fetched roster client-side.
class ManageEnrollmentFilterRail extends StatelessWidget {
  final String query;
  final ValueChanged<String> onQueryChanged;
  final EnrollmentType? typeFilter; // null = All
  final ValueChanged<EnrollmentType?> onTypeChanged;
  final Map<EnrollmentType?, int> counts;

  const ManageEnrollmentFilterRail({
    super.key,
    required this.query,
    required this.onQueryChanged,
    required this.typeFilter,
    required this.onTypeChanged,
    required this.counts,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Container(
      width: 220,
      padding: r.allPadding(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.divider),
        borderRadius: r.borderRadius(16),
      ),
      // Scrolls independently on a shorter desktop viewport instead of
      // overflowing — same safety `PaymentsFilterRail` already applies
      // to its own rail content.
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label(r, 'Search'),
            r.gapH(8),
            TextField(
              onChanged: onQueryChanged,
              decoration: InputDecoration(
                hintText: 'Name, parent, specialization',
                prefixIcon: Icon(Icons.search, size: r.icon(16)),
                isDense: true,
                contentPadding: r.symmetricPadding(horizontal: 10, vertical: 9),
                border: OutlineInputBorder(
                  borderRadius: r.borderRadius(9),
                  borderSide: const BorderSide(color: AppColors.divider),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: r.borderRadius(9),
                  borderSide: const BorderSide(color: AppColors.divider),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: r.borderRadius(9),
                  borderSide: const BorderSide(
                    color: AppColors.primaryBlue,
                    width: 1.5,
                  ),
                ),
              ),
              style: TextStyle(fontSize: r.sp(12.5)),
            ),
            r.gapH(20),
            _label(r, 'Type'),
            r.gapH(10),
            _typeRow(r, null, 'All', AppColors.textPrimary),
            _typeRow(
              r,
              EnrollmentType.child,
              'Children',
              EnrollmentType.child.color,
            ),
            _typeRow(
              r,
              EnrollmentType.therapist,
              'Therapists',
              EnrollmentType.therapist.color,
            ),
            _typeRow(
              r,
              EnrollmentType.parent,
              'Parents',
              EnrollmentType.parent.color,
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(Responsive r, String text) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: r.sp(11),
      fontWeight: FontWeight.w700,
      color: AppColors.textSecondary,
      letterSpacing: .4,
    ),
  );

  Widget _typeRow(
    Responsive r,
    EnrollmentType? type,
    String label,
    Color color,
  ) {
    final selected = typeFilter == type;
    return InkWell(
      onTap: () => onTypeChanged(type),
      borderRadius: r.borderRadius(6),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: r.h(5)),
        child: Row(
          children: [
            Container(
              width: 15,
              height: 15,
              decoration: BoxDecoration(
                color: selected ? color : Colors.transparent,
                border: Border.all(
                  color: selected ? color : AppColors.divider,
                  width: 1.5,
                ),
                borderRadius: r.borderRadius(4),
              ),
              child: selected
                  ? const Icon(Icons.check, size: 11, color: Colors.white)
                  : null,
            ),
            r.gapW(8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: r.sp(12.5),
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Text(
              '${counts[type] ?? 0}',
              style: TextStyle(
                fontSize: r.sp(11.5),
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
