import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/features/assessments/providers/assessment_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/features/assessments/screens/assessment_result_screen.dart';
import 'package:naivisense/features/assessments/screens/assessment_wizard_screen.dart';
import 'package:naivisense/features/therapist/widgets/child/assessment_history_row.dart';
import 'package:naivisense/features/therapist/widgets/child/assessment_type_button.dart';
import 'package:naivisense/features/therapist/widgets/child/section_title.dart';
import 'package:naivisense/shared/widgets/state_widgets.dart' as sw;

/// The child's one real Assessment document only ever holds up to 3
/// distinct snapshots (`initial`/`previous`/`latest`, per the backend's
/// 3-slot rotation on every new assessment) — never an arbitrary-length
/// history. Returns them newest-first, de-duplicated by date (the first
/// and second assessments ever taken leave `initial` and `previous`
/// pointing at the exact same snapshot until a third is submitted).
List<AssessmentSnapshot> _distinctSnapshots(AssessmentModel a) {
  final candidates = [a.latest, a.previous, a.initial];
  final result = <AssessmentSnapshot>[];
  for (final s in candidates) {
    if (s == null) continue;
    if (result.any((r) => r.date == s.date)) continue;
    result.add(s);
  }
  return result;
}

class AssessmentSection extends ConsumerWidget {
  final ChildModel child;

  // Kept as AsyncValue<dynamic> (matching the call site in
  // therapist_child_profile_screen.dart, which isn't touched by this
  // change) rather than the more specific AsyncValue<List<AssessmentModel>>
  // — the provider's generic type doesn't propagate cleanly there today.
  final AsyncValue<dynamic> assessments;

  const AssessmentSection({
    super.key,
    required this.child,
    required this.assessments,
  });

  void _startAssessment(
    BuildContext context,
    String type, {
    AssessmentModel? previousAssessment,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AssessmentWizardScreen(
          child: child,
          assessmentType: type,
          previousAssessment: previousAssessment,
        ),
      ),
    );
  }

  void _openSnapshot(
    BuildContext context,
    AssessmentModel document,
    List<AssessmentSnapshot> ordered,
    int index,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AssessmentResultScreen(
          assessment: AssessmentModel(
            id: document.id,
            childId: document.childId,
            initial: document.initial,
            latest: ordered[index],
            // The next-older distinct snapshot, if any — this is what
            // makes the "Since last assessment" comparison correct for
            // whichever row was tapped, not just the newest one.
            previous: index + 1 < ordered.length ? ordered[index + 1] : null,
            createdAt: document.createdAt,
            updatedAt: document.updatedAt,
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);

    return ProfileCard(
      title: 'Assessments',
      icon: Icons.assignment_outlined,
      child: assessments.when(
        loading: () => const sw.LoadingWidget(),
        error: (e, _) => Column(
          children: [
            sw.ErrorWidget(message: ErrorHandlerService.handle(e).message),
            TextButton(
              onPressed: () =>
                  ref.invalidate(childAssessmentsProvider(child.id)),
              child: const Text("Retry assessments"),
            ),
          ],
        ),
        data: (list) {
          final sorted = [...(list as List).cast<AssessmentModel>()]
            ..sort((a, b) {
              final aDate =
                  a.latest?.date ??
                  a.initial?.date ??
                  a.createdAt ??
                  DateTime(0);
              final bDate =
                  b.latest?.date ??
                  b.initial?.date ??
                  b.createdAt ??
                  DateTime(0);
              return bDate.compareTo(aDate);
            });

          final document = sorted.isNotEmpty ? sorted.first : null;
          final records = <(AssessmentModel, AssessmentSnapshot)>[];
          final seen = <String>{};
          void add(AssessmentModel owner, AssessmentSnapshot? snapshot) {
            if (snapshot == null) return;
            final key =
                '${snapshot.date.toUtc()}/${snapshot.type}/${snapshot.assessedBy}';
            if (seen.add(key)) records.add((owner, snapshot));
          }

          for (final owner in sorted) {
            add(owner, owner.latest ?? owner.initial);
          }
          for (final owner in sorted) {
            for (final snapshot in _distinctSnapshots(owner)) {
              add(owner, snapshot);
            }
          }
          records.sort((a, b) => b.$2.date.compareTo(a.$2.date));
          final history = records.map((row) => row.$2).toList();
          final hasInitial = records.any((row) => row.$2.type == 'initial');

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 12a: a single card, primary action filled, others
              // outlined, stacked full-width.
              Container(
                width: double.infinity,
                padding: r.allPadding(15, tablet: 16, desktop: 16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: r.borderRadius(16),
                  border: Border.all(color: AppColors.divider),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Assessment',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: r.sp(15),
                      ),
                    ),
                    r.gapH(12),
                    AssessmentTypeButton(
                      filled: true,
                      label: !hasInitial
                          ? 'Initial Assessment'
                          : 'Monthly Reassessment',
                      icon: !hasInitial ? Icons.play_arrow : Icons.refresh,
                      color: AppColors.primaryBlue,
                      onTap: () => _startAssessment(
                        context,
                        !hasInitial ? 'initial' : 'monthly',
                        previousAssessment: document,
                      ),
                    ),
                    if (!hasInitial) ...[
                      r.gapH(8),
                      AssessmentTypeButton(
                        label: 'Monthly Reassessment',
                        icon: Icons.refresh,
                        color: AppColors.primaryBlue,
                        onTap: () => _startAssessment(context, 'monthly'),
                      ),
                      const Text(
                        'Record an initial baseline or a monthly assessment as appropriate.',
                      ),
                    ],
                    if (document?.hasLatest == true) ...[
                      r.gapH(8),
                      AssessmentTypeButton(
                        label: 'Latest Assessment',
                        icon: Icons.history,
                        color: AppColors.mintGreen,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AssessmentResultScreen(
                                assessment: document!,
                                child: child,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    r.gapH(8),
                    AssessmentTypeButton(
                      label: 'Quarterly Review',
                      icon: Icons.bar_chart_outlined,
                      color: const Color(0xFF9B59B6),
                      onTap: () => _startAssessment(
                        context,
                        'quarterly',
                        previousAssessment: document,
                      ),
                    ),
                  ],
                ),
              ),

              if (history.isNotEmpty) ...[
                r.gapH(18, tablet: 24, desktop: 32),

                Container(
                  width: double.infinity,
                  padding: r.allPadding(15, tablet: 16, desktop: 16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: r.borderRadius(16),
                    border: Border.all(color: AppColors.divider),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Assessment History',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: r.sp(15),
                        ),
                      ),
                      r.gapH(10, tablet: 12, desktop: 16),
                      for (var i = 0; i < history.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        AssessmentHistoryRow(
                          snapshot: history[i],
                          onTap: () =>
                              _openSnapshot(context, records[i].$1, history, i),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
