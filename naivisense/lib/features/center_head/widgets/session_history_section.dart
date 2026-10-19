import 'package:flutter/material.dart';
import '../../sessions/session_hub.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import 'empty_card.dart';
import 'loading_card.dart';
import 'section_header.dart';
import 'session_history_card.dart';

/// "Everything Visible" (Session History redesign, Variant 1, approved
/// over 2 other directions/variants). The old layout rendered every
/// session as a fully-expanded `SessionHistoryCard` in one long list —
/// fine for a handful of sessions, but a real child's history (Achin has
/// 27) turns that into a long scroll with nothing collapsed. This keeps
/// the exact same "show everything" card content, just made collapsible:
///
/// - Mobile: an accordion — each row's header (type/date/status) stays
///   visible, tapping toggles the body (chips + notes); the most recent
///   session starts open.
/// - Tablet/desktop: a master-detail split — a compact selectable list on
///   the left, the selected session's full `SessionHistoryCard` on the
///   right (same pattern already established by the Therapist role's own
///   session history, `session_history_section.dart` there).
class SessionHistorySection extends StatefulWidget {
  final ChildModel child;
  final AsyncValue<List<SessionModel>> sessions;

  const SessionHistorySection({
    super.key,
    required this.child,
    required this.sessions,
  });

  @override
  State<SessionHistorySection> createState() => _SessionHistorySectionState();
}

class _SessionHistorySectionState extends State<SessionHistorySection> {
  // Tablet/desktop only — which row's full detail shows on the right.
  // Mobile's accordion state lives inside each `SessionHistoryCard`
  // itself (no per-row fetch here to coordinate, unlike the Therapist
  // side's notes-provider-backed version).
  String? _selectedId;

  String _therapistName(String therapistId) {
    if (therapistId.isEmpty) return 'Not assigned';
    for (final t in widget.child.therapists) {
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

    final list = widget.sessions.valueOrNull ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Recent sessions (${list.length} shown)',
          icon: Icons.history,
        ),

        SessionHistoryButton(childId: widget.child.id),
        r.gapH(12, tablet: 14, desktop: 16),

        widget.sessions.when(
          loading: () => const LoadingCard(),

          error: (e, _) => const EmptyCard(message: 'Could not load sessions'),

          data: (sessions) {
            if (sessions.isEmpty) {
              return const EmptyCard(message: 'No sessions yet');
            }

            final sorted = [...sessions]
              ..sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));

            if (r.isMobile) {
              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: sorted.length,
                separatorBuilder: (_, _) => r.gapH(8, tablet: 10, desktop: 12),
                itemBuilder: (_, i) => SessionHistoryCard(
                  session: sorted[i],
                  therapistName: _therapistName(sorted[i].therapistId),
                  collapsible: true,
                  initiallyOpen: i == 0,
                ),
              );
            }

            _selectedId ??= sorted.first.id;
            final selected = sorted.firstWhere(
              (s) => s.id == _selectedId,
              orElse: () => sorted.first,
            );

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      for (final s in sorted)
                        Padding(
                          padding: EdgeInsets.only(bottom: r.h(8)),
                          child: _CompactSessionTile(
                            session: s,
                            selected: s.id == selected.id,
                            onTap: () => setState(() => _selectedId = s.id),
                          ),
                        ),
                    ],
                  ),
                ),

                r.gapW(18, tablet: 18, desktop: 24),

                Expanded(
                  flex: 3,
                  child: SessionHistoryCard(
                    key: ValueKey(selected.id),
                    session: selected,
                    therapistName: _therapistName(selected.therapistId),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Tablet/desktop's left-column list tile — type, date, status badge, and
/// a highlighted border when it's the one shown in the detail pane.
class _CompactSessionTile extends StatelessWidget {
  final SessionModel session;
  final bool selected;
  final VoidCallback onTap;

  const _CompactSessionTile({
    required this.session,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final visuals = sessionStatusVisuals(session);

    return InkWell(
      onTap: onTap,
      borderRadius: r.borderRadius(12),
      child: Container(
        width: double.infinity,
        padding: r.allPadding(11, tablet: 12, desktop: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: r.borderRadius(12),
          border: Border.all(
            color: selected ? AppColors.primaryBlue : AppColors.divider,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    session.typeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: r.sp(12.5, tablet: 13, desktop: 13.5),
                    ),
                  ),
                  r.gapH(2),
                  Text(
                    AppDateUtils.formatDate(session.scheduledAt),
                    style: TextStyle(
                      fontSize: r.sp(11, tablet: 11.5, desktop: 12),
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            r.gapW(6),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: r.w(7, tablet: 8, desktop: 8),
                vertical: r.h(3, tablet: 4, desktop: 4),
              ),
              decoration: BoxDecoration(
                color: visuals.color.withValues(alpha: 0.14),
                borderRadius: r.borderRadius(7),
              ),
              child: Text(
                visuals.label,
                style: TextStyle(
                  fontSize: r.sp(9.5, tablet: 10, desktop: 10.5),
                  fontWeight: FontWeight.w600,
                  color: visuals.color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
