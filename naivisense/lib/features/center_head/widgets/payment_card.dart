import 'package:flutter/material.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/models/payment.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import 'payment_action_buttons.dart';
import 'payment_status_pill.dart';

/// Mobile row for the Payments list (Direction B / Data Table Admin —
/// same information the desktop table shows, in a compact row shape).
/// Now needs the resolved parent/child *names* (the model only carries
/// ids) and the two new status actions besides Mark Paid.
class PaymentCard extends StatelessWidget {
  final PaymentModel payment;
  final String parentName;
  final String? childName;
  final VoidCallback onMarkPaid;
  final VoidCallback onMarkFailed;
  final VoidCallback onRefund;

  const PaymentCard({
    super.key,
    required this.payment,
    required this.parentName,
    this.childName,
    required this.onMarkPaid,
    required this.onMarkFailed,
    required this.onRefund,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final hasActions = payment.status != 'refunded';

    return Container(
      margin: EdgeInsets.only(bottom: r.h(10, tablet: 12, desktop: 14)),
      padding: r.allPadding(13, tablet: 16, desktop: 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      parentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: r.sp(13.5, tablet: 14.5, desktop: 15),
                      ),
                    ),
                    Text(
                      '${childName ?? 'No child linked'} · ${payment.typeLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: r.sp(11.5, tablet: 12.5, desktop: 13),
                        color: AppColors.textSecondary,
                        fontStyle: childName == null
                            ? FontStyle.italic
                            : FontStyle.normal,
                      ),
                    ),
                  ],
                ),
              ),
              r.gapW(8),
              PaymentStatusPill(
                status: payment.status,
                label: payment.statusLabel,
              ),
            ],
          ),

          r.gapH(9, tablet: 10, desktop: 11),

          Row(
            children: [
              Text(
                '₹${payment.amountRupees.toStringAsFixed(payment.amountPaise % 100 == 0 ? 0 : 2)}',
                style: TextStyle(
                  fontSize: r.sp(17, tablet: 19, desktop: 20),
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryBlue,
                ),
              ),
              const Spacer(),
              Text(
                AppDateUtils.formatDate(payment.createdAt),
                style: TextStyle(
                  fontSize: r.sp(11.5, tablet: 12.5, desktop: 13),
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),

          if (payment.notes != null && payment.notes!.isNotEmpty) ...[
            r.gapH(7, tablet: 8, desktop: 9),
            Text(
              payment.notes!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: r.sp(11.5, tablet: 12.5, desktop: 13),
                color: AppColors.textSecondary,
              ),
            ),
          ],

          if (hasActions) ...[
            r.gapH(11, tablet: 12, desktop: 13),
            PaymentActionButtons(
              payment: payment,
              onMarkPaid: onMarkPaid,
              onMarkFailed: onMarkFailed,
              onRefund: onRefund,
            ),
          ],
        ],
      ),
    );
  }
}
