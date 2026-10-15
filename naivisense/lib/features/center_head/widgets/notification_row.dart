import 'package:flutter/material.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/models/notification.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

/// Icon + tint shared by the list row and the detail pane, so both
/// render a notification's type identically.
(IconData, Color) notificationTypeMeta(String type) => switch (type) {
  'session_reminder' => (Icons.event_note_outlined, AppColors.primaryBlue),
  'alert_raised' => (
    Icons.notifications_active_outlined,
    AppColors.centerHeadGradient.colors.first,
  ),
  'plan_updated' => (Icons.assignment_outlined, AppColors.mintGreen),
  'review_published' => (Icons.rate_review_outlined, AppColors.warmYellow),
  _ => (Icons.info_outline, AppColors.textSecondary),
};

/// One row of the Notifications master-detail list (Direction B, picked
/// by the user from 2 mockup directions). Serves both breakpoint
/// behaviors with the same widget:
/// - Desktop: `selected` highlights the row as the one shown in the
///   separate detail pane; tapping selects it. `expanded` stays false —
///   the full body lives in that pane instead, never truncated.
/// - Tablet/mobile: `expanded` shows the full body + date + Mark as
///   Read inline (no separate pane fits); tapping toggles it.
class NotificationRow extends StatelessWidget {
  final NotificationModel notification;
  final bool selected;
  final bool expanded;
  final VoidCallback? onTap;
  final VoidCallback? onMarkRead;

  const NotificationRow({
    super.key,
    required this.notification,
    this.selected = false,
    this.expanded = false,
    this.onTap,
    this.onMarkRead,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final unread = !notification.read;
    final (icon, color) = notificationTypeMeta(notification.type);
    const accent = AppColors.centerHeadGradient;

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: r.allPadding(13, tablet: 14, desktop: 14),
        decoration: BoxDecoration(
          color: selected
              ? accent.colors.first.withValues(alpha: .06)
              : Colors.transparent,
          border: unread
              ? Border(left: BorderSide(color: accent.colors.first, width: 3))
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (unread) ...[
                  Container(
                    width: r.w(7),
                    height: r.w(7),
                    margin: EdgeInsets.only(top: r.h(6)),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.colors.first,
                    ),
                  ),
                  r.gapW(8),
                ],
                Container(
                  width: r.w(28, tablet: 30, desktop: 30),
                  height: r.w(28, tablet: 30, desktop: 30),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .14),
                    borderRadius: r.borderRadius(9),
                  ),
                  child: Icon(
                    icon,
                    size: r.icon(15, tablet: 16, desktop: 16),
                    color: color,
                  ),
                ),
                r.gapW(9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        notification.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: unread
                              ? FontWeight.w700
                              : FontWeight.w600,
                          fontSize: r.sp(13, tablet: 13.5, desktop: 13.5),
                        ),
                      ),
                      if (!expanded) ...[
                        r.gapH(2),
                        Text(
                          notification.body,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: r.sp(11.5, tablet: 12, desktop: 12),
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                r.gapW(6),
                Text(
                  AppDateUtils.formatDate(notification.createdAt),
                  style: TextStyle(
                    fontSize: r.sp(10.5, tablet: 11, desktop: 11),
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),

            if (expanded) ...[
              r.gapH(9),
              Padding(
                padding: EdgeInsets.only(
                  left: r.w(37, tablet: 39, desktop: 39),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      notification.body,
                      style: TextStyle(
                        fontSize: r.sp(12, tablet: 12.5, desktop: 12.5),
                        color: AppColors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                    if (unread) ...[
                      r.gapH(10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton(
                          onPressed: onMarkRead,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: accent.colors.first,
                            side: BorderSide(
                              color: accent.colors.first.withValues(alpha: .4),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: r.borderRadius(9),
                            ),
                          ),
                          child: Text(
                            'Mark as Read',
                            style: TextStyle(
                              fontSize: r.sp(12, tablet: 12.5, desktop: 12.5),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
