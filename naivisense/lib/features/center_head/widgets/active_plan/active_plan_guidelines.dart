import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/core/utils/date_utils.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/repositories/home_plans_repository.dart';
import 'package:naivisense/features/center_head/providers/center_head_provider.dart';
import '../empty_card.dart';
import '../loading_card.dart';
import '../plan_bullet_section.dart';
import '../section_header.dart';
import '../task_progress.dart';

class CollapsibleGuidance extends StatefulWidget {
  final Responsive r;
  final HomePlanModel plan;

  const _CollapsibleGuidance({required this.r, required this.plan});

  @override
  State<CollapsibleGuidance> createState() => CollapsibleGuidanceState();
}

class CollapsibleGuidanceState extends State<CollapsibleGuidance> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.r;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _open = !_open),
          borderRadius: r.borderRadius(12),
          child: Container(
            width: double.infinity,
            padding: r.allPadding(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.divider),
              borderRadius: r.borderRadius(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Program Guidance',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: r.sp(12.5),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        "Guidelines · Do's & Don'ts · Safety · Caregiver · Notes",
                        style: TextStyle(
                          fontSize: r.sp(10),
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: _open ? .5 : 0,
                  duration: const Duration(milliseconds: 220),
                  child: Icon(
                    Icons.keyboard_arrow_down,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        ClipRect(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(
                    padding: EdgeInsets.only(top: r.h(10)),
                    child: GuidanceBody(r: r, plan: widget.plan),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ),
      ],
    );
  }
}

/// The guidance content itself — shared between the mobile collapsible
/// wrapper and the tablet/desktop always-open column.
///
/// [collapsible] (default `false`, mobile's setting) leaves every section
/// as a static block, same as before. Tablet/desktop passes `true` so
/// each section becomes its own independent accordion instead of one
/// long always-expanded column.
class GuidanceBody extends StatelessWidget {
  final Responsive r;
  final HomePlanModel plan;
  final bool collapsible;

  const GuidanceBody({
    required this.r,
    required this.plan,
    this.collapsible = false,
  });

  @override
  Widget build(BuildContext context) {
    final gap = r.gapH(10, tablet: 12, desktop: 12);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (plan.generalGuidelines.isNotEmpty) ...[
          GuidelineList(
            r: r,
            guidelines: plan.generalGuidelines,
            collapsible: collapsible,
          ),
          gap,
        ],

        // Stacked one below another on every device (was side-by-side via
        // a Row on tablet/desktop) — Do's and Don'ts read as two distinct
        // lists, not a cramped two-column split.
        if (plan.dos.isNotEmpty) ...[
          PlanBulletSection(
            title: "Do's",
            icon: Icons.check_circle_outline,
            items: plan.dos,
            tint: AppColors.mintGreen,
            background: AppColors.mintGreen.withValues(alpha: .08),
            collapsible: collapsible,
          ),
          gap,
        ],
        if (plan.donts.isNotEmpty) ...[
          PlanBulletSection(
            title: "Don'ts",
            icon: Icons.cancel_outlined,
            items: plan.donts,
            tint: AppColors.softCoral,
            background: AppColors.softCoral.withValues(alpha: .08),
            collapsible: collapsible,
          ),
          gap,
        ],

        if (plan.safety.isNotEmpty) ...[
          PlanBulletSection(
            title: 'Safety',
            icon: Icons.shield_outlined,
            items: plan.safety,
            tint: AppColors.softCoral,
            background: AppColors.softCoral.withValues(alpha: .08),
            collapsible: collapsible,
          ),
          gap,
        ],

        if (plan.caregiverInstructions != null) ...[
          CaregiverInstructionsBox(
            r: r,
            instructions: plan.caregiverInstructions!,
            collapsible: collapsible,
          ),
          gap,
        ],

        if (plan.notes.trim().isNotEmpty)
          PlanBulletSection(
            title: 'Notes',
            icon: Icons.sticky_note_2_outlined,
            items: [plan.notes],
            collapsible: collapsible,
          ),
      ],
    );
  }
}

/// General Guidelines' real shape — category + title + description —
/// not just the description alone, unlike the previous plain-card
/// design.
///
/// [collapsible] (see `GuidanceBody`) — `false` on mobile (static),
/// `true` on tablet/desktop (its own independent accordion).
class GuidelineList extends StatefulWidget {
  final Responsive r;
  final List<HomePlanGuideline> guidelines;
  final bool collapsible;

  const GuidelineList({
    required this.r,
    required this.guidelines,
    this.collapsible = false,
  });

  @override
  State<GuidelineList> createState() => GuidelineListState();
}

