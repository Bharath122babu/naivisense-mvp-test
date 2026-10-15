import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/shared/widgets/app_toast.dart';

/// Which of a session card's real states it's in right now — drives the
/// border/badge and which single primary action set is shown. This is a
/// purely derived display concept (no new backend field): `completed` and
/// `cancelled` come straight from `session.status`; `now` / `notesOwed` /
/// `scheduled` further split the `scheduled` status using `scheduledAt`
/// and `endAt`, both of which the model already carries.
enum _CardState { now, notesOwed, scheduled, completed, cancelled }

/// Whether a session is "notes owed": it ended and the therapist never
/// moved it out of `scheduled` (no notes submitted, never cancelled).
/// Shared with the Home dashboard header, which counts these across all
/// of a therapist's sessions for its "Notes owed" stat pill — kept here,
/// alongside [SessionCard]'s own state logic, so the two never diverge.
bool isNotesOwed(SessionModel session, {DateTime? now}) =>
    session.status == 'scheduled' &&
    (now ?? DateTime.now()).isAfter(session.endAt);

class _StateVisuals {
  final Color border;
  final double borderWidth;
  final Color badgeBg;
  final Color badgeFg;
  final String badgeLabel;

  const _StateVisuals({
    required this.border,
    required this.borderWidth,
    required this.badgeBg,
    required this.badgeFg,
    required this.badgeLabel,
  });
}

class SessionCard extends StatelessWidget {
  final SessionModel session;
  final String childName;
  final VoidCallback onNotes;
  final VoidCallback? onEdit;

  /// Opens the child's profile — only meaningful for a not-yet-started
  /// session, where "Add Notes" isn't yet the useful action.
  final VoidCallback? onOpenChild;

  const SessionCard({
    super.key,
    required this.session,
    required this.childName,
    required this.onNotes,
    this.onEdit,
    this.onOpenChild,
  });

  bool get _hasMeeting =>
      session.meetingLink != null && session.meetingLink!.trim().isNotEmpty;

  _CardState get _state {
    switch (session.status) {
      case 'completed':
        return _CardState.completed;
      case 'cancelled':
        return _CardState.cancelled;
      default:
        if (DateTime.now().isBefore(session.scheduledAt)) {
          return _CardState.scheduled;
        }
        if (isNotesOwed(session)) return _CardState.notesOwed;
        return _CardState.now;
    }
  }

  _StateVisuals _visuals(_CardState state) {
    switch (state) {
      case _CardState.now:
        return _StateVisuals(
          border: AppColors.primaryBlue,
          borderWidth: 2,
          badgeBg: AppColors.primaryBlue.withValues(alpha: .12),
          badgeFg: AppColors.primaryBlue,
          badgeLabel: 'Now',
        );
      case _CardState.notesOwed:
        return _StateVisuals(
          border: AppColors.warmYellow,
          borderWidth: 1,
          badgeBg: AppColors.warmYellow.withValues(alpha: .2),
          badgeFg: AppColors.warmYellow,
          badgeLabel: 'Notes owed',
        );
      case _CardState.scheduled:
        return _StateVisuals(
          border: AppColors.divider,
          borderWidth: 1,
          badgeBg: AppColors.textSecondary.withValues(alpha: .10),
          badgeFg: AppColors.textSecondary,
          badgeLabel: 'Scheduled',
        );
      case _CardState.completed:
        return _StateVisuals(
          border: AppColors.divider,
          borderWidth: 1,
          badgeBg: AppColors.mintGreen.withValues(alpha: .12),
          badgeFg: AppColors.mintGreen,
          badgeLabel: 'Completed',
        );
      case _CardState.cancelled:
        return _StateVisuals(
          border: AppColors.divider,
          borderWidth: 1,
          badgeBg: AppColors.softCoral.withValues(alpha: .12),
          badgeFg: AppColors.softCoral,
          badgeLabel: 'Cancelled',
        );
    }
  }

