import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

/// Matches the approved "DeleteConfirm" mockup exactly — reused for all
/// 3 entity types (child/therapist/parent), parameterized by name. Makes
/// the 30-day soft-delete behavior explicit so a Centre Head never
/// mistakes this for an immediate, permanent delete.
Future<bool> showDeleteConfirmDialog(
  BuildContext context, {
  required String name,
  required String entityLabel, // 'child' | 'therapist' | 'parent'
}) async {
  final r = Responsive(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: r.borderRadius(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: r.allPadding(24, tablet: 26, desktop: 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: r.w(52),
                height: r.h(52),
                decoration: BoxDecoration(
                  color: AppColors.softCoral.withValues(alpha: .14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.softCoral,
                  size: r.icon(24),
                ),
              ),
              r.gapH(16),
              Text(
                'Delete $name?',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: r.sp(17, tablet: 18, desktop: 18),
                ),
              ),
              r.gapH(8),
              Text(
                'This removes $name from your active roster. Their profile, session history and reports won\'t be lost right away.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: r.sp(13, tablet: 13.5, desktop: 13.5),
                  height: 1.45,
                ),
              ),
              r.gapH(14),
              Container(
                padding: r.allPadding(12, tablet: 14, desktop: 14),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: r.borderRadius(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.access_time_rounded,
                      size: r.icon(16),
                      color: AppColors.textSecondary,
                    ),
                    r.gapW(8),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: r.sp(12),
                            height: 1.4,
                          ),
                          children: const [
                            TextSpan(
                              text: 'Moves to Recently Deleted for 30 days. ',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            TextSpan(
                              text:
                                  'You can restore this profile any time from there. After 30 days it\'s permanently and automatically deleted.',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              r.gapH(20),
              // Column, not a Row — "Move to Recently Deleted" doesn't
              // fit next to "Cancel" on one line at this dialog's width
              // without either truncating or overflowing (confirmed by a
              // real RenderFlex overflow at 390-420px), so the primary
              // action gets its own full-width row with Cancel below it,
              // same as a standard mobile-friendly confirm dialog layout.
              Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.softCoral,
                        padding: r.symmetricPadding(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: r.borderRadius(10),
                        ),
                      ),
                      child: Text(
                        'Move to Recently Deleted',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: r.sp(13.5),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  r.gapH(8),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: r.sp(13.5),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return result ?? false;
}
