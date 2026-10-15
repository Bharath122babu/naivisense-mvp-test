import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../providers/verification_provider.dart';

/// One submission row for the Grouped Review Board (Direction A, picked
/// by the user from 2 mockup directions). Replaces the old always-open
/// `VerificationQueueCard` — collapsed by default (avatar, child name,
/// submitted date, two small icon buttons that resolve immediately with
/// no remarks) so many rows fit in a column for fast batch review; a
/// pencil icon expands the row in place to add a remark before
/// approving/rejecting, for the times that's actually wanted. Only real
/// fields (`VerificationItem`'s 6) are shown — no photo, task/meal name,
/// or parent name exists anywhere reachable from this data.
///
/// Manages its own local resolving/error state rather than watching
/// `verificationResolveProvider` reactively — same reasoning
/// `VerificationQueueCard` documented: a shared notifier would make
/// every row show the same spinner the instant any one of them
/// resolved. The notifier still owns the API call and the
/// `verificationListProvider` invalidation.
class VerificationRowCard extends ConsumerStatefulWidget {
  final VerificationItem item;
  final String childName;

  const VerificationRowCard({
    super.key,
    required this.item,
    required this.childName,
  });

  @override
  ConsumerState<VerificationRowCard> createState() =>
      _VerificationRowCardState();
}

class _VerificationRowCardState extends ConsumerState<VerificationRowCard> {
  final _remarksCtrl = TextEditingController();
  bool _expanded = false;
  bool _resolving = false;
  String? _error;

  @override
  void dispose() {
    _remarksCtrl.dispose();
    super.dispose();
  }

