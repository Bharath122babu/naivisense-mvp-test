import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import 'parent_stat_card.dart';

/// Parent Home stat row — design §3a/§4b's 4 flat tiles (tasks left /
/// active plans / open alerts / children in your care).
///
/// The old version showed 2 cards, both displaying `childCount` (one
/// mislabeled "Active Plans" while showing the child count). This shows
/// real numbers computed by [ParentHomeScreen]. The design's third tile is
/// "plan adherence %", which needs per-task completion data this app has
/// no read source for (see the approved plan's "Known data gaps") — "Active
/// plans" is shown instead, which is itself real data and fixes the
/// original mislabeled tile.
class ParentStatsSection extends StatelessWidget {
  final int? tasksLeft;
  final int? activePlans;
  final int? openAlerts;

  /// Number of children this parent has. Always shown as the 4th tile —
  /// previously gated to desktop-only, which meant mobile/tablet only
  /// showed 3 of the 4 stats.
  final int? childCount;

  const ParentStatsSection({
    super.key,
    required this.tasksLeft,
    required this.activePlans,
    required this.openAlerts,
    this.childCount,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final cards = [
      ParentStatCard(
        title: 'Tasks left today',
        value: tasksLeft?.toString() ?? '—',
        icon: Icons.checklist_outlined,
        color: AppColors.primaryBlue,
      ),
      ParentStatCard(
        title: 'Active plans',
        value: activePlans?.toString() ?? '—',
        icon: Icons.assignment_outlined,
        color: AppColors.mintGreen,
      ),
      ParentStatCard(
        title: 'Open alert${openAlerts == 1 ? '' : 's'}',
        value: openAlerts?.toString() ?? '—',
        icon: Icons.warning_amber_outlined,
        color: AppColors.softCoral,
      ),
      ParentStatCard(
        title: 'Children in your care',
        value: childCount?.toString() ?? '—',
        icon: Icons.child_care_outlined,
        color: AppColors.mintGreen,
      ),
    ];

    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            cards[i],
          ],
        ],
      );
    }
    if (r.isMobile) {
      // 2-column grid — a single 1x4 row left each card too narrow for its
      // icon + text to fit (the RenderFlex overflow). A plain 2x2
      // Row-of-Rows (not GridView) so each row's height is just whatever
      // its two cards naturally need — no aspect-ratio constraint fighting
      // the taller mobile Column layout in ParentStatCard.
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: cards[0]),
              r.gapW(9),
              Expanded(child: cards[1]),
            ],
          ),
          r.gapH(9),
          Row(
            children: [
              Expanded(child: cards[2]),
              r.gapW(9),
              Expanded(child: cards[3]),
            ],
          ),
        ],
      );
    }

    return Row(
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) r.gapW(16),
          Expanded(child: cards[i]),
        ],
      ],
    );
  }
}
