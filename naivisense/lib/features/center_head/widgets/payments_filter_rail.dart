import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import 'payment_status_pill.dart';
import 'payments_filter_bar.dart'
    show kPaymentStatusFilters, kPaymentTypeFilters;

const kPaymentDatePresets = <String, String>{
  'all': 'All time',
  '30d': 'Last 30 days',
  '7d': 'Last 7 days',
};

/// Desktop-only persistent left filter rail for the payments table:
/// search, a status list with live counts, a type list, and a date-range
/// preset — all filtering the already-fetched list client-side (no new
/// query param). Selection is single-select per group (rendered as
/// checkbox-styled rows per the approved mockup, functioning like radio
/// buttons — matches `PaymentsScreen`'s single `_statusFilter`/
/// `_typeFilter`/`_datePreset` state).
class PaymentsFilterRail extends StatelessWidget {
  final String query;
  final ValueChanged<String> onQueryChanged;
  final String statusFilter;
  final ValueChanged<String> onStatusChanged;
  final String typeFilter;
  final ValueChanged<String> onTypeChanged;
  final String datePreset;
  final ValueChanged<String> onDatePresetChanged;
  final Map<String, int> statusCounts;

  const PaymentsFilterRail({
    super.key,
    required this.query,
    required this.onQueryChanged,
    required this.statusFilter,
    required this.onStatusChanged,
    required this.typeFilter,
    required this.onTypeChanged,
    required this.datePreset,
    required this.onDatePresetChanged,
    required this.statusCounts,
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
      // The rail's content (search + status list + type list + date
      // preset) can be taller than the available height on shorter
      // desktop viewports — scrolls independently instead of overflowing
      // rather than trying to shrink to fit every possible window size.
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label(r, 'Search'),
            r.gapH(8),
            TextField(
              onChanged: onQueryChanged,
              decoration: InputDecoration(
                hintText: 'Parent or child',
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
            _label(r, 'Status'),
            r.gapH(10),
            for (final entry in kPaymentStatusFilters.entries)
              _checkRow(
                r,
                label: entry.value,
                selected: statusFilter == entry.key,
                color: entry.key == 'all'
                    ? AppColors.textPrimary
                    : PaymentStatusPill.colorFor(entry.key),
                count: statusCounts[entry.key],
                onTap: () => onStatusChanged(entry.key),
              ),

            r.gapH(20),
            _label(r, 'Type'),
            r.gapH(10),
            for (final entry in kPaymentTypeFilters.entries)
              _checkRow(
                r,
                label: entry.value,
                selected: typeFilter == entry.key,
                color: AppColors.textPrimary,
                onTap: () => onTypeChanged(entry.key),
              ),

            r.gapH(20),
            _label(r, 'Date'),
            r.gapH(10),
            DropdownButtonHideUnderline(
              child: Container(
                width: double.infinity,
                padding: r.symmetricPadding(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.divider),
                  borderRadius: r.borderRadius(9),
                ),
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: datePreset,
                  onChanged: (v) => onDatePresetChanged(v ?? 'all'),
                  items: kPaymentDatePresets.entries
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(
                            e.value,
                            style: TextStyle(fontSize: r.sp(12.5)),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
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

  Widget _checkRow(
    Responsive r, {
    required String label,
    required bool selected,
    required Color color,
    int? count,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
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
            if (count != null)
              Text(
                '$count',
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
