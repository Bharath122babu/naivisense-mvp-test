import 'package:flutter/material.dart';

import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;

/// No activity-feed endpoint exists anywhere in the backend today (no
/// `/activity`, `/audit-log`, or similar route reachable by centre_head —
/// confirmed, not assumed). Per the task's own instruction, this shows a
/// clean, honest empty state instead of inventing recent-activity rows —
/// same `EmptyWidget` idiom already used for every other empty list in
/// this app, not a bespoke "coming soon" banner.
class RecentActivitySection extends StatelessWidget {
  const RecentActivitySection({super.key});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Recent Activity',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontSize: r.sp(18, tablet: 20, desktop: 22),
            fontWeight: FontWeight.w700,
          ),
        ),

        r.gapH(12, tablet: 14, desktop: 16),

        const sw.EmptyWidget(
          message: 'Activity history is not available yet',
          icon: Icons.history_outlined,
        ),
      ],
    );
  }
}
