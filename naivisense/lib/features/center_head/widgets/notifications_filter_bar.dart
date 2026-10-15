import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

/// All/Unread plus one chip per real `NotificationType` — the same 5
/// values `NotificationModel.typeLabel` already maps
/// (`lib/data/models/notification.dart`), so no new label strings are
/// invented here.
const kNotificationFilters = <String, String>{
  'all': 'All',
  'unread': 'Unread',
  'session_reminder': 'Session Reminder',
  'alert_raised': 'Alert Raised',
  'plan_updated': 'Plan Updated',
  'review_published': 'Review Published',
  'general': 'General',
};

/// Gmail-style search (title + body substring — the only honest way to
/// "search by child/parent/therapist name": `NotificationModel` has no
/// such reference field, a name only ever appears inside the free text)
/// plus a single-select filter row. Both purely client-side over the
/// already-fetched list, no backend change.
class NotificationsFilterBar extends StatelessWidget {
  final String query;
  final ValueChanged<String> onQueryChanged;
  final String filter;
  final ValueChanged<String> onFilterChanged;

  const NotificationsFilterBar({
    super.key,
    required this.query,
    required this.onQueryChanged,
    required this.filter,
    required this.onFilterChanged,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    const accent = AppColors.centerHeadGradient;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          onChanged: onQueryChanged,
          decoration: InputDecoration(
            hintText: 'Search notifications',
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
              borderSide: BorderSide(color: accent.colors.first, width: 1.5),
            ),
          ),
          style: TextStyle(fontSize: r.sp(13, tablet: 13.5, desktop: 13.5)),
        ),
        r.gapH(10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final entry in kNotificationFilters.entries) ...[
                _chip(r, accent, entry.key, entry.value),
                r.gapW(6),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _chip(
    Responsive r,
    LinearGradient accent,
    String value,
    String label,
  ) {
    final selected = filter == value;
    return InkWell(
      onTap: () => onFilterChanged(value),
      borderRadius: r.borderRadius(9),
      child: Container(
        height: r.h(34, tablet: 36, desktop: 36),
        padding: EdgeInsets.symmetric(
          horizontal: r.w(12, tablet: 13, desktop: 13),
        ),
        decoration: BoxDecoration(
          color: selected ? accent.colors.first : AppColors.surface,
          border: selected ? null : Border.all(color: AppColors.divider),
          borderRadius: r.borderRadius(9),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: r.sp(12, tablet: 12.5, desktop: 12.5),
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
