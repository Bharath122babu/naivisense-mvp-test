import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import 'payment_status_pill.dart';

const kPaymentStatusFilters = <String, String>{
  'all': 'All',
  'pending': 'Pending',
  'paid': 'Paid',
  'failed': 'Failed',
  'refunded': 'Refunded',
};

const kPaymentTypeFilters = <String, String>{
  'all': 'All',
  'session_fee': 'Session Fee',
  'subscription': 'Subscription',
  'assessment_fee': 'Assessment Fee',
  'other': 'Other',
};

/// Search + status + type filters, shared by tablet (inline row + a type
/// dropdown) and mobile (search bar + a horizontally-scrolling chip row,
/// with type folded into the same chip row) — same fields, laid out per
/// the approved Direction B mockup at each breakpoint.
class PaymentsFilterBar extends StatelessWidget {
  final String query;
  final ValueChanged<String> onQueryChanged;
  final String statusFilter;
  final ValueChanged<String> onStatusChanged;
  final String typeFilter;
  final ValueChanged<String> onTypeChanged;
  final bool compact;

  const PaymentsFilterBar({
    super.key,
    required this.query,
    required this.onQueryChanged,
    required this.statusFilter,
    required this.onStatusChanged,
    required this.typeFilter,
    required this.onTypeChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final searchField = TextField(
      onChanged: onQueryChanged,
      decoration: InputDecoration(
        hintText: 'Search parent or child',
        prefixIcon: Icon(Icons.search, size: r.icon(19)),
        isDense: true,
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: r.symmetricPadding(horizontal: 14, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: r.borderRadius(11),
          borderSide: const BorderSide(color: AppColors.divider),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: r.borderRadius(11),
          borderSide: const BorderSide(color: AppColors.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: r.borderRadius(11),
          borderSide: const BorderSide(
            color: AppColors.primaryBlue,
            width: 1.5,
          ),
        ),
      ),
      style: TextStyle(fontSize: r.sp(13, tablet: 13.5, desktop: 13.5)),
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          searchField,
          r.gapH(10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry in kPaymentStatusFilters.entries) ...[
                  _statusChip(r, entry.key, entry.value),
                  r.gapW(6),
                ],
                for (final entry in kPaymentTypeFilters.entries.skip(1)) ...[
                  _typeChip(r, entry.key, entry.value),
                  r.gapW(6),
                ],
              ],
            ),
          ),
        ],
      );
    }

    // Tablet: a single Status dropdown (not one chip per status) — 5
    // separate chips plus a Type dropdown don't fit at 768px alongside a
    // usable search field.
    return Row(
      children: [
        Expanded(child: searchField),
        r.gapW(8),
        _statusDropdown(r),
        r.gapW(8),
        _typeDropdown(r),
      ],
    );
  }

  Widget _statusChip(Responsive r, String value, String label) {
    final selected = statusFilter == value;
    final color = value == 'all'
        ? AppColors.primaryBlue
        : PaymentStatusPill.colorFor(value);

    return InkWell(
      onTap: () => onStatusChanged(value),
      borderRadius: r.borderRadius(10),
      child: Container(
        height: r.h(34, tablet: 38, desktop: 40),
        padding: EdgeInsets.symmetric(
          horizontal: r.w(12, tablet: 13, desktop: 14),
        ),
        decoration: BoxDecoration(
          color: selected
              ? (value == 'all'
                    ? AppColors.primaryBlue
                    : color.withValues(alpha: .14))
              : AppColors.surface,
          border: selected && value != 'all'
              ? null
              : Border.all(color: AppColors.divider),
          borderRadius: r.borderRadius(10),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: r.sp(12, tablet: 12.5, desktop: 13),
            fontWeight: FontWeight.w600,
            color: selected
                ? (value == 'all' ? Colors.white : color)
                : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _typeChip(Responsive r, String value, String label) {
    final selected = typeFilter == value;
    return InkWell(
      onTap: () => onTypeChanged(selected ? 'all' : value),
      borderRadius: r.borderRadius(10),
      child: Container(
        height: r.h(34, tablet: 38, desktop: 40),
        padding: EdgeInsets.symmetric(
          horizontal: r.w(12, tablet: 13, desktop: 14),
        ),
        decoration: BoxDecoration(
          color: selected ? AppColors.card : AppColors.surface,
          border: Border.all(
            color: selected ? AppColors.textPrimary : AppColors.divider,
          ),
          borderRadius: r.borderRadius(10),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: r.sp(12, tablet: 12.5, desktop: 13),
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _statusDropdown(Responsive r) {
    return DropdownButtonHideUnderline(
      child: Container(
        height: r.h(34, tablet: 38, desktop: 40),
        width: r.w(130, tablet: 140, desktop: 150),
        padding: EdgeInsets.symmetric(
          horizontal: r.w(10, tablet: 12, desktop: 12),
        ),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.divider),
          borderRadius: r.borderRadius(10),
        ),
        child: DropdownButton<String>(
          value: statusFilter,
          isExpanded: true,
          onChanged: (v) => onStatusChanged(v ?? 'all'),
          items: kPaymentStatusFilters.entries
              .map(
                (e) => DropdownMenuItem(
                  value: e.key,
                  child: Text(
                    'Status: ${e.value}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: r.sp(12.5)),
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  Widget _typeDropdown(Responsive r) {
    return DropdownButtonHideUnderline(
      child: Container(
        height: r.h(34, tablet: 38, desktop: 40),
        width: r.w(140, tablet: 150, desktop: 160),
        padding: EdgeInsets.symmetric(
          horizontal: r.w(10, tablet: 12, desktop: 12),
        ),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.divider),
          borderRadius: r.borderRadius(10),
        ),
        child: DropdownButton<String>(
          value: typeFilter,
          isExpanded: true,
          onChanged: (v) => onTypeChanged(v ?? 'all'),
          items: kPaymentTypeFilters.entries
              .map(
                (e) => DropdownMenuItem(
                  value: e.key,
                  child: Text(
                    'Type: ${e.value}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: r.sp(12.5)),
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}
