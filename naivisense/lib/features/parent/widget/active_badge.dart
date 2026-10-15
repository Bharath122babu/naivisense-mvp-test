import 'package:flutter/material.dart';

import '../../../core/utils/responsive.dart';

class ActiveBadge extends StatelessWidget {
  const ActiveBadge({super.key, required this.r});

  final Responsive r;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: r.symmetricPadding(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.green.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        'Active',
        style: TextStyle(
          color: Colors.green,
          fontSize: r.sp(11),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
