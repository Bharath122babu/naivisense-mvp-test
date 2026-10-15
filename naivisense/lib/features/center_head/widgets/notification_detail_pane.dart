import 'package:flutter/material.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/models/notification.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import 'notification_row.dart' show notificationTypeMeta;

/// Desktop-only detail panel for the Notifications master-detail layout
/// — the whole point of Direction B: the full `body` renders here
/// untruncated (the old single-card inbox clipped it at `maxLines: 4`).
class NotificationDetailPane extends StatelessWidget {
  final NotificationModel notification;
  final VoidCallback onMarkRead;

  const NotificationDetailPane({
    super.key,
    required this.notification,
    required this.onMarkRead,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final (icon, color) = notificationTypeMeta(notification.type);

    return Container(
      padding: r.allPadding(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.divider),
        borderRadius: r.borderRadius(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: r.w(40),
                height: r.w(40),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .14),
                  borderRadius: r.borderRadius(11),
                ),
                child: Icon(icon, size: r.icon(20), color: color),
              ),
              r.gapW(12),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(9),
                  vertical: r.h(4),
                ),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: r.borderRadius(7),
                ),
                child: Text(
                  notification.typeLabel,
                  style: TextStyle(
                    fontSize: r.sp(11),
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          r.gapH(16),
          Text(
            notification.title,
            style: TextStyle(fontSize: r.sp(19), fontWeight: FontWeight.w800),
          ),
          r.gapH(12),
          Text(
            notification.body,
            style: TextStyle(
              fontSize: r.sp(13.5),
              color: AppColors.textSecondary,
              height: 1.6,
            ),
          ),
          r.gapH(14),
          Text(
            AppDateUtils.formatDate(notification.createdAt),
            style: TextStyle(
              fontSize: r.sp(11.5),
              color: AppColors.textSecondary,
            ),
          ),
          if (!notification.read) ...[
            const Spacer(),
            const Divider(color: AppColors.divider, height: 1),
            r.gapH(14),
            SizedBox(
              width: double.infinity,
              height: r.h(44),
              child: ElevatedButton(
                onPressed: onMarkRead,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.centerHeadGradient.colors.first,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: r.borderRadius(11),
                  ),
                ),
                child: Text(
                  'Mark as Read',
                  style: TextStyle(
                    fontSize: r.sp(13.5),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