class GuidelineListState extends State<GuidelineList> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final guidelines = widget.guidelines;

    final header = Row(
      children: [
        Icon(
          Icons.lightbulb_outline,
          size: r.icon(14, tablet: 15, desktop: 16),
          color: AppColors.primaryBlue,
        ),
        r.gapW(6),
        Expanded(
          child: Text(
            'General Guidelines',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: r.sp(12.5, tablet: 13.5, desktop: 14),
              color: AppColors.primaryBlue,
            ),
          ),
        ),
        if (widget.collapsible)
          AnimatedRotation(
            turns: _open ? .5 : 0,
            duration: const Duration(milliseconds: 220),
            child: Icon(
              Icons.keyboard_arrow_down,
              size: r.icon(16),
              color: AppColors.primaryBlue,
            ),
          ),
      ],
    );

    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        r.gapH(8),
        for (var i = 0; i < guidelines.length; i++)
          Padding(
            padding: EdgeInsets.only(
              bottom: i == guidelines.length - 1 ? 0 : r.h(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  guidelines[i].category.toUpperCase(),
                  style: TextStyle(
                    fontSize: r.sp(8.5),
                    fontWeight: FontWeight.w700,
                    letterSpacing: .3,
                    color: AppColors.primaryBlue,
                  ),
                ),
                if (guidelines[i].title.isNotEmpty)
                  Text(
                    guidelines[i].title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: r.sp(12),
                    ),
                  ),
                if (guidelines[i].description.isNotEmpty)
                  Text(
                    guidelines[i].description,
                    style: TextStyle(
                      fontSize: r.sp(11),
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: r.allPadding(12, tablet: 13, desktop: 13),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withValues(alpha: .08),
        borderRadius: r.borderRadius(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          widget.collapsible
              ? InkWell(
                  onTap: () => setState(() => _open = !_open),
                  child: header,
                )
              : header,
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _open ? list : const SizedBox(width: double.infinity),
            ),
          ),
        ],
      ),
    );
  }
}

/// The 4 caregiver-instruction groups inside one amber-tinted box —
/// today's plain-card version already listed all 4, kept here with the
/// same tint language the rest of Program Guidance now uses.
///
/// [collapsible] (see `GuidanceBody`) — `false` on mobile (static),
/// `true` on tablet/desktop (its own independent accordion).
class CaregiverInstructionsBox extends StatefulWidget {
  final Responsive r;
  final CaregiverInstructions instructions;
  final bool collapsible;

  const CaregiverInstructionsBox({
    required this.r,
    required this.instructions,
    this.collapsible = false,
  });

  @override
  State<CaregiverInstructionsBox> createState() =>
      CaregiverInstructionsBoxState();
}

class CaregiverInstructionsBoxState extends State<CaregiverInstructionsBox> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final instructions = widget.instructions;

    final groups = {
      'Communication': instructions.communication,
      'Reward System': instructions.rewardSystem,
      'Routine Support': instructions.routineSupport,
      'What to Watch For': instructions.observationPoints,
    }..removeWhere((_, items) => items.isEmpty);

    if (groups.isEmpty) return const SizedBox.shrink();

    final header = Row(
      children: [
        Icon(
          Icons.family_restroom_outlined,
          size: r.icon(14, tablet: 15, desktop: 16),
          color: const Color(0xFF9A6B00),
        ),
        r.gapW(6),
        Expanded(
          child: Text(
            'Caregiver Instructions',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: r.sp(12.5, tablet: 13.5, desktop: 14),
              color: const Color(0xFF9A6B00),
            ),
          ),
        ),
        if (widget.collapsible)
          AnimatedRotation(
            turns: _open ? .5 : 0,
            duration: const Duration(milliseconds: 220),
            child: Icon(
              Icons.keyboard_arrow_down,
              size: r.icon(16),
              color: const Color(0xFF9A6B00),
            ),
          ),
      ],
    );

    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        r.gapH(8),
        for (final entry in groups.entries)
          Padding(
            padding: EdgeInsets.only(
              bottom: entry.key == groups.keys.last ? 0 : r.h(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  entry.key,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: r.sp(11),
                  ),
                ),
                for (final item in entry.value)
                  Padding(
                    padding: EdgeInsets.only(top: r.h(2)),
                    child: Text(
                      '•  $item',
                      style: TextStyle(
                        fontSize: r.sp(11),
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: r.allPadding(12, tablet: 13, desktop: 13),
      decoration: BoxDecoration(
        color: AppColors.warmYellow.withValues(alpha: .14),
        borderRadius: r.borderRadius(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          widget.collapsible
              ? InkWell(
                  onTap: () => setState(() => _open = !_open),
                  child: header,
                )
              : header,
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _open ? list : const SizedBox(width: double.infinity),
            ),
          ),
        ],
      ),
    );
  }
}
