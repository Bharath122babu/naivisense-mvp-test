import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/child.dart';
import '../../../data/models/session.dart';

/// Every still-`scheduled` session that hasn't ended yet, earliest first —
/// from the same already-fetched list (`adminChildSessionsProvider`)
/// every other Overview widget reads, no new provider, no invented field.
/// Used by both [nextUpcomingSession] (just the first one) and the
/// desktop rail's own mini card, so the "what counts as upcoming/current"
/// rule lives in exactly one place — and matches the backend's own
/// `getNextSession` (`end_at: { $gte: now }`), not a stricter one.
///
/// Filters on `endAt`, not `scheduledAt`: a session that has already
/// started but is still in progress (e.g. scheduled 08:01, now 08:02, ends
/// 08:46) is still the current/next session, not a vanished one — the
/// previous `scheduledAt.isAfter(now)` check excluded it the instant its
/// start time passed, which is what made a session the Centre Head had
/// just been told about by the therapist read as "no upcoming session"
/// the moment it actually began.
List<SessionModel> upcomingScheduledSessions(List<SessionModel>? sessions) {
  final now = DateTime.now();
  return (sessions ?? const <SessionModel>[])
      .where((s) => s.status == 'scheduled' && s.endAt.isAfter(now))
      .toList()
    ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
}

/// The earliest still-`scheduled` session in the future. `null` when
/// there is none, which the caller must render as a plain empty state,
/// not a fabricated card.
SessionModel? nextUpcomingSession(List<SessionModel>? sessions) {
  final upcoming = upcomingScheduledSessions(sessions);
  return upcoming.isEmpty ? null : upcoming.first;
}

/// "Next Session" — Overview tab, Session Snapshot direction. Leads on a
/// real, already-loaded fact (`sessions`, the same `AsyncValue` this
/// screen already fetches for `QuickStatsSection`/`SessionHistorySection`)
/// rather than the stat numbers — a plain, quiet line when there's no
/// upcoming session, never a placeholder pretending one exists.
///
/// Approved direction "A: Minimal Match" (see the "Next Session Card
/// Redesign" mockup): the same flat bordered-card language Care Team and
/// Scheduled Sessions already use, plus one new real distinction — a
/// "Live now" state for a session that has started but hasn't ended yet
/// (possible since `upcomingScheduledSessions` now counts a session as
/// current until `endAt`, not just until `scheduledAt`), so the Centre
/// Head can tell "starts soon" apart from "happening right now" at a
/// glance instead of them looking identical.
class NextSessionCard extends StatelessWidget {
  final ChildModel child;
  final AsyncValue<List<SessionModel>> sessions;

  const NextSessionCard({
    super.key,
    required this.child,
    required this.sessions,
  });

  String _therapistName(String therapistId) {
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
    final next = nextUpcomingSession(sessions.valueOrNull);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'NEXT SESSION',
          style: TextStyle(
            fontSize: r.sp(10.5),
            fontWeight: FontWeight.w700,
            letterSpacing: .4,
            color: AppColors.textSecondary,
          ),
        ),
        r.gapH(8, tablet: 9, desktop: 9),
        if (sessions.valueOrNull == null)
          Text(
            sessions.isLoading
                ? 'Loading next session…'
                : 'Session information unavailable. Pull to refresh.',
          )
        else if (next == null)
          Text(
            'No upcoming session scheduled',
            style: TextStyle(
              fontSize: r.sp(12.5),
              color: AppColors.textSecondary,
              fontStyle: FontStyle.italic,
            ),
          )
        else
          _SessionCard(
            r: r,
            session: next,
            therapistName: _therapistName(next.therapistId),
          ),
      ],
    );
  }
}

class _SessionCard extends StatelessWidget {
  final Responsive r;
  final SessionModel session;
  final String therapistName;

  const _SessionCard({
    required this.r,
    required this.session,
    required this.therapistName,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isLive = now.isAfter(session.scheduledAt);
    final accent = isLive ? AppColors.softCoral : AppColors.primaryBlue;
    final modeLabel = session.mode == 'online' ? 'Online' : 'Offline';

    final String pillText;
    if (isLive) {
      pillText = 'Live now';
    } else {
      final isToday = DateUtils.isSameDay(session.scheduledAt, now);
      final dateLabel = isToday
          ? 'Today'
          : AppDateUtils.formatDate(session.scheduledAt);
      pillText = '$dateLabel · ${AppDateUtils.formatTime(session.scheduledAt)}';
    }

    final metaText = isLive
        ? 'Started ${AppDateUtils.formatTime(session.scheduledAt)} · Ends ${AppDateUtils.formatTime(session.endAt)} · $modeLabel · $therapistName'
        : '${session.durationMin} min · $modeLabel · $therapistName';

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(10),
        border: Border.all(color: AppColors.divider),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Left accent stripe — same 3px treatment the card used
            // before, now also the "upcoming vs. live" signal.
            Container(width: 3, color: accent),
            Expanded(
              child: Padding(
                padding: r.allPadding(12, tablet: 13, desktop: 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            session.typeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: r.sp(13, tablet: 13.5, desktop: 14),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        r.gapW(8),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: r.w(7),
                            vertical: r.h(3),
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: .12),
                            borderRadius: r.borderRadius(6),
                          ),
                          child: Text(
                            pillText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: r.sp(9, tablet: 9.5, desktop: 9.5),
                              fontWeight: FontWeight.w700,
                              letterSpacing: .2,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    r.gapH(4),
                    Text(
                      metaText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: r.sp(11, tablet: 11.5, desktop: 12),
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
