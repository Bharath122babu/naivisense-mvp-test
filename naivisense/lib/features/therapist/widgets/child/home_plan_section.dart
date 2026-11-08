import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/shared/widgets/state_widgets.dart' as sw;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/editable_home_plan.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart';
import 'package:naivisense/features/therapist/widgets/child/empty_message.dart';
import 'package:naivisense/features/therapist/widgets/child/plan_loading_skeleton.dart';
import 'package:naivisense/features/therapist/widgets/child/section_title.dart';
import 'package:naivisense/features/therapist/widgets/home/editable_home_plan.dart';
import 'package:naivisense/features/therapist/widgets/home/home_plan_readonly_view.dart';
import 'package:naivisense/shared/widgets/app_toast.dart';

/// Dispatch: Generate → read-only PENDING (Approve/Regenerate) → Approve
/// → read-only APPROVED (Edit icon) → Edit → Save → read-only APPROVED.
/// Priority, in order:
/// 1. A pending (unapproved) draft exists — either just generated this
///    session (`generatedPlan`) or recovered from the backend
///    (`pendingDraft`, survives navigating away / restarting the app).
/// 2. Else the backend's real active plan (`activePlan`) — this is what
///    makes "approved" correct after a restart, since it's a genuine GET,
///    not in-memory state.
/// 3. Else empty + Generate.
class HomePlanSection extends ConsumerStatefulWidget {
  const HomePlanSection({
    super.key,
    required this.child,
    required this.activePlan,
    required this.generatedPlan,
  });

  final ChildModel child;
  final AsyncValue<HomePlanModel?> activePlan;
  final HomePlanState generatedPlan;

  @override
  ConsumerState<HomePlanSection> createState() => _HomePlanSectionState();
}

class _HomePlanSectionState extends ConsumerState<HomePlanSection> {
  bool _editing = false;

  Future<void> _approve(String draftId) async {
    final notifier = ref.read(homePlanProvider(widget.child.id).notifier);
    final ok = await notifier.approve(draftId, widget.child.id);

    if (!mounted) return;

    if (ok) {
      ref.invalidate(therapistChildPlanProvider(widget.child.id));
      ref.invalidate(
        therapistChildPendingHomePlanDraftProvider(widget.child.id),
      );
      return;
    }

    final error = ref.read(homePlanProvider(widget.child.id)).error;

    // A request can succeed on the backend while its response never
    // reaches the client (timeout/dropped connection on a real network)
    // — the client then still believes approval failed. If the
    // therapist retries, this specific, distinct error means the plan
    // WAS already approved: the stale in-memory pending state
    // (`generatedPlan.plan`) must be cleared and the real backend state
    // re-fetched, or the dispatch would keep matching its own stale
    // "pending" snapshot forever regardless of what the backend says —
    // the exact bug this turn fixes.
    if (error != null &&
        error.toLowerCase().contains('already been approved')) {
      notifier.clear();
      ref.invalidate(therapistChildPlanProvider(widget.child.id));
      ref.invalidate(
        therapistChildPendingHomePlanDraftProvider(widget.child.id),
      );

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This plan was already approved. Refreshing…'),
        ),
      );
      return;
    }

    AppToast.showError(context, error ?? 'Failed to approve home plan');
  }

  Future<void> _regenerate() async {
    await ref
        .read(homePlanProvider(widget.child.id).notifier)
        .generate(widget.child.id);
    if (!mounted) return;
    ref.invalidate(therapistChildPendingHomePlanDraftProvider(widget.child.id));
  }

  @override
  Widget build(BuildContext context) {
    final generatedPlan = widget.generatedPlan;

    if (generatedPlan.loading && generatedPlan.plan == null) {
      return _loadingCard();
    }

    // 1a. Pending draft generated this session.
    if (generatedPlan.plan != null && !generatedPlan.approved) {
      return HomePlanReadOnlyView(
        plan: generatedPlan.plan!,
        status: HomePlanStatus.pending,
        loading: generatedPlan.loading,
        onApprove: () => _approve(generatedPlan.draftId ?? ''),
        onRegenerate: _regenerate,
      );
    }

    // 1b. Pending draft recovered from the backend (no in-memory draft —
    // e.g. after navigating away and back, or an app restart).
    final pendingDraft = ref.watch(
      therapistChildPendingHomePlanDraftProvider(widget.child.id),
    );

    if (pendingDraft.valueOrNull != null) {
      final draft = pendingDraft.value!;
      final plan = EditableHomePlanModel.fromJson(
        draft.structuredContent ?? {},
      ).toModel(childId: widget.child.id);

      return HomePlanReadOnlyView(
        plan: plan,
        status: HomePlanStatus.pending,
        loading: generatedPlan.loading,
        onApprove: () => _approve(draft.id),
        onRegenerate: _regenerate,
      );
    }

    return widget.activePlan.when(
      loading: () => _loadingCard(),
      error: (error, stackTrace) {
        return ProfileCard(
          title: 'Home Plan',
          icon: Icons.home_outlined,
          child: sw.ErrorWidget(
            message: ErrorHandlerService.handle(error).message,
            onRetry: () =>
                ref.invalidate(therapistChildPlanProvider(widget.child.id)),
          ),
        );
      },
      data: (plan) {
        if (plan == null) {
          return ProfileCard(
            title: 'Home Plan',
            icon: Icons.home_outlined,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const EmptyMessage(message: 'No active home plan.'),
                const SizedBox(height: 20),
                FilledButton.icon(
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Generate AI Home Plan'),
                  onPressed: generatedPlan.loading
                      ? null
                      : () async {
                          await ref
                              .read(homePlanProvider(widget.child.id).notifier)
                              .generate(widget.child.id);
                        },
                ),
              ],
            ),
          );
        }

        if (_editing) {
          return EditableHomePlan(
            child: widget.child,
            plan: EditableHomePlanModel.fromModel(plan),
            draftId: plan.draftId ?? '',
            onSaved: (updated) {
              setState(() => _editing = false);
              ref.invalidate(therapistChildPlanProvider(widget.child.id));
            },
            onCancel: () => setState(() => _editing = false),
            onRegenerate: _regenerate,
          );
        }

        final canEdit = plan.id.isNotEmpty;

        return HomePlanReadOnlyView(
          plan: plan,
          status: HomePlanStatus.approved,
          loading: generatedPlan.loading,
          onRegenerate: _regenerate,
          onEdit: canEdit ? () => setState(() => _editing = true) : null,
        );
      },
    );
  }

  Widget _loadingCard() {
    return const PlanLoadingSkeleton(
      title: 'Home Plan',
      icon: Icons.home_outlined,
    );
  }
}
