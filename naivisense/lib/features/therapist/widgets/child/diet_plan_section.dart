import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/shared/widgets/state_widgets.dart' as sw;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/diet_plan.dart';
import 'package:naivisense/data/models/editable_diet_plan.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/widgets/child/empty_message.dart';
import 'package:naivisense/features/therapist/widgets/child/plan_loading_skeleton.dart';
import 'package:naivisense/features/therapist/widgets/child/section_title.dart';
import 'package:naivisense/features/therapist/widgets/diet/approved_diet_plan.dart';
import 'package:naivisense/features/therapist/widgets/diet/editable_diet_plan.dart';
import 'package:naivisense/shared/widgets/app_toast.dart';

/// Dispatch — mirrors `HomePlanSection`'s exact shape: Generate →
/// read-only PENDING (Approve/Regenerate) → Approve → read-only APPROVED
/// (Edit icon) → Edit → Save → read-only APPROVED. See that file for the
/// priority-order rationale (pending draft, then the backend's real
/// active plan, then empty).
class DietPlanSection extends ConsumerStatefulWidget {
  const DietPlanSection({
    super.key,
    required this.child,
    required this.approvedPlan,
    required this.generatedPlan,
  });

  final ChildModel child;
  final AsyncValue<DietPlanModel?> approvedPlan;
  final DietPlanState generatedPlan;

  @override
  ConsumerState<DietPlanSection> createState() => _DietPlanSectionState();
}

class _DietPlanSectionState extends ConsumerState<DietPlanSection> {
  bool _editing = false;

  Future<void> _approve(String draftId, {DietPlanModel? seedPlan}) async {
    final notifier = ref.read(dietPlanProvider(widget.child.id).notifier);

    if (seedPlan != null) {
      notifier.seedForEditing(seedPlan, draftId);
    }

    final ok = await notifier.approve(draftId, widget.child.id);

    if (!mounted) return;

    if (ok) {
      ref.invalidate(therapistChildDietPlanProvider(widget.child.id));
      ref.invalidate(
        therapistChildPendingDietPlanDraftProvider(widget.child.id),
      );
      return;
    }

    final error = ref.read(dietPlanProvider(widget.child.id)).error;

    // Same reconciliation as Home Plan's identical fix: a retry after a
    // lost-response success means the plan WAS already approved — clear
    // the stale in-memory pending state and re-fetch the real backend
    // state instead of leaving the UI stuck showing Pending forever.
    if (error != null &&
        error.toLowerCase().contains('already been approved')) {
      notifier.clear();
      ref.invalidate(therapistChildDietPlanProvider(widget.child.id));
      ref.invalidate(
        therapistChildPendingDietPlanDraftProvider(widget.child.id),
      );

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This plan was already approved. Refreshing…'),
        ),
      );
      return;
    }

    AppToast.showError(context, error ?? 'Failed to approve diet plan');
  }

  Future<void> _regenerate() async {
    await ref
        .read(dietPlanProvider(widget.child.id).notifier)
        .generate(widget.child.id);
    if (!mounted) return;
    ref.invalidate(therapistChildPendingDietPlanDraftProvider(widget.child.id));
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final generatedPlan = widget.generatedPlan;

    if (generatedPlan.loading && generatedPlan.plan == null) {
      return _loadingCard(r);
    }

    // 1a. Pending draft generated this session. Excludes `_editing`: tapping
    // Edit on an already-approved plan calls `seedForEditing`, which fills
    // `generatedPlan.plan` (so Save has something to read from) without
    // marking it approved — without this guard that would satisfy this
    // exact condition and reopen the Pending/Approve screen instead of the
    // edit form the therapist just asked for.
    if (!_editing && generatedPlan.plan != null && !generatedPlan.approved) {
      return ApprovedDietPlan(
        child: widget.child,
        plan: generatedPlan.plan!.plan,
        status: DietPlanStatus.pending,
        loading: generatedPlan.loading,
        onApprove: () => _approve(generatedPlan.plan!.draftId),
        onRegenerate: _regenerate,
      );
    }

    // 1b. Pending draft recovered from the backend.
    final pendingDraft = ref.watch(
      therapistChildPendingDietPlanDraftProvider(widget.child.id),
    );

    if (pendingDraft.valueOrNull != null) {
      final draft = pendingDraft.value!;

      return ApprovedDietPlan(
        child: widget.child,
        plan: draft.plan,
        status: DietPlanStatus.pending,
        loading: generatedPlan.loading,
        onApprove: () => _approve(draft.draftId, seedPlan: draft.plan),
        onRegenerate: _regenerate,
      );
    }

    return widget.approvedPlan.when(
      loading: () => _loadingCard(r),
      error: (e, st) {
        return ProfileCard(
          title: 'Diet Chart',
          icon: Icons.restaurant_outlined,
          child: sw.ErrorWidget(
            message: ErrorHandlerService.handle(e).message,
            onRetry: () =>
                ref.invalidate(therapistChildDietPlanProvider(widget.child.id)),
          ),
        );
      },
      data: (plan) {
        if (plan == null) {
          return ProfileCard(
            title: 'Diet Chart',
            icon: Icons.restaurant_outlined,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const EmptyMessage(message: 'No approved diet plan.'),
                const SizedBox(height: 20),
                FilledButton.icon(
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Generate AI Diet Plan'),
                  onPressed: generatedPlan.loading
                      ? null
                      : () async {
                          await ref
                              .read(dietPlanProvider(widget.child.id).notifier)
                              .generate(widget.child.id);
                        },
                ),
              ],
            ),
          );
        }

        if (_editing) {
          return EditableDietPlan(
            child: widget.child,
            plan: EditableDietPlanModel.fromModel(plan),
            draftId: plan.draftId,
            onSaved: (updated) {
              setState(() => _editing = false);
              ref.invalidate(therapistChildDietPlanProvider(widget.child.id));
            },
            onCancel: () => setState(() => _editing = false),
            onRegenerate: _regenerate,
          );
        }

        final canEdit = plan.id.isNotEmpty;

        return ApprovedDietPlan(
          child: widget.child,
          plan: plan,
          status: DietPlanStatus.approved,
          loading: generatedPlan.loading,
          onRegenerate: _regenerate,
          onEdit: canEdit
              ? () {
                  ref
                      .read(dietPlanProvider(widget.child.id).notifier)
                      .seedForEditing(plan, plan.draftId);
                  setState(() => _editing = true);
                }
              : null,
        );
      },
    );
  }

  Widget _loadingCard(Responsive r) {
    return const PlanLoadingSkeleton(
      title: 'Diet Chart',
      icon: Icons.restaurant_outlined,
    );
  }
}
