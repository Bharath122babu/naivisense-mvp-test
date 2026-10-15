import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

enum EnrollmentType { child, therapist, parent }

extension EnrollmentTypeLabel on EnrollmentType {
  String get label => switch (this) {
    EnrollmentType.child => 'Child',
    EnrollmentType.therapist => 'Therapist',
    EnrollmentType.parent => 'Parent',
  };

  Color get color => switch (this) {
    EnrollmentType.child => AppColors.centerHeadGradient.colors.first, // purple
    EnrollmentType.therapist => AppColors.primaryBlue,
    EnrollmentType.parent => const Color(
      0xFF2AAD7E,
    ), // parentGradient's darker green
  };
}

/// One normalized row for the unified Manage Enrollments table — a
/// child, therapist or parent, whichever `type` says. `sourceId` is the
/// real backend id used for edit/delete/restore calls; `details` is the
/// row's one-line secondary text (parent name + therapist count for a
/// child, specialization for a therapist, linked-child count for a
/// parent).
class ManageEnrollmentEntry {
  final String id;
  final EnrollmentType type;
  final String name;
  final String details;
  final DateTime? deletedAt;

  const ManageEnrollmentEntry({
    required this.id,
    required this.type,
    required this.name,
    required this.details,
    this.deletedAt,
  });

  /// Days left in the Recycle Bin before the 30-day auto-purge — null
  /// when not deleted.
  int? get daysLeft {
    final at = deletedAt;
    if (at == null) return null;
    final elapsed = DateTime.now().difference(at).inDays;
    return (30 - elapsed).clamp(0, 30);
  }
}

/// One row of the Manage Enrollments table — desktop (full columns),
/// `compact` (tablet: search+dropdown bar above, Details column folded
/// away) or `mobile` (stacked card) — same dual/triple-mode idiom
/// `PaymentTableRow` already uses for its own breakpoints.
class ManageEnrollmentRow extends StatelessWidget {
  final ManageEnrollmentEntry entry;
  final bool compact;
  final bool mobile;
  final VoidCallback? onResendInvite;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onRestore;

  const ManageEnrollmentRow({
    super.key,
    required this.entry,
    this.compact = false,
    this.mobile = false,
    this.onResendInvite,
    required this.onEdit,
    required this.onDelete,
    required this.onRestore,
  });

  bool get _isDeleted => entry.deletedAt != null;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final avatar = _avatar(r);
    final typeBadge = _typeBadge(r);

