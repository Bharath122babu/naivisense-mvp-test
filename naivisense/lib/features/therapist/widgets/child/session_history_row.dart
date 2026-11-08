import 'package:naivisense/core/utils/appointment_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/widgets/child/notes_preview.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/child.dart';
import '../../../../data/models/session.dart';
import '../../screens/session_notes_screen.dart';

/// Maps a session's status to the same chip color/label used in both the
/// mobile expand-in-place header (11c) and the desktop split-view list
/// (11d).
({Color color, String label}) sessionStatusVisuals(String status) =>
    switch (status) {
      'completed' => (color: AppColors.mintGreen, label: 'Completed'),
      'cancelled' => (color: AppColors.softCoral, label: 'Cancelled'),
      _ => (color: AppColors.warning, label: 'Scheduled'),
    };

class SessionHistoryRow extends ConsumerWidget {
  final SessionModel session;
  final ChildModel child;

  /// Whether this row's detail (notes / add-notes prompt) is currently
  /// shown. Matches 11c: rows are collapsed by default and a tap on the
  /// header reveals the detail in place — no separate route.
  final bool expanded;
  final VoidCallback onToggle;

  const SessionHistoryRow({
    super.key,
    required this.session,
    required this.child,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final responsive = Responsive(context);

    final notesAsync = ref.watch(therapistSessionNotesProvider(session.id));
    final visuals = sessionStatusVisuals(session.status);

    // A cancelled row has no notes to expand — matches 11c's caption.
    final canExpand = session.status != 'cancelled';

    return Padding(
      padding: EdgeInsets.symmetric(vertical: responsive.h(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: canExpand ? onToggle : null,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: responsive.h(4)),
              child: responsive.isDesktop
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _SessionInfo(session: session)),
                        _StatusChip(label: visuals.label, color: visuals.color),
                        if (canExpand) ...[
                          responsive.gapW(4),
                          Icon(
                            expanded
                                ? Icons.keyboard_arrow_up
                                : Icons.keyboard_arrow_down,
                            color: AppColors.textSecondary,
                          ),
                        ],
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SessionInfo(session: session),
                        responsive.gapH(8),
                        Row(
                          children: [
                            _StatusChip(
                              label: visuals.label,
                              color: visuals.color,
                            ),
                            if (canExpand) ...[
                              const Spacer(),
                              Icon(
                                expanded
                                    ? Icons.keyboard_arrow_up
                                    : Icons.keyboard_arrow_down,
                                color: AppColors.textSecondary,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
            ),
          ),

          if (expanded && session.status == 'completed') ...[
            responsive.gapH(12),

            notesAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(),
                ),
              ),

              error: (_, _) => const Text(
                'Notes could not load. Refresh child records to retry.',
              ),

              data: (notes) {
                if (notes == null) {
                  return const SizedBox.shrink();
                }

                return NotesPreview(
                  notes: notes,
                  onEdit: () async {
                    final updated = await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SessionNotesScreen(
                          session: session,
                          childName: child.name,
                          existingNotes: notes,
                        ),
                      ),
                    );

                    if (updated == true) {
                      ref.invalidate(therapistSessionNotesProvider(session.id));

                      ref.invalidate(therapistChildSessionsProvider(child.id));
                    }
                  },
                );
              },
            ),
          ] else if (expanded &&
              session.status == 'scheduled' &&
              !session.scheduledAt.isAfter(DateTime.now())) ...[
            responsive.gapH(8),

            TextButton.icon(
              onPressed: () async {
                final updated = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SessionNotesScreen(
                      session: session,
                      childName: child.name,
                    ),
                  ),
                );

                if (updated == true) {
                  ref.invalidate(therapistSessionNotesProvider(session.id));

                  ref.invalidate(therapistChildSessionsProvider(child.id));
                }
              },
              icon: Icon(Icons.edit_outlined, size: responsive.icon(18)),
              label: Text(
                'Add Notes',
                style: TextStyle(fontSize: responsive.sp(13)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SessionInfo extends StatelessWidget {
  final SessionModel session;

  const _SessionInfo({required this.session});

  @override
  Widget build(BuildContext context) {
    final responsive = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          session.typeLabel,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: responsive.sp(15),
          ),
        ),

        responsive.gapH(4),

        Text(
          '${appointmentDate(session.centerScheduledAt ?? session.scheduledAt)} • '
          '${appointmentTime(session.centerScheduledAt ?? session.scheduledAt)} • '
          '${session.durationMin} min',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textSecondary,
            fontSize: responsive.sp(13),
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final responsive = Responsive(context);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: responsive.w(12),
        vertical: responsive.h(6),
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: responsive.sp(12),
        ),
      ),
    );
  }
}
