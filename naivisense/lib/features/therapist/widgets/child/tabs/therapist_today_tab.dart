import 'package:naivisense/features/assessments/providers/assessment_provider.dart';
import '../assessment_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/therapist/widgets/child/add_session_button.dart';
import 'package:naivisense/features/therapist/widgets/child/next_session_card.dart';
import 'package:naivisense/features/therapist/widgets/child/quick_stats_section.dart';
import 'package:naivisense/features/therapist/widgets/session_card.dart'
    show isNotesOwed;
import '../../../providers/therapist_provider.dart';

/// Today tab — mirrors Parent's Today tab shape (session overview + a
/// pending-actions reminder + the primary action for this tab) while
/// keeping the Therapist-specific content underneath unchanged: both
/// `NextSessionCard` and `QuickStatsSection` are the exact same widgets
/// the profile screen already rendered before this turn, just moved here.
class TherapistTodayTab extends ConsumerWidget {
  final ChildModel child;
  final AsyncValue<List<SessionModel>> sessions;
  final AsyncValue<SessionModel?> nextSession;

  const TherapistTodayTab({
    super.key,
    required this.child,
    required this.sessions,
    required this.nextSession,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (r.isMobile) ...[
          NextSessionCard(
            nextSession: nextSession,
            onRetry: () =>
                ref.invalidate(therapistChildNextSessionProvider(child.id)),
          ),
          r.gapH(12),
          QuickStatsSection(sessions: sessions),
        ] else
          // No fixed-height SizedBox around either side (the pre-existing
          // shape here, kept only for the Today tab's own history) — a
          // real overflow bug found while adding coverage for this screen:
          // QuickStatsSection's 3 stacked StatChips can be taller than a
          // flat 250px in real layouts, and a fixed-height parent with no
          // scroll fallback can't absorb that. Matches Parent's own
          // equivalent Today-tab split, which never fixed-heights either
          // side — each column just sizes to its own natural content.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: NextSessionCard(
                  nextSession: nextSession,
                  onRetry: () => ref.invalidate(
                    therapistChildNextSessionProvider(child.id),
                  ),
                ),
              ),
              r.gapW(16),
              Expanded(flex: 2, child: QuickStatsSection(sessions: sessions)),
            ],
          ),

        r.gapH(16),

        _NotesOwedReminder(sessions: sessions),

        r.gapH(16),

        OutlinedButton.icon(
          icon: const Icon(Icons.assignment_outlined),
          label: const Text('Monthly assessments & history'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('Assessments')),
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Consumer(
                    builder: (context, ref, _) => AssessmentSection(
                      child: child,
                      assessments: ref.watch(
                        childAssessmentsProvider(child.id),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        AddSessionButton(child: child),
      ],
    );
  }
}

/// Small, non-interactive "N session(s) need notes" reminder — derived
/// client-side from the already-loaded per-child `sessions` list (the
/// same `isNotesOwed` helper the Home dashboard's own notes-owed banner
/// uses), scoped to just this child. No new provider/API call.
class _NotesOwedReminder extends StatelessWidget {
  final AsyncValue<List<SessionModel>> sessions;

  const _NotesOwedReminder({required this.sessions});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final owed = sessions.valueOrNull?.where(isNotesOwed).length ?? 0;

    if (owed == 0) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: r.symmetricPadding(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.warmYellow.withValues(alpha: .12),
        borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
        border: Border.all(color: AppColors.warmYellow.withValues(alpha: .35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.edit_note_outlined,
            color: AppColors.warmYellow,
            size: r.icon(18),
          ),
          r.gapW(10),
          Expanded(
            child: Text(
              owed == 1
                  ? '1 session still needs notes.'
                  : '$owed sessions still need notes.',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: r.sp(13),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
