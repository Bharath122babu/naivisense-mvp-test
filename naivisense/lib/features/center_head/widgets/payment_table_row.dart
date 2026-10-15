import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/payment.dart';
import 'payment_action_buttons.dart';
import 'payment_status_pill.dart';

/// One row of the Payments data table (desktop: full columns; tablet:
/// `compact` folds Type/Child into the Parent cell and collapses Actions
/// into a kebab menu, matching the approved Direction B mockup at both
/// breakpoints).
class PaymentTableRow extends StatelessWidget {
  final PaymentModel payment;
  final String parentName;
  final String? childName;
  final bool compact;
  final VoidCallback onMarkPaid;
  final VoidCallback onMarkFailed;
  final VoidCallback onRefund;

  const PaymentTableRow({
    super.key,
    required this.payment,
    required this.parentName,
    this.childName,
    this.compact = false,
    required this.onMarkPaid,
    required this.onMarkFailed,
    required this.onRefund,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final amountColor =
        payment.isPaid ||
            payment.status == 'pending' ||
            payment.status == 'failed'
        ? AppColors.primaryBlue
        : AppColors.textSecondary;

    final nameCell = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          parentName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: r.sp(13, tablet: 13.5, desktop: 13.5),
          ),
        ),
        Text(
          compact
              ? '${childName ?? 'No child'} · ${payment.typeLabel}'
              : (childName ?? 'No child linked'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: r.sp(11.5, tablet: 12, desktop: 12),
            color: AppColors.textSecondary,
            fontStyle: childName == null ? FontStyle.italic : FontStyle.normal,
          ),
        ),
      ],
    );

    final amountCell = Text(
      '₹${payment.amountRupees.toStringAsFixed(payment.amountPaise % 100 == 0 ? 0 : 2)}',
      style: TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: r.sp(13.5, tablet: 14, desktop: 14),
        color: amountColor,
      ),
    );

    final statusCell = PaymentStatusPill(
      status: payment.status,
      label: payment.statusLabel,
    );

    final dateCell = Text(
      AppDateUtils.formatDate(payment.createdAt),
      style: TextStyle(
        fontSize: r.sp(12, tablet: 12.5, desktop: 12.5),
        color: AppColors.textSecondary,
      ),
    );

    final actionsCell = PaymentActionButtons(
      payment: payment,
      onMarkPaid: onMarkPaid,
      onMarkFailed: onMarkFailed,
      onRefund: onRefund,
      dense: true,
    );

    if (compact) {
      // Tablet: Parent/Child (with type folded in) | Amount | Status | kebab
      return Container(
        padding: r.symmetricPadding(horizontal: 8, vertical: 12),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            Expanded(flex: 5, child: nameCell),
            r.gapW(8),
            SizedBox(width: r.w(72), child: amountCell),
            r.gapW(8),
            SizedBox(width: r.w(78), child: statusCell),
            r.gapW(4),
            payment.status == 'refunded'
                ? SizedBox(width: r.w(30))
                : PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.more_vert,
                      size: r.icon(18),
                      color: AppColors.textSecondary,
                    ),
                    onSelected: (v) {
                      if (v == 'paid') onMarkPaid();
                      if (v == 'pending') onMarkPaid();
                      if (v == 'failed') onMarkFailed();
                      if (v == 'refund') onRefund();
                    },
                    itemBuilder: (context) => [
                      if (payment.status == 'pending')
                        const PopupMenuItem(
                          value: 'paid',
                          child: Text('Mark paid'),
                        ),
                      if (payment.status == 'failed')
                        const PopupMenuItem(
                          value: 'pending',
                          child: Text('Retry payment'),
                        ),
                      if (payment.status == 'pending')
                        const PopupMenuItem(
                          value: 'failed',
                          child: Text('Mark failed'),
                        ),
                      if (payment.status == 'paid')
                        const PopupMenuItem(
                          value: 'refund',
                          child: Text('Refund'),
                        ),
                    ],
                  ),
          ],
        ),
      );
    }

    // Desktop: Parent/Child | Type | Amount | Status | Date | Actions
    return Container(
      padding: r.symmetricPadding(horizontal: 12, vertical: 14),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: [
          Expanded(flex: 26, child: nameCell),
          Expanded(
            flex: 16,
            child: Text(
              payment.typeLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: r.sp(13),
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(flex: 13, child: amountCell),
          Expanded(flex: 13, child: statusCell),
          Expanded(flex: 14, child: dateCell),
          Expanded(
            flex: 18,
            child: Align(alignment: Alignment.centerRight, child: actionsCell),
          ),
        ],
      ),
    );
  }
}
