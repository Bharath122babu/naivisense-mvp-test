import 'package:flutter/material.dart';
import '../../../sessions/session_hub.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/screens/session_notes_screen.dart';
import 'package:naivisense/features/therapist/widgets/child/notes_preview.dart';
import 'package:naivisense/features/therapist/widgets/child/section_title.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../data/models/child.dart';
import '../../../../data/models/session.dart';
import 'empty_message.dart';
import 'session_history_row.dart';

class SessionHistorySection extends ConsumerStatefulWidget {
  final ChildModel child;
  final AsyncValue<List<SessionModel>> sessions;

  const SessionHistorySection({
    super.key,
    required this.child,
    required this.sessions,
  });

  @override
  ConsumerState<SessionHistorySection> createState() =>
      _SessionHistorySectionState();
}

class _SessionHistorySectionState extends ConsumerState<SessionHistorySection> {
  bool _expanded = false;

  static const int _initialCount = 5;

  // Mobile: which rows are open (11c — only the most recent starts open).
  // Desktop/tablet: which single row is selected for the detail pane
  // (11d). Kept as separate maps/values since the two layouts don't share
  // interaction state, only the underlying session list.
  final Set<String> _openRows = {};
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return ProfileCard(
      title: 'Session History',
      icon: Icons.history,
      child: widget.sessions.when(
        loading: () => SizedBox(
          height: r.h(14, tablet: 12, desktop: 10),
          child: const Center(
            child: CircularProgressIndicator(color: AppColors.primaryBlue),
          ),
        ),

        error: (_, _) => const EmptyMessage(message: 'Could not load sessions'),

        data: (list) {
          if (list.isEmpty) {
            return const EmptyMessage(message: 'No sessions yet');
          }

          final sorted = [...list]
            ..sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));

          final visibleSessions = _expanded
              ? sorted
              : sorted.take(_initialCount).toList();

          // Default: most recent session open (mobile) / selected (wide).
          if (_openRows.isEmpty && sorted.isNotEmpty) {
            _openRows.add(sorted.first.id);
          }
          _selectedId ??= sorted.first.id;

          final showMoreButton = sorted.length > _initialCount
              ? Padding(
                  padding: EdgeInsets.only(top: r.h(12)),
                  child: TextButton.icon(
                    onPressed: () => setState(() => _expanded = !_expanded),
                    icon: Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                    ),
                    label: Text(
                      _expanded
                          ? 'Show Less'
                          : 'Show ${sorted.length - _initialCount} More',
                    ),
                  ),
                )
              : null;

          if (r.isMobile) {
            return Column(
              children: [
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: visibleSessions.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, index) {
                    final session = visibleSessions[index];
                    return SessionHistoryRow(
                      session: session,
                      child: widget.child,
                      expanded: _openRows.contains(session.id),
                      onToggle: () => setState(() {
                        _openRows.contains(session.id)
                            ? _openRows.remove(session.id)
                            : _openRows.add(session.id);
                      }),
                    );
                  },
                ),
                ?showMoreButton,
                SessionHistoryButton(childId: widget.child.id),
              ],
            );
          }

          // Tablet/desktop (11d): a compact selectable list on the left,
          // the selected session's full detail on the right — same data
          // as the mobile expand-in-place pattern, no new route.
          final selected = visibleSessions.firstWhere(
            (s) => s.id == _selectedId,
            orElse: () => visibleSessions.first,
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        children: [
                          for (final session in visibleSessions)
                            Padding(
                              padding: EdgeInsets.only(bottom: r.h(8)),
                              child: _HistoryListTile(
                                session: session,
                                selected: session.id == selected.id,
                                onTap: () =>
                                    setState(() => _selectedId = session.id),
                              ),
                            ),
                        ],
                      ),
                    ),

                    r.gapW(18),

                    Expanded(
                      flex: 3,
                      child: _HistoryDetailPane(
                        key: ValueKey(selected.id),
                        session: selected,
                        child: widget.child,
                      ),
                    ),
                  ],
                ),
              ),
              ?showMoreButton,
                SessionHistoryButton(childId: widget.child.id),
            ],
          );
        },
      ),
    );
  }
}

class _HistoryListTile extends StatelessWidget {
  final SessionModel session;
  final bool selected;
  final VoidCallback onTap;

  const _HistoryListTile({
    required this.session,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final visuals = sessionStatusVisuals(session.status);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(r.w(14)),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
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
                children: [
                  Text(
                    session.typeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: r.sp(14),
                    ),
                  ),
                  SizedBox(height: r.h(2)),
                  Text(
                    session.status == 'cancelled'
                        ? AppDateUtils.formatDate(session.scheduledAt)
                        : '${AppDateUtils.formatDate(session.scheduledAt)} • '
                              '${AppDateUtils.formatTime(session.scheduledAt)}',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: r.sp(11.5),
                    ),
                  ),
                ],
              ),
            ),
            r.gapW(8),
            _StatusChip(label: visuals.label, color: visuals.color),
          ],
        ),
      ),
    );
  }
}

class _HistoryDetailPane extends ConsumerWidget {
  final SessionModel session;
  final ChildModel child;

  const _HistoryDetailPane({
    super.key,
    required this.session,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    Widget header() => Padding(
      padding: EdgeInsets.only(bottom: r.h(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${session.typeLabel} • ${child.name}',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: r.sp(16)),
          ),
          SizedBox(height: r.h(2)),
          Text(
            '${AppDateUtils.formatDate(session.scheduledAt)} • '
            '${AppDateUtils.formatTime(session.scheduledAt)} • '
            '${session.durationMin} min',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(12.5),
            ),
          ),
        ],
      ),
    );

    if (session.status == 'cancelled') {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.all(r.w(18)),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            header(),
            Text(
              'This session was cancelled — no notes to show.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: r.sp(13),
              ),
            ),
          ],
        ),
      );
    }

    if (session.status == 'scheduled') {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.all(r.w(18)),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            header(),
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
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Add Notes'),
            ),
          ],
        ),
      );
    }

    // Completed.
    final notesAsync = ref.watch(therapistSessionNotesProvider(session.id));

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(r.w(18)),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header(),
          notesAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (_, _) => Text(
              'Could not load notes for this session.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: r.sp(13),
              ),
            ),
            data: (notes) {
              if (notes == null) {
                return Text(
                  'No notes recorded for this session.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: r.sp(13),
                  ),
                );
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
        ],
      ),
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