  Future<void> _openMeeting(BuildContext context) async {
    if (!_hasMeeting) return;

    try {
      final uri = Uri.parse(session.meetingLink!);

      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (!context.mounted) return;
        AppToast.showError(context, 'Unable to open Google Meet link');
      }
    } catch (_) {
      if (!context.mounted) return;
      AppToast.showError(context, 'Invalid Google Meet link');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final state = _state;
    final visuals = _visuals(state);
    final isDimmed = state == _CardState.completed;

    return Opacity(
      opacity: isDimmed ? .88 : 1,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(r.w(15, tablet: 16, desktop: 16)),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: r.borderRadius(16, tablet: 16, desktop: 16),
          border: Border.all(color: visuals.border, width: visuals.borderWidth),
        ),
        child: r.isMobile
            ? _mobileLayout(context, r, state, visuals)
            : _desktopLayout(context, r, state, visuals),
      ),
    );
  }

  Widget _desktopLayout(
    BuildContext context,
    Responsive r,
    _CardState state,
    _StateVisuals visuals,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _sessionInfo(context, r)),
            r.gapW(12),
            _StateBadge(visuals: visuals),
          ],
        ),
        r.gapH(12),
        _actions(context, r, state),
      ],
    );
  }

  Widget _mobileLayout(
    BuildContext context,
    Responsive r,
    _CardState state,
    _StateVisuals visuals,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _sessionInfo(context, r)),
            r.gapW(12),
            _StateBadge(visuals: visuals),
          ],
        ),
        r.gapH(12),
        _actions(context, r, state),
      ],
    );
  }

  /// Exactly one contextual action set per state, matching the approved
  /// design. Nothing here removes a capability: "Add Notes" for any
  /// session — regardless of state — remains reachable from the child's
  /// Session History, unchanged; this only decides which single action is
  /// worth surfacing on the Home "Today's Sessions" card itself.
  Widget _actions(BuildContext context, Responsive r, _CardState state) {
    switch (state) {
      case _CardState.now:
        final buttons = <Widget>[
          if (_hasMeeting)
            FilledButton.icon(
              onPressed: () => _openMeeting(context),
              icon: const FaIcon(FontAwesomeIcons.google, size: 16),
              label: const Text('Join Meet'),
            ),
          if (onEdit != null)
            OutlinedButton.icon(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Edit'),
            ),
        ];
        if (buttons.isEmpty) return const SizedBox.shrink();
        return Wrap(spacing: 8, runSpacing: 8, children: buttons);

      case _CardState.notesOwed:
        return SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: onNotes,
            icon: const Icon(Icons.note_alt_outlined, size: 18),
            label: const Text('Write notes'),
          ),
        );

      case _CardState.scheduled:
        final buttons = <Widget>[
          if (onOpenChild != null)
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onOpenChild,
                icon: const Icon(Icons.person_outline, size: 18),
                label: const Text('Open child'),
              ),
            ),
          if (onEdit != null)
            OutlinedButton.icon(
              onPressed: onEdit,
              icon: const Icon(Icons.event_repeat, size: 18),
              label: const Text('Reschedule'),
            ),
        ];
        if (buttons.isEmpty) return const SizedBox.shrink();
        return Row(
          children: [
            for (var i = 0; i < buttons.length; i++) ...[
              if (i > 0) r.gapW(8),
              buttons[i],
            ],
          ],
        );

      case _CardState.completed:
      case _CardState.cancelled:
        return const SizedBox.shrink();
    }
  }

  Widget _sessionInfo(BuildContext context, Responsive r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          childName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: r.sp(15, tablet: 16, desktop: 17),
          ),
        ),

        r.gapH(6),

        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _InfoChip(icon: Icons.psychology_outlined, text: session.typeLabel),

            _InfoChip(
              icon: Icons.schedule,
              text: AppDateUtils.formatTime(session.scheduledAt),
            ),

            _InfoChip(
              icon: Icons.timelapse,
              text: '${session.durationMin} min',
            ),

            if (_hasMeeting) _GoogleMeetChip(r: r),
            if (session.calendarSyncMessage != null)
              _InfoChip(icon: Icons.sync, text: session.calendarSyncMessage!),
          ],
        ),
      ],
    );
  }
}

class _StateBadge extends StatelessWidget {
  final _StateVisuals visuals;

  const _StateBadge({required this.visuals});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: visuals.badgeBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        visuals.badgeLabel,
        style: TextStyle(
          color: visuals.badgeFg,
          fontWeight: FontWeight.w600,
          fontSize: 11.5,
        ),
      ),
    );
  }
}

class _GoogleMeetChip extends StatelessWidget {
  final Responsive r;

  const _GoogleMeetChip({required this.r});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: r.w(8, tablet: 10),
        vertical: r.h(5, tablet: 6),
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const FaIcon(FontAwesomeIcons.google, size: 14, color: Colors.green),
          r.gapW(5),
          Text(
            'Google Meet',
            style: TextStyle(fontSize: r.sp(12, tablet: 13, desktop: 14)),
          ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoChip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: r.w(8, tablet: 10),
        vertical: r.h(5, tablet: 6),
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: r.icon(14, tablet: 15, desktop: 16),
            color: AppColors.primaryBlue,
          ),
          r.gapW(5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: r.sp(12, tablet: 13, desktop: 14)),
            ),
          ),
        ],
      ),
    );
  }
}
