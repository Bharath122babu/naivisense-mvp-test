import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/models/diet_plan.dart';
import 'package:naivisense/data/models/alert.dart';
import 'package:naivisense/data/models/attendance_record.dart';
import 'package:naivisense/features/reports/providers/reports_provider.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';

class DesktopChildRail extends StatelessWidget {
  final ChildModel child;
  final AsyncValue<List<SessionModel>> sessions;
  final AsyncValue<List<AlertModel>> alerts;
  final VoidCallback onRefresh;

  const _DesktopChildRail({
    required this.child,
    required this.sessions,
    required this.alerts,
    required this.onRefresh,
  });

  // Same resolution `SessionHistorySection`/`NextSessionCard` already use
  // — `SessionModel` only carries `therapistId`, so the name comes from
  // the already-loaded `child.therapists` list, not a new lookup.
  String _railTherapistName(String therapistId) {
    if (therapistId.isEmpty) return 'Not assigned';
    for (final t in child.therapists) {
      if (t.therapistId == therapistId) {
        if (t.therapistName != null && t.therapistName!.isNotEmpty)
          return t.therapistName!;
        break;
      }
    }
    return therapistId.length <= 8 ? therapistId : therapistId.substring(0, 8);
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    // Same numbers `QuickStatsSection` computes for mobile/tablet, and
    // the same `nextUpcomingSession` this screen's Overview tab already
    // uses — the rail is the Session Snapshot "sticky summary" for
    // desktop, not a second source of truth.
    final totalSessions = sessions.valueOrNull?.length ?? 0;
    final completedSessions =
        sessions.valueOrNull?.where((s) => s.status == 'completed').length ?? 0;
    final openAlerts =
        alerts.valueOrNull?.where((a) => a.status == 'open').length ?? 0;
    final next = nextUpcomingSession(sessions.valueOrNull);

    final (severityLabel, severityColor) = switch (child.severity) {
      'mild' => ('Mild', AppColors.mintGreen),
      'moderate' => ('Moderate', AppColors.warmYellow),
      'severe' => ('Severe', AppColors.softCoral),
      _ => ('Unknown', Colors.grey),
    };

    return Container(
      decoration: const BoxDecoration(gradient: AppColors.centerHeadGradient),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      // Scrollable on its own, independent of the content pane beside it —
      // now that tablet shares this rail too (narrower/shorter viewports
      // than desktop), the identity block + stats + Next Session + the
      // 4-item tab list can genuinely exceed the available height (a long
      // name wrapping, several diagnosis chips, no upcoming session
      // empty-state text all add up) and this `Column` had nothing to do
      // about it but overflow. `Spacer()` is gone with it — it only made
      // sense when the column's height was bounded by its parent; here it
      // would just error/collapse against a scrollable's unbounded height.
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Compact, fixed-footprint icon buttons — the default `BackButton`
            // and `IconButton` 48x48 tap targets (96px together) don't fit
            // the 25%-capped rail's content width at the narrowest supported
            // tablet size (600px screen → ~84px of content here), which is
            // exactly what caused this row to overflow. Shrinking the tap
            // targets (not the rail's percentage budget) is the fix.
            Row(
              children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh, color: Colors.white),
                  onPressed: onRefresh,
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),

            r.gapH(16),

            // Approved "Rich Rail" redesign: avatar sits beside the name/age
            // now, not stacked above it — the "Admin View" badge is gone
            // (it never earned its place, and removing it gives this row
            // room), and this is the same avatar-beside-identity grouping
            // the mobile header already settled on.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 27,
                  backgroundColor: Colors.white.withValues(alpha: .22),
                  child: Text(
                    child.name.isNotEmpty ? child.name[0].toUpperCase() : '?',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                r.gapW(10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        toTitleCase(child.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${child.ageYears} years',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .85),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            r.gapH(12),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: severityColor.withValues(alpha: .22),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    severityLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                ...child.diagnosis.map(
                  (d) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Text(
                      d,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),

            r.gapH(20),

            // Session Snapshot: the rail is desktop's "sticky summary" —
            // same 3 of the 4 Overview numbers (Team is already visible via
            // this screen's own tab rail below) plus Next Session, both
            // already computed above from data this screen already fetches.
            Row(
              children: [
                Expanded(
                  child: RailStat(value: '$totalSessions', label: 'Sessions'),
                ),
                r.gapW(8),
                Expanded(
                  child: RailStat(value: '$completedSessions', label: 'Done'),
                ),
                r.gapW(8),
                Expanded(
                  child: RailStat(value: '$openAlerts', label: 'Alerts'),
                ),
              ],
            ),

            r.gapH(12),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: next == null
                  ? Text(
                      'No upcoming session scheduled',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .85),
                        fontSize: 11.5,
                        fontStyle: FontStyle.italic,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'NEXT SESSION',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .75),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: .4,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          next.typeLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${AppDateUtils.formatDate(next.scheduledAt)} · ${AppDateUtils.formatTime(next.scheduledAt)}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .85),
                            fontSize: 11,
                          ),
                        ),
                        // Duration + mode — the rail's own Next Session card
                        // previously left these out even though the fuller
                        // Overview-tab version already showed them; same
                        // real `SessionModel` fields either way.
                        Text(
                          '${next.durationMin} min · ${next.mode == 'online' ? 'Online' : 'Offline'}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .85),
                            fontSize: 11,
                          ),
                        ),
                        Text(
                          _railTherapistName(next.therapistId),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .85),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
            ),

            r.gapH(16),

            const _DesktopTabRail(),

            r.gapH(16),
          ],
        ),
      ),
    );
  }
}

class DesktopTabRail extends StatelessWidget {
  const _DesktopTabRail();

  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < _tabs.length; i++)
              RailItem(
                tab: _tabs[i],
                selected: controller.index == i,
                onTap: () => controller.animateTo(i),
              ),
          ],
        );
      },
    );
  }
}

/// One compact on-gradient stat tile for the desktop rail's Session
/// Snapshot summary — visually distinct from `QuickStatsSection`'s own
/// tiles (that widget is designed for a white/bordered surface, not a
/// translucent-on-purple one) but the same numbers.
class RailStat extends StatelessWidget {
  final String value;
  final String label;

  const RailStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: Colors.white.withValues(alpha: .8),
              fontSize: 6.5,
              fontWeight: FontWeight.w700,
              letterSpacing: .3,
            ),
          ),
        ],
      ),
    );
  }
}

class RailItem extends StatelessWidget {
  final Tab tab;
  final bool selected;
  final VoidCallback onTap;

  const RailItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white.withValues(alpha: .18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            IconTheme(
              data: const IconThemeData(color: Colors.white, size: 18),
              child: tab.icon!,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tab.text!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
