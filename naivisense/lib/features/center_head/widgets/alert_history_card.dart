import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/models/alert.dart';
import 'package:naivisense/data/repositories/alerts_repository.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../providers/center_head_provider.dart';

/// Functional fix only (no visual redesign): adds a Resolve action for
/// unresolved alerts, using the existing `AlertsRepository.resolveAlert()`
/// method (already implemented, already calls `PATCH /alerts/:id` with
/// exactly the shape `UpdateAlertSchema` expects — no repository or
/// backend change needed). Self-contained (`ConsumerStatefulWidget`) so
/// `AlertsSection` above it stays unchanged: on success this invalidates
/// `adminChildAlertsProvider(alert.childId)`, which is already the same
/// provider `AlertsSection`/`AdminChildReportScreen` watch, so the list
/// refetches and this card simply stops rendering the Resolve action
/// once the refreshed alert comes back with `status: 'resolved'`.
class AlertHistoryCard extends ConsumerStatefulWidget {
  final AlertModel alert;

  const AlertHistoryCard({super.key, required this.alert});

  @override
  ConsumerState<AlertHistoryCard> createState() => _AlertHistoryCardState();
}

class _AlertHistoryCardState extends ConsumerState<AlertHistoryCard> {
  bool _resolving = false;
  String? _error;

  Future<void> _confirmResolve() async {
    final controller = TextEditingController();
    final r = Responsive(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'Resolve alert',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: r.sp(18)),
        ),
        content: TextField(
          controller: controller,
          maxLines: 3,
          maxLength: 2000,
          decoration: const InputDecoration(
            hintText: 'Resolution note (optional)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Resolve'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _resolving = true;
      _error = null;
    });

    try {
      await ref
          .read(alertsRepositoryProvider)
          .resolveAlert(
            widget.alert.id,
            resolutionNote: controller.text.trim(),
          );

      if (!mounted) return;
      ref.invalidate(adminChildAlertsProvider(widget.alert.childId));
      // The provider refetch above will rebuild this card (or remove it,
      // depending on sort order) with the resolved status — no local
      // state flip needed on success, just clear the in-flight flag in
      // case this instance survives the rebuild.
      setState(() => _resolving = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _resolving = false;
        _error = 'Could not resolve alert. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final alert = widget.alert;

    final (sevLabel, sevColor) = switch (alert.severity) {
      'high' => ('High', AppColors.softCoral),
      'critical' => ('Critical', const Color(0xFFB00020)),
      'medium' => ('Medium', AppColors.warmYellow),
      _ => ('Low', AppColors.mintGreen),
    };

    final (statColor, statLabel) = switch (alert.status) {
      'resolved' => (AppColors.mintGreen, 'Resolved'),
      'seen' => (AppColors.primaryBlue, 'Seen'),
      _ => (AppColors.softCoral, 'Open'),
    };

    final canResolve = alert.status != 'resolved';

    return Container(
      padding: r.allPadding(13, tablet: 16, desktop: 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 16),
        border: Border.all(
          color: alert.status == 'open'
              ? sevColor.withValues(alpha: 0.3)
              : AppColors.divider,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(9, tablet: 10, desktop: 10),
                  vertical: r.h(4, tablet: 5, desktop: 5),
                ),
                decoration: BoxDecoration(
                  color: sevColor.withValues(alpha: .14),
                  borderRadius: r.borderRadius(8),
                ),
                child: Text(
                  sevLabel,
                  style: TextStyle(
                    color: sevColor,
                    fontWeight: FontWeight.w600,
                    fontSize: r.sp(11),
                  ),
                ),
              ),

              r.gapW(8, tablet: 10, desktop: 10),

              Expanded(
                child: Text(
                  alert.typeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: r.sp(13.5, tablet: 14.5, desktop: 15),
                  ),
                ),
              ),

              r.gapW(8),

              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.w(9, tablet: 10, desktop: 10),
                  vertical: r.h(4, tablet: 5, desktop: 5),
                ),
                decoration: BoxDecoration(
                  color: statColor.withValues(alpha: 0.14),
                  borderRadius: r.borderRadius(8),
                ),
                child: Text(
                  statLabel,
                  style: TextStyle(
                    fontSize: r.sp(11, tablet: 12, desktop: 12.5),
                    fontWeight: FontWeight.w600,
                    color: statColor,
                  ),
                ),
              ),
            ],
          ),

          r.gapH(8, tablet: 9, desktop: 10),

          Text(
            alert.description,
            style: TextStyle(
              fontSize: r.sp(12.5, tablet: 13.5, desktop: 14),
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),

          r.gapH(6, tablet: 7, desktop: 8),

          Row(
            children: [
              Icon(
                Icons.schedule,
                size: r.icon(12, tablet: 13, desktop: 13),
                color: AppColors.textSecondary,
              ),
              r.gapW(4),
              Text(
                AppDateUtils.formatDate(alert.createdAt),
                style: TextStyle(
                  fontSize: r.sp(11, tablet: 12, desktop: 12.5),
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),

          if (canResolve) ...[
            r.gapH(10, tablet: 11, desktop: 12),
            Align(
              alignment: Alignment.centerRight,
              child: _resolving
                  ? SizedBox(
                      width: r.w(16),
                      height: r.w(16),
                      child: const CircularProgressIndicator(strokeWidth: 2),
                    )
                  : OutlinedButton.icon(
                      onPressed: _confirmResolve,
                      icon: Icon(Icons.check_circle_outline, size: r.icon(16)),
                      label: Text(
                        'Resolve',
                        style: TextStyle(fontSize: r.sp(12.5)),
                      ),
                    ),
            ),
            if (_error != null) ...[
              r.gapH(4),
              Text(
                _error!,
                style: TextStyle(
                  color: AppColors.softCoral,
                  fontSize: r.sp(11.5),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