    if (mobile) {
      return Container(
        padding: r.allPadding(13),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.divider),
          borderRadius: r.borderRadius(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            avatar,
            r.gapW(11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: r.sp(13.5),
                      color: _isDeleted
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                      decoration: _isDeleted
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  Text(
                    _isDeleted ? _deletedSubtitle() : entry.details,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: r.sp(11),
                      color: AppColors.textSecondary,
                    ),
                  ),
                  r.gapH(4),
                  _isDeleted ? _countdownChip(r) : typeBadge,
                ],
              ),
            ),
            r.gapW(8),
            _actions(r),
          ],
        ),
      );
    }

    final nameCell = Row(
      children: [
        avatar,
        r.gapW(10),
        Expanded(
          child: Text(
            entry.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: r.sp(13.5),
              color: _isDeleted
                  ? AppColors.textSecondary
                  : AppColors.textPrimary,
              decoration: _isDeleted ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
      ],
    );

    if (compact) {
      return Container(
        padding: r.symmetricPadding(horizontal: 10, vertical: 12),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            Expanded(flex: 40, child: nameCell),
            SizedBox(width: r.w(90), child: typeBadge),
            r.gapW(6),
            _actions(r),
          ],
        ),
      );
    }

    // Desktop: Name | Type | Details/Deleted-when | Status/Time-left | Actions
    return Container(
      padding: r.symmetricPadding(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: [
          Expanded(flex: 26, child: nameCell),
          Expanded(flex: 12, child: typeBadge),
          Expanded(
            flex: _isDeleted ? 22 : 24,
            child: Text(
              _isDeleted ? _deletedSubtitle() : entry.details,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: r.sp(12.5),
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            flex: 20,
            child: _isDeleted
                ? _countdownChip(r)
                : Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFF2AAD7E),
                          shape: BoxShape.circle,
                        ),
                      ),
                      r.gapW(6),
                      Text(
                        'Active',
                        style: TextStyle(
                          fontSize: r.sp(11.5),
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF2AAD7E),
                        ),
                      ),
                    ],
                  ),
          ),
          Expanded(
            flex: 16,
            child: Align(alignment: Alignment.centerRight, child: _actions(r)),
          ),
        ],
      ),
    );
  }

  String _deletedSubtitle() {
    final at = entry.deletedAt!;
    final d = DateTime(at.year, at.month, at.day);
    return 'Deleted ${d.day}/${d.month}/${d.year}';
  }

  Widget _avatar(Responsive r) {
    final diameter = r.avatar(17, tablet: 17, desktop: 17) * 2;
    final color = _isDeleted ? AppColors.textSecondary : entry.type.color;
    return Container(
      width: diameter,
      height: diameter,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _isDeleted ? AppColors.card : color.withValues(alpha: .12),
        border: _isDeleted ? Border.all(color: AppColors.divider) : null,
      ),
      child: Text(
        entry.name.isEmpty ? '?' : entry.name[0].toUpperCase(),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: r.sp(13),
        ),
      ),
    );
  }

  Widget _typeBadge(Responsive r) {
    return Container(
      padding: r.symmetricPadding(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: (_isDeleted ? AppColors.textSecondary : entry.type.color)
            .withValues(alpha: .10),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        entry.type.label,
        maxLines: 1,
        style: TextStyle(
          fontSize: r.sp(11),
          fontWeight: FontWeight.w600,
          color: _isDeleted ? AppColors.textSecondary : entry.type.color,
        ),
      ),
    );
  }

  Widget _countdownChip(Responsive r) {
    final left = entry.daysLeft ?? 0;
    final Color color = left <= 6
        ? AppColors.softCoral
        : (left <= 14 ? const Color(0xFFC99A1E) : const Color(0xFF2AAD7E));
    final icon = left <= 6
        ? Icons.warning_amber_rounded
        : (left <= 14
              ? Icons.hourglass_bottom_rounded
              : Icons.check_circle_outline);
    return Container(
      padding: r.symmetricPadding(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(30),
      ),
      // `Flexible` + ellipsis, not a bare `Text` — this chip sits in a
      // fixed-flex table cell (real, reproducible overflow caught by a
      // widget test at 1280px: "30 days left" didn't fit the desktop
      // Status column's share) — this keeps it a graceful truncation
      // instead of a hard render overflow at any width.
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: r.icon(12), color: color),
          r.gapW(4),
          Flexible(
            child: Text(
              '$left ${left == 1 ? 'day' : 'days'} left',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: r.sp(10.5),
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actions(Responsive r) {
    if (_isDeleted) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onRestore,
            borderRadius: r.borderRadius(8),
            child: Container(
              padding: r.symmetricPadding(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.centerHeadGradient.colors.first,
                borderRadius: r.borderRadius(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.restore, size: r.icon(14), color: Colors.white),
                  r.gapW(5),
                  Text(
                    'Restore',
                    style: TextStyle(
                      fontSize: r.sp(11.5),
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onResendInvite != null)
          _iconBtn(r, Icons.link, AppColors.primaryBlue, onResendInvite!),
        _iconBtn(r, Icons.edit_outlined, AppColors.primaryBlue, onEdit),
        r.gapW(6),
        _iconBtn(r, Icons.delete_outline, AppColors.softCoral, onDelete),
      ],
    );
  }

  Widget _iconBtn(
    Responsive r,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: r.borderRadius(8),
      child: Container(
        width: r.w(30),
        height: r.h(30),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.divider),
          borderRadius: r.borderRadius(8),
        ),
        child: Icon(icon, size: r.icon(15), color: color),
      ),
    );
  }
}
