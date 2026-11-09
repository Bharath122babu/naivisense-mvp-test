import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/diet_plan.dart';
import 'package:naivisense/data/models/editable_diet_plan.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/widgets/child/plan_top_actions.dart';
import 'package:naivisense/features/therapist/widgets/child/section_title.dart';
import 'package:naivisense/features/therapist/widgets/diet/editable_caregiver.dart';
import 'package:naivisense/features/therapist/widgets/diet/editable_dos_donts.dart';
import 'package:naivisense/features/therapist/widgets/diet/editable_general_guidelines.dart';
import 'package:naivisense/features/therapist/widgets/diet/editable_header.dart';
import 'package:naivisense/features/therapist/widgets/diet/editable_meals.dart';
import 'package:naivisense/features/therapist/widgets/diet/editable_notes.dart';
import 'package:naivisense/features/therapist/widgets/diet/editable_safety.dart';
import 'package:naivisense/shared/widgets/app_toast.dart';

/// Edit mode for an already-approved Diet Plan — reached only via the
/// read-only approved view's Edit icon. Always fully editable while
/// shown; Save/Cancel only, matching `EditableHomePlan`'s shape. Wires in
/// the 4 field editors (`EditableDosDonts`, `EditableCaregiver`,
/// `EditableSafety`, `EditableGeneralGuidelines`) that already existed
/// but were never called from here, plus a title field that had no
/// editor anywhere in the app before this.
class EditableDietPlan extends ConsumerStatefulWidget {
  const EditableDietPlan({
    super.key,
    required this.child,
    required this.plan,
    required this.draftId,
    required this.onSaved,
    required this.onCancel,
    required this.onRegenerate,
  });

  final ChildModel child;
  final EditableDietPlanModel plan;
  final String draftId;
  final ValueChanged<DietPlanModel> onSaved;
  final VoidCallback onCancel;

  /// Regenerate stays reachable at the top even while editing — see
  /// `PlanTopActions`'s doc comment.
  final VoidCallback onRegenerate;

  @override
  ConsumerState<EditableDietPlan> createState() => _EditableDietPlanState();
}

class _EditableDietPlanState extends ConsumerState<EditableDietPlan> {
  late final TextEditingController _titleController = TextEditingController(
    text: widget.plan.title,
  );

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final state = ref.watch(dietPlanProvider(widget.child.id));

    return ProfileCard(
      title: 'Diet Chart',
      icon: Icons.restaurant_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Regenerate stays at the top even in edit mode — no Edit
          // button alongside it here, since we're already editing.
          PlanTopActions(
            loading: state.loading,
            onRegenerate: widget.onRegenerate,
          ),

          r.gapH(16),

          Container(
            width: double.infinity,
            padding: r.allPadding(12),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withValues(alpha: .08),
              borderRadius: r.borderRadius(12),
              border: Border.all(
                color: AppColors.primaryBlue.withValues(alpha: .2),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.edit_outlined, color: AppColors.primaryBlue),
                r.gapW(8),
                Expanded(
                  child: Text(
                    'Editing the approved diet plan. Changes are only saved when you press Save.',
                    style: TextStyle(fontSize: r.sp(13)),
                  ),
                ),
              ],
            ),
          ),

          r.gapH(16),

          TextField(
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'Plan Title',
              border: OutlineInputBorder(),
            ),
            onChanged: (value) => widget.plan.title = value,
          ),

          r.gapH(16),

          EditableHeader(plan: widget.plan),

          r.gapH(16),

          EditableNotes(plan: widget.plan),

          r.gapH(20),

          EditableGeneralGuidelines(plan: widget.plan),

          r.gapH(20),

          EditableMeals(plan: widget.plan, onPlanChanged: (_) {}),

          r.gapH(20),

          EditableDosDonts(plan: widget.plan),

          r.gapH(20),

          EditableCaregiver(plan: widget.plan),

          r.gapH(20),

          EditableSafety(plan: widget.plan),

          r.gapH(20),

          if (state.error != null)
            Padding(
              padding: EdgeInsets.only(bottom: r.h(12)),
              child: Text(
                state.error!,
                style: const TextStyle(color: AppColors.softCoral),
              ),
            ),

          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: state.loading ? null : widget.onCancel,
                  child: const Text('Cancel'),
                ),
              ),
              r.gapW(12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: state.loading ? null : _save,
                  icon: state.loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(state.loading ? 'Saving...' : 'Save Changes'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final notifier = ref.read(dietPlanProvider(widget.child.id).notifier);

    notifier.updatePlan(widget.plan.toModel());

    final ok = await notifier.updateDraft(widget.draftId, widget.child.id);

    if (!mounted) return;

    if (ok) {
      final updated = ref.read(dietPlanProvider(widget.child.id)).plan!.plan;

      // Reset the in-memory draft state after a successful edit-save —
      // `updateDraft` always forces `approved:false` (its original,
      // still-correct behavior for the pending-draft-edit case), which
      // would otherwise make the dispatch's "pending draft" check
      // wrongly match this already-approved, already-saved plan on the
      // next build.
      notifier.clear();

      widget.onSaved(updated);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Diet plan updated successfully')),
      );
    } else {
      final error = ref.read(dietPlanProvider(widget.child.id)).error;

      AppToast.showError(context, error ?? 'Failed to update diet plan');
    }
  }
}
