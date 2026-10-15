import 'package:flutter/material.dart';
import 'package:naivisense/core/utils/date_utils.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/session.dart';
import 'notes_row.dart';

/// Maps a session to its status badge color/label — including a "Today"
/// special case for a still-upcoming session scheduled today (compares
/// the real `scheduledAt` against `DateTime.now()`, not a separate flag).
/// Mirrors the Therapist side's own `sessionStatusVisuals` naming/shape.
({Color color, String label}) sessionStatusVisuals(SessionModel session) {
  final now = DateTime.now();
  final isToday =
      session.status == 'scheduled' &&
      session.scheduledAt.year == now.year &&
      session.scheduledAt.month == now.month &&
      session.scheduledAt.day == now.day;

  if (isToday) return (color: AppColors.primaryBlue, label: 'Today');

  return switch (session.status) {
    'completed' => (color: AppColors.mintGreen, label: 'Completed'),
    'cancelled' => (color: AppColors.softCoral, label: 'Cancelled'),
    _ => (color: AppColors.warmYellow, label: 'Scheduled'),
  };
}

/// "Everything Visible" (Session History redesign, Variant 1): header
/// (type, date+time, status badge) plus therapist/duration/mode chips and
/// full session notes (mood, scores, activities, what-worked/didn't-work/
/// homework) when present — the same complete content the old
/// always-expanded list showed for every row at once.
///
/// [collapsible] (default `false`, unchanged behavior) keeps the header
/// and body both always visible — used for the tablet/desktop detail
/// pane, where a row is already selected so there's nothing left to
/// toggle. `SessionHistorySection` sets it `true` for the mobile
/// accordion: the header stays visible as the tap target, and only the
/// body (chips + notes) collapses. [initiallyOpen] seeds the accordion's
/// starting state (the section opens the most recent session by default).
class SessionHistoryCard extends StatefulWidget {
  final SessionModel session;
  final String therapistName;
  final bool collapsible;
  final bool initiallyOpen;

  const SessionHistoryCard({
    super.key,
    required this.session,
    required this.therapistName,
    this.collapsible = false,
    this.initiallyOpen = true,
  });

  @override
  State<SessionHistoryCard> createState() => _SessionHistoryCardState();
}

class _SessionHistoryCardState extends State<SessionHistoryCard> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _open = widget.initiallyOpen;
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final session = widget.session;
    final visuals = sessionStatusVisuals(session);
    final modeLabel = session.mode == 'online' ? 'Online' : 'In-Person';

    final header = Row(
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
                  fontWeight: FontWeight.w700,
                  fontSize: r.sp(13.5, tablet: 14.5, desktop: 15),
                ),
              ),
              r.gapH(2, tablet: 3, desktop: 3),
              Text(
                '${AppDateUtils.formatDate(session.scheduledAt)} · ${AppDateUtils.formatTime(session.scheduledAt)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: r.sp(11.5, tablet: 12.5, desktop: 13),
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),

        r.gapW(8, tablet: 10, desktop: 12),

        Container(
          padding: EdgeInsets.symmetric(
            horizontal: r.w(9, tablet: 10, desktop: 10),
            vertical: r.h(4, tablet: 5, desktop: 5),
          ),
          decoration: BoxDecoration(
            color: visuals.color.withValues(alpha: 0.14),
            borderRadius: r.borderRadius(8),
          ),
          child: Text(
            visuals.label,
            style: TextStyle(
              fontSize: r.sp(11, tablet: 12, desktop: 12.5),
              fontWeight: FontWeight.w600,
              color: visuals.color,
            ),
          ),
        ),

        if (widget.collapsible) ...[
          r.gapW(4),
          AnimatedRotation(
            turns: _open ? .5 : 0,
            duration: const Duration(milliseconds: 220),
            child: Icon(
              Icons.keyboard_arrow_down,
              size: r.icon(18),
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        r.gapH(10, tablet: 11, desktop: 12),

        Wrap(
          spacing: r.w(6, tablet: 8, desktop: 8),
          runSpacing: r.h(6, tablet: 6, desktop: 6),
          children: [
            _InfoChip(
              icon: Icons.person_outline,
              label: widget.therapistName,
              r: r,
            ),
            _InfoChip(
              icon: Icons.timer_outlined,
              label: '${session.durationMin} min',
              r: r,
            ),
            _InfoChip(icon: Icons.videocam_outlined, label: modeLabel, r: r),
          ],
        ),

        if (session.notes != null) ...[
          Divider(height: r.h(16, tablet: 18, desktop: 20)),
          NotesRow(notes: session.notes!),
        ] else if (session.status == 'completed') ...[
          r.gapH(8, tablet: 9, desktop: 10),
          Text(
            'No notes recorded for this session.',
            style: TextStyle(
              fontSize: r.sp(11.5, tablet: 12.5, desktop: 13),
              color: AppColors.textSecondary,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ],
    );

    return Container(
      padding: r.allPadding(13, tablet: 16, desktop: 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(14, tablet: 16, desktop: 16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          widget.collapsible
              ? InkWell(
                  onTap: () => setState(() => _open = !_open),
                  child: header,
                )
              : header,
          if (widget.collapsible)
            ClipRect(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _open ? body : const SizedBox(width: double.infinity),
              ),
            )
          else
            body,
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Responsive r;

  const _InfoChip({required this.icon, required this.label, required this.r});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: r.w(8, tablet: 9, desktop: 9),
        vertical: r.h(4, tablet: 4, desktop: 4),
      ),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: r.icon(12, tablet: 13, desktop: 13),
            color: AppColors.textSecondary,
          ),
          r.gapW(4),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: r.w(110, tablet: 130, desktop: 140),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: r.sp(10.5, tablet: 11, desktop: 11.5),
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
