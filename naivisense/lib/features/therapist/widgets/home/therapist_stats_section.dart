import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/data/repositories/verification_repository.dart';
import 'package:naivisense/features/parent/widget/parent_stat_card.dart';

/// Therapist Home stat row — matches `ParentStatsSection`'s exact shape
/// (mobile 2×2, tablet/desktop a single row) and reuses `ParentStatCard`
/// directly rather than duplicating it (the same cross-feature-reuse
/// pattern already used for `domain_score_row.dart` in the Assessment
/// turn) — it's a pure presentational widget with no Parent-specific
/// logic, so this is a read-only import, not a copy.
///
/// Takes the same raw `AsyncValue`s the header already watches (rather
/// than pre-computed counts) and derives its own 4 numbers the same way
/// `TherapistHomeHeader` derives "today"/"notes owed" — an in-memory
/// `.where().length` over an already-loaded list, not an extra fetch, so
/// deriving it independently in each widget (matching this codebase's
/// existing pattern, e.g. `TodaySessions` re-filtering "today" itself)
/// costs nothing and keeps each section self-contained.
class TherapistStatsSection extends StatelessWidget {
  final AsyncValue<List<ChildModel>> children;
  final AsyncValue<List<SessionModel>> sessions;
  final AsyncValue<int> notesOwed;
  final AsyncValue<List<VerificationItem>> pending;
  final DateTime? now;

  const TherapistStatsSection({
    super.key,
    required this.children,
    required this.sessions,
    required this.notesOwed,
    required this.pending,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final childCount = children.valueOrNull?.length ?? 0;
    final allSessions = sessions.valueOrNull ?? const <SessionModel>[];
    final pendingCount = pending.valueOrNull?.length ?? 0;

    final now = this.now ?? DateTime.now();
    final todayCount = allSessions.where((s) {
      final d = s.scheduledAt;
      return d.year == now.year && d.month == now.month && d.day == now.day;
    }).length;
    final notesOwedCount = notesOwed.valueOrNull;

    final cards = [
      ParentStatCard(
        title: 'Sessions remaining today',
        value: sessions.hasValue && !sessions.hasError && !sessions.isLoading
            ? todayCount.toString()
            : '—',
        icon: Icons.event_note_outlined,
        color: AppColors.primaryBlue,
      ),
      ParentStatCard(
        title: 'Children assigned',
        value: children.hasValue && !children.hasError && !children.isLoading
            ? childCount.toString()
            : '—',
        icon: Icons.child_care_outlined,
        color: AppColors.mintGreen,
      ),
      ParentStatCard(
        title: 'Note${notesOwedCount == 1 ? '' : 's'} owed',
        value: notesOwed.hasValue && !notesOwed.hasError && !notesOwed.isLoading
            ? notesOwedCount.toString()
            : '—',
        icon: Icons.edit_note_outlined,
        color: AppColors.warning,
      ),
      ParentStatCard(
        title: 'Log${pendingCount == 1 ? '' : 's'} to verify',
        value: pending.hasValue && !pending.hasError && !pending.isLoading
            ? pendingCount.toString()
            : '—',
        icon: Icons.fact_check_outlined,
        color: AppColors.softCoral,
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
      // 2-column grid — a single 1x4 row leaves each card too narrow for
      // its icon + text (RenderFlex overflow), same reasoning as
      // ParentStatsSection's own mobile layout.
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
