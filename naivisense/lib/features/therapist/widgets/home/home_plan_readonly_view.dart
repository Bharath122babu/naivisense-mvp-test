import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../data/models/home_plan.dart';
import '../child/bullet_item.dart';
import '../child/caregiver_instructions_view.dart';
import '../child/guideline_card.dart';
import '../child/home_task_card.dart';
import '../child/plan_top_actions.dart';
import '../child/section_header.dart';
import '../child/section_title.dart';

enum HomePlanStatus { pending, approved }

/// Read-only render of a Home Plan — used for BOTH an unapproved pending
/// draft and an approved plan (generalized from the old `_HomePlanView`,
/// which only ever covered the approved case). The therapist cannot edit
/// anything through this widget.
///
/// Regenerate always sits at the TOP (via `PlanTopActions`, shared with
/// `EditableHomePlan` so it's reachable in every state, not just this
/// read-only one); Edit joins it at the top but only once approved.
/// Approve is deliberately kept separate, at the BOTTOM of the content —
/// the two must never be grouped together at the top.
class HomePlanReadOnlyView extends StatelessWidget {
  const HomePlanReadOnlyView({
    super.key,
    required this.plan,
    required this.status,
    this.loading = false,
    this.onApprove,
    this.onRegenerate,
    this.onEdit,
  });

  final HomePlanModel plan;
  final HomePlanStatus status;
  final bool loading;
  final VoidCallback? onApprove;
  final VoidCallback? onRegenerate;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final isPending = status == HomePlanStatus.pending;

    return ProfileCard(
      title: plan.title.isNotEmpty ? plan.title : 'Home Plan',
      icon: Icons.home_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StatusBadge(pending: isPending),

          r.gapH(12),

          PlanTopActions(
            loading: loading,
            onRegenerate: onRegenerate,
            onEdit: !isPending ? onEdit : null,
          ),

          r.gapH(16),

          if (plan.description.isNotEmpty) ...[
            Text(
              plan.description,
              style: TextStyle(fontSize: r.sp(14), color: AppColors.textSecondary),
            ),
            r.gapH(10),
          ],

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.calendar_today_outlined, size: 16),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '${_formatDate(plan.startDate)} → ${_formatDate(plan.endDate)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textSecondary, fontSize: r.sp(13)),
                  ),
                ),
              ],
            ),
          ),

          if (plan.generalGuidelines.isNotEmpty) ...[
            r.gapH(16),
            SectionHeader(icon: Icons.lightbulb_outline, title: 'General Guidelines'),
            r.gapH(8),
            ...plan.generalGuidelines.map((g) => GuidelineCard(guideline: g)),
          ],
          if (plan.dos.isNotEmpty) ...[
            r.gapH(16),
            SectionHeader(icon: Icons.check_circle_outline, title: "Do's"),
            r.gapH(8),
            ...plan.dos.map((item) => BulletItem(text: item, icon: Icons.check)),
          ],
          if (plan.donts.isNotEmpty) ...[
            r.gapH(16),
            SectionHeader(icon: Icons.cancel_outlined, title: "Don'ts"),
            r.gapH(8),
            ...plan.donts.map((item) => BulletItem(text: item, icon: Icons.close)),
          ],
          if (plan.caregiverInstructions != null && [plan.caregiverInstructions!.communication, plan.caregiverInstructions!.rewardSystem, plan.caregiverInstructions!.routineSupport, plan.caregiverInstructions!.observationPoints].any((items) => items.isNotEmpty)) ...[
            r.gapH(16),
            SectionHeader(icon: Icons.family_restroom, title: 'Caregiver Instructions'),
            r.gapH(8),
            CaregiverInstructionsView(instructions: plan.caregiverInstructions!),
          ],
          if (plan.safety.isNotEmpty) ...[
            r.gapH(16),
            SectionHeader(icon: Icons.warning_amber_outlined, title: 'Safety'),
            r.gapH(8),
            ...plan.safety.map(
              (item) => BulletItem(text: item, icon: Icons.warning_amber_outlined),
            ),
          ],
          if (plan.notes.isNotEmpty) ...[
            r.gapH(16),
            SectionHeader(icon: Icons.notes_outlined, title: 'Notes'),
            r.gapH(8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                plan.notes,
                style: TextStyle(fontSize: r.sp(13), color: AppColors.textSecondary),
              ),
            ),
          ],
          if (plan.tasks.isNotEmpty) ...[
            r.gapH(18),
            SectionHeader(icon: Icons.task_alt, title: 'Home Activities'),
            r.gapH(10),
            ...plan.tasks.map((task) => HomeTaskCard(task: task)),
          ],

          // Approve lives at the BOTTOM, deliberately separate from
          // Regenerate at the top — the two must never be grouped
          // together, so a therapist reviewing the full generated
          // content ends the review with the approval action, not with
          // it competing for attention against Regenerate up front.
          if (isPending && onApprove != null) ...[
            r.gapH(20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: loading ? null : onApprove,
                icon: loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check),
                label: Text(loading ? 'Approving...' : 'Approve'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.pending});

  final bool pending;

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final color = pending ? AppColors.warmYellow : AppColors.mintGreen;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.w(10), vertical: r.h(5)),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            pending ? Icons.hourglass_top : Icons.check_circle,
            size: r.icon(13),
            color: pending ? const Color(0xFF8A6414) : const Color(0xFF14664A),
          ),
          r.gapW(5),
          Text(
            pending ? 'Pending Approval' : 'Approved',
            style: TextStyle(
              color: pending ? const Color(0xFF8A6414) : const Color(0xFF14664A),
              fontWeight: FontWeight.w600,
              fontSize: r.sp(11.5),
            ),
          ),
        ],
      ),
    );
  }
}
