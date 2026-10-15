import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';

/// One place for the payment status -> color mapping, reused by the
/// payments table/rows, the filter rail's status counts, and the Record
/// Payment form's receipt preview. `refunded` has no existing app color
/// (only paid/pending/failed were handled before this task) — picked a
/// muted gray-blue, distinct from the 3 semantic colors already in use,
/// since a refund is a closed/neutral state rather than a warning.
class PaymentStatusPill extends StatelessWidget {
  static const Color refundedColor = Color(0xFF8B95A6);

  final String status;
  final String label;

  const PaymentStatusPill({
    super.key,
    required this.status,
    required this.label,
  });

  static Color colorFor(String status) => switch (status) {
    'paid' => AppColors.mintGreen,
    'failed' => AppColors.softCoral,
    'refunded' => refundedColor,
    _ => AppColors.warmYellow,
  };

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final color = colorFor(status);
    // AppColors.warmYellow is quite pale to use directly as text color
    // (low contrast on its own 14%-alpha chip) — the approved mockup
    // used this darker shade for the Pending pill's text specifically,
    // keeping the pale yellow only as the chip background.
    final textColor = status == 'pending' ? const Color(0xFFC99A1E) : color;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: r.w(9, tablet: 10, desktop: 10),
        vertical: r.h(3, tablet: 4, desktop: 4),
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: r.borderRadius(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: r.sp(11, tablet: 12, desktop: 12.5),
          fontWeight: FontWeight.w600,
          color: textColor,
        ),
      ),
    );
  }
}