  Future<void> _resolve(String status, {String? remarks}) async {
    setState(() {
      _resolving = true;
      _error = null;
    });

    final ok = await ref
        .read(verificationResolveProvider.notifier)
        .resolve(logId: widget.item.logId, status: status, remarks: remarks);

    if (!mounted) return;
    setState(() {
      _resolving = false;
      if (!ok) _error = 'Could not update this submission. Try again.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final item = widget.item;

    final (statusBg, statusFg, statusLabel) = switch (item.status) {
      'approved' => (
        AppColors.mintGreen.withValues(alpha: .14),
        AppColors.mintGreen,
        'Approved',
      ),
      'rejected' => (
        AppColors.softCoral.withValues(alpha: .14),
        AppColors.softCoral,
        'Rejected',
      ),
      _ => (
        AppColors.warmYellow.withValues(alpha: .14),
        AppColors.warmYellow,
        'Pending',
      ),
    };

    final avatar = CircleAvatar(
      radius: r.avatar(14, tablet: 15, desktop: 15),
      backgroundColor: AppColors.primaryBlue.withValues(alpha: .15),
      child: Text(
        widget.childName.isNotEmpty ? widget.childName[0].toUpperCase() : '?',
        style: TextStyle(
          color: AppColors.primaryBlue,
          fontWeight: FontWeight.bold,
          fontSize: r.sp(11.5),
        ),
      ),
    );

    final nameAndDate = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.childName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: r.sp(12.5, tablet: 13, desktop: 13),
            ),
          ),
          Text(
            AppDateUtils.formatDate(item.createdAt),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: r.sp(10.5, tablet: 11, desktop: 11),
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );

    Widget content;

    if (!item.isPending) {
      // Resolved: status + remarks, no actions — same as before.
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              avatar,
              r.gapW(8),
              nameAndDate,
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(8, tablet: 9, desktop: 9),
                  vertical: r.h(3, tablet: 4, desktop: 4),
                ),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: r.borderRadius(7),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusFg,
                    fontWeight: FontWeight.w600,
                    fontSize: r.sp(10.5),
                  ),
                ),
              ),
            ],
          ),
          if (item.remarks != null && item.remarks!.isNotEmpty) ...[
            r.gapH(8),
            Text(
              item.remarks!,
              style: TextStyle(
                fontSize: r.sp(11.5, tablet: 12, desktop: 12),
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
          ],
        ],
      );
    } else if (!_expanded) {
      // Collapsed pending row: quick icon-only approve/reject, no remarks.
      content = Row(
        children: [
          avatar,
          r.gapW(8),
          nameAndDate,
          Tooltip(
            message: 'Add a remark',
            child: InkWell(
              onTap: _resolving ? null : () => setState(() => _expanded = true),
              borderRadius: r.borderRadius(7),
              child: Padding(
                padding: EdgeInsets.all(r.w(4)),
                child: Icon(
                  Icons.edit_note,
                  size: r.icon(17),
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
          r.gapW(4),
          Tooltip(
            message: 'Approve',
            child: InkWell(
              onTap: _resolving ? null : () => _resolve('approved'),
              borderRadius: r.borderRadius(7),
              child: Container(
                width: r.w(26, tablet: 27, desktop: 27),
                height: r.w(26, tablet: 27, desktop: 27),
                decoration: BoxDecoration(
                  color: AppColors.mintGreen,
                  borderRadius: r.borderRadius(7),
                ),
                child: _resolving
                    ? Padding(
                        padding: const EdgeInsets.all(5),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(Icons.check, size: r.icon(14), color: Colors.white),
              ),
            ),
          ),
          r.gapW(6),
          Tooltip(
            message: 'Reject',
            child: InkWell(
              onTap: _resolving ? null : () => _resolve('rejected'),
              borderRadius: r.borderRadius(7),
              child: Container(
                width: r.w(26, tablet: 27, desktop: 27),
                height: r.w(26, tablet: 27, desktop: 27),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.softCoral),
                  borderRadius: r.borderRadius(7),
                ),
                child: Icon(
                  Icons.close,
                  size: r.icon(14),
                  color: AppColors.softCoral,
                ),
              ),
            ),
          ),
        ],
      );
    } else {
      // Expanded: remarks entry + full labeled Approve/Reject.
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              avatar,
              r.gapW(8),
              nameAndDate,
              IconButton(
                onPressed: _resolving
                    ? null
                    : () => setState(() => _expanded = false),
                icon: Icon(
                  Icons.close,
                  size: r.icon(16),
                  color: AppColors.textSecondary,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                tooltip: 'Collapse',
              ),
            ],
          ),
          r.gapH(9),
          TextField(
            controller: _remarksCtrl,
            maxLines: 2,
            enabled: !_resolving,
            style: TextStyle(fontSize: r.sp(12, tablet: 12.5, desktop: 12.5)),
            decoration: InputDecoration(
              hintText: 'Add a remark (optional)',
              isDense: true,
              contentPadding: r.symmetricPadding(horizontal: 10, vertical: 9),
              filled: true,
              fillColor: AppColors.card,
              border: OutlineInputBorder(
                borderRadius: r.borderRadius(9),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          if (_error != null) ...[
            r.gapH(6),
            Text(
              _error!,
              style: TextStyle(color: AppColors.softCoral, fontSize: r.sp(11)),
            ),
          ],
          r.gapH(9),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _resolving
                      ? null
                      : () => _resolve('rejected', remarks: _remarksCtrl.text),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.softCoral,
                    side: BorderSide(
                      color: AppColors.softCoral.withValues(alpha: .4),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: r.borderRadius(9),
                    ),
                    minimumSize: Size(
                      double.infinity,
                      r.h(34, tablet: 36, desktop: 36),
                    ),
                  ),
                  child: Text(
                    'Reject',
                    style: TextStyle(
                      fontSize: r.sp(12, tablet: 12.5, desktop: 12.5),
                    ),
                  ),
                ),
              ),
              r.gapW(8),
              Expanded(
                child: ElevatedButton(
                  onPressed: _resolving
                      ? null
                      : () => _resolve('approved', remarks: _remarksCtrl.text),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.mintGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: r.borderRadius(9),
                    ),
                    minimumSize: Size(
                      double.infinity,
                      r.h(34, tablet: 36, desktop: 36),
                    ),
                  ),
                  child: _resolving
                      ? SizedBox(
                          width: r.icon(15),
                          height: r.icon(15),
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Approve',
                          style: TextStyle(
                            fontSize: r.sp(12, tablet: 12.5, desktop: 12.5),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: r.allPadding(11, tablet: 12, desktop: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(12, tablet: 12, desktop: 12),
        border: Border.all(
          color: item.isPending && _expanded
              ? AppColors.primaryBlue
              : AppColors.divider,
          width: item.isPending && _expanded ? 1.5 : 1,
        ),
      ),
      child: content,
    );
  }
}
