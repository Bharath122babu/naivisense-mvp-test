import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/features/therapist/widgets/home/editable_guidelines.dart';
import 'package:naivisense/features/therapist/widgets/home/editable_task_card.dart';
import 'package:naivisense/features/therapist/widgets/home/string_list_editor.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/child.dart';
import '../../../../data/models/editable_home_plan.dart';
import '../../../../data/models/home_plan.dart';
import '../../../../shared/widgets/app_toast.dart';
import '../../providers/therapist_provider.dart';
import '../child/plan_top_actions.dart';

/// Edit mode for an already-approved Home Plan — reached only via the
/// read-only approved view's Edit icon (`HomePlanReadOnlyView`). Always
/// fully editable while shown (no internal read-only/approve state of its
/// own — that distinction now lives one level up, in the dispatch), with
/// an explicit Save/Cancel pair; nothing is persisted until Save is
/// pressed, and Save only exits this widget (via [onSaved]) once the
/// backend has actually confirmed the update.
class EditableHomePlan extends ConsumerStatefulWidget {
  const EditableHomePlan({
    super.key,
    required this.child,
    required this.plan,
    required this.draftId,
    required this.onSaved,
    required this.onCancel,
    required this.onRegenerate,
  });

  final ChildModel child;
  final EditableHomePlanModel plan;
  final String draftId;
  final ValueChanged<HomePlanModel> onSaved;
  final VoidCallback onCancel;

  /// Regenerate stays reachable at the top even while editing — see
  /// `PlanTopActions`'s doc comment for why this is shared with the
  /// read-only view rather than only shown there.
  final VoidCallback onRegenerate;

  @override
  ConsumerState<EditableHomePlan> createState() => _EditableHomePlanState();
}

class _EditableHomePlanState extends ConsumerState<EditableHomePlan> {
  late final TextEditingController _titleController = TextEditingController(
    text: widget.plan.title,
  );
  late final TextEditingController _descriptionController =
      TextEditingController(text: widget.plan.description);
  late final TextEditingController _notesController = TextEditingController(
    text: widget.plan.notes,
  );

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final state = ref.watch(homePlanProvider(widget.child.id));

    // Caregiver instructions editor always needs something to bind to —
    // an approved plan with none yet (never filled in) starts empty here
    // rather than the section simply being absent from the edit form.
    widget.plan.caregiverInstructions ??= EditableCaregiverInstructions();

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: r.borderRadius(16, tablet: 18, desktop: 20),
        side: const BorderSide(color: AppColors.divider),
      ),
      child: Padding(
        padding: r.allPadding(16, tablet: 18, desktop: 20),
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
                      'Editing the approved home plan. Changes are only saved when you press Save.',
                      style: TextStyle(fontSize: r.sp(13)),
                    ),
                  ),
                ],
              ),
            ),

            r.gapH(16),

            _buildPlanInformationEditor(r),

            r.gapH(20),

            EditableGuidelines(guidelines: widget.plan.generalGuidelines),

            r.gapH(20),

            StringListEditor(title: "Do's", values: widget.plan.dos),

            r.gapH(16),

            StringListEditor(title: "Don'ts", values: widget.plan.donts),

            r.gapH(16),

            StringListEditor(
              title: 'Safety',
              values: widget.plan.safety,
              hintText: 'Enter a safety note',
            ),

            r.gapH(20),

            _buildCaregiverInstructionsEditor(r),

            r.gapH(20),

            TextField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Notes',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => widget.plan.notes = value,
            ),

            r.gapH(20),

            _buildTasksEditor(r),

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
      ),
    );
  }

  Widget _buildPlanInformationEditor(Responsive r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _titleController,
          decoration: const InputDecoration(
            labelText: 'Plan Title',
            border: OutlineInputBorder(),
          ),
          onChanged: (value) => widget.plan.title = value,
        ),
        r.gapH(12),
        TextField(
          controller: _descriptionController,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Plan Description',
            border: OutlineInputBorder(),
          ),
          onChanged: (value) => widget.plan.description = value,
        ),
      ],
    );
  }

  Widget _buildCaregiverInstructionsEditor(Responsive r) {
    final instructions = widget.plan.caregiverInstructions!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.family_restroom, color: AppColors.primaryBlue),
            r.gapW(8),
            Expanded(
              child: Text(
                'Caregiver Instructions',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: r.sp(15),
                ),
              ),
            ),
          ],
        ),
        r.gapH(12),
        StringListEditor(
          title: 'Communication',
          values: instructions.communication,
        ),
        r.gapH(12),
        StringListEditor(
          title: 'Reward System',
          values: instructions.rewardSystem,
        ),
        r.gapH(12),
        StringListEditor(
          title: 'Routine Support',
          values: instructions.routineSupport,
        ),
        r.gapH(12),
        StringListEditor(
          title: 'Observation Points',
          values: instructions.observationPoints,
        ),
      ],
    );
  }

  Widget _buildTasksEditor(Responsive r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Tasks (${widget.plan.tasks.length}/10)',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: r.sp(15, tablet: 16, desktop: 17),
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: widget.plan.tasks.length >= 10 ? null : _addTask,
              icon: const Icon(Icons.add),
              label: const Text('Add Task'),
            ),
          ],
        ),
        r.gapH(10),
        if (widget.plan.tasks.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'At least 3 tasks are required.',
              style: TextStyle(
                color: AppColors.warmYellow.withValues(alpha: 1),
                fontSize: 13,
              ),
            ),
          ),
        ...List.generate(
          widget.plan.tasks.length,
          (index) => EditableTaskCard(
            key: ValueKey(widget.plan.tasks[index].taskId),
            task: widget.plan.tasks[index],
            onDelete: () => setState(() => widget.plan.tasks.removeAt(index)),
          ),
        ),
      ],
    );
  }

  void _addTask() {
    if (widget.plan.tasks.length >= 10) return;

    setState(() {
      widget.plan.tasks.add(
        EditableHomeTask(
          taskId: DateTime.now().millisecondsSinceEpoch.toString(),
          title: '',
          description: '',
          icon: '✅',
          timeOfDay: 'morning',
          scheduledTime: null,
          durationMin: 15,
          frequency: 'daily',
          daysOfWeek: [],
          goals: [],
          benefits: [],
          materials: [],
          instructions: [],
          targetCount: 1,
          notes: '',
        ),
      );
    });
  }

  Future<void> _save() async {
    if (widget.plan.tasks.length < 3) {
      AppToast.showError(context, 'A home plan must contain at least 1 task.');
      return;
    }

    if (widget.plan.tasks.length > 10) {
      AppToast.showError(
        context,
        'A home plan cannot contain more than 10 tasks.',
      );
      return;
    }

    final updated = await ref
        .read(homePlanProvider(widget.child.id).notifier)
        .saveApprovedPlanEdits(widget.draftId, widget.plan);

    if (!mounted) return;

    if (updated != null) {
      widget.onSaved(updated);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Home plan updated successfully')),
      );
    } else {
      final error = ref.read(homePlanProvider(widget.child.id)).error;

      AppToast.showError(context, error ?? 'Failed to update home plan');
    }
  }
}
