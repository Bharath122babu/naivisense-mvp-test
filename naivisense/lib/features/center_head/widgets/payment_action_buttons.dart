import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/payment.dart';

/// Which status actions apply to a payment — centralized so this logic
/// exists once instead of being duplicated across the desktop table,
/// tablet table, and mobile row widgets.
/// - pending -> Mark Paid + Mark Failed
/// - paid    -> Refund
/// - failed  -> Retry Payment (reset to pending before reconciliation)
/// - refunded -> none (terminal state)
class PaymentActionButtons extends StatelessWidget {
  final PaymentModel payment;
  final VoidCallback onMarkPaid;
  final VoidCallback onMarkFailed;
  final VoidCallback onRefund;
  // Table-row mode: small icon-only circular buttons instead of full
  // labeled buttons, for a dense per-row action column.
  final bool dense;

  const PaymentActionButtons({
    super.key,
    required this.payment,
    required this.onMarkPaid,
    required this.onMarkFailed,
    required this.onRefund,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    if (dense) {
      return switch (payment.status) {
        'pending' => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _IconAction(
              r: r,
              icon: Icons.check,
              color: AppColors.mintGreen,
              filled: true,
              tooltip: 'Mark paid',
              onTap: onMarkPaid,
            ),
            r.gapW(6),
            _IconAction(
              r: r,
              icon: Icons.close,
              color: AppColors.softCoral,
              tooltip: 'Mark failed',
              onTap: onMarkFailed,
            ),
          ],
        ),
        'paid' => _IconAction(
          r: r,
          icon: Icons.replay,
          color: AppColors.textSecondary,
          tooltip: 'Refund',
          onTap: onRefund,
        ),
        'failed' => _IconAction(
          r: r,
          icon: Icons.replay,
          color: AppColors.primaryBlue,
          tooltip: 'Retry payment',
          onTap: onMarkPaid,
        ),
        _ => const SizedBox.shrink(),
      };
    }

    switch (payment.status) {
      case 'pending':
        return Row(
          children: [
            Expanded(
              child: _FilledAction(
                r: r,
                label: 'Mark Paid',
                color: AppColors.mintGreen,
                onTap: onMarkPaid,
              ),
            ),
            r.gapW(8),
            Expanded(
              child: _OutlinedAction(
                r: r,
                label: 'Mark Failed',
                color: AppColors.softCoral,
                onTap: onMarkFailed,
              ),
            ),
          ],
        );

      case 'paid':
        return _OutlinedAction(
          r: r,
          label: 'Refund',
          color: AppColors.textSecondary,
          onTap: onRefund,
          fullWidth: true,
        );

      case 'failed':
        return _OutlinedAction(
          r: r,
          label: 'Retry Payment',
          color: AppColors.mintGreen,
          onTap: onMarkPaid,
          fullWidth: true,
        );

      default:
        return const SizedBox.shrink();
    }
  }
}

class _IconAction extends StatelessWidget {
  final Responsive r;
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;
  final bool filled;

  const _IconAction({
    required this.r,
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    final size = r.w(30, tablet: 32, desktop: 32);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: r.borderRadius(8),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: filled ? color : Colors.transparent,
            border: filled ? null : Border.all(color: color),
            borderRadius: r.borderRadius(8),
          ),
          child: Icon(
            icon,
            size: r.icon(15, tablet: 16, desktop: 16),
            color: filled ? Colors.white : color,
          ),
        ),
      ),
    );
  }
}

class _FilledAction extends StatelessWidget {
  final Responsive r;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _FilledAction({
    required this.r,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: r.h(36, tablet: 38, desktop: 40),
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: r.borderRadius(10)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: r.sp(12, tablet: 12.5, desktop: 13),
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _OutlinedAction extends StatelessWidget {
  final Responsive r;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool fullWidth;

  const _OutlinedAction({
    required this.r,
    required this.label,
    required this.color,
    required this.onTap,
    this.fullWidth = false,
  });

  @override
  Widget build(BuildContext context) {
    final button = SizedBox(
      height: r.h(36, tablet: 38, desktop: 40),
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: r.borderRadius(10)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: r.sp(12, tablet: 12.5, desktop: 13),
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
    return fullWidth ? SizedBox(width: double.infinity, child: button) : button;
  }
}
