import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/assessments/data/assessment_domains.dart';
import 'package:naivisense/features/assessments/widget/behavioral_item_card.dart';
import 'package:naivisense/features/assessments/widget/responsive_item_grid.dart';
import 'package:naivisense/features/assessments/widget/sensory_item_card.dart';
import 'package:naivisense/features/assessments/widget/standard_itemcard.dart';

/// One assessment domain's items. The colored domain header + score
/// legend used to be drawn here, once per page, inside the scrollable
/// content — both now live once in `AssessmentStepHeader`, hoisted above
/// the `PageView` in `AssessmentWizardScreen`, so this page is just the
/// item list. Content width matches `Responsive.assessmentContentMaxWidth`
/// (a wider, viewport-scaling cap scoped to the assessment wizard —
/// `Responsive.maxWidth` is shared app-wide and was the real source of the
/// "narrow column, huge empty desktop margins" complaint). All three
/// domain types now share `ResponsiveItemGrid`, going up to 2-3 columns
/// depending on available width and how much each item type's controls
/// need (a plain rating/toggle can go wider than one with a slider +
/// text field) — full-width, single-item-per-row was previously true for
/// every behavioral/sensory page (16 and 6 items) regardless of screen
/// size, which was the biggest remaining source of unnecessary scrolling.
class DomainPage extends StatelessWidget {
  final AssessmentDomain domain;
  final Map<String, dynamic> data;
  final void Function(String key, dynamic val) onChanged;

  const DomainPage({
    super.key,
    required this.domain,
    required this.data,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final contentMaxWidth = r.assessmentContentMaxWidth;

    Widget wrapContent(Widget child) {
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: contentMaxWidth),
          child: child,
        ),
      );
    }

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        r.horizontalPadding,
        r.h(12, tablet: 14, desktop: 16),
        r.horizontalPadding,
        r.h(10, tablet: 12, desktop: 14),
      ),
      children: [
        if (domain.type == DomainType.standard)
          wrapContent(
            ResponsiveItemGrid(
              minItemWidth: 300,
              maxColumns: 3,
              children: domain.items.map((item) {
                return StandardItemCard(
                  item: item,
                  data: data[item.key] as Map<String, dynamic>? ?? {},
                  color: domain.color,
                  onChanged: (value) => onChanged(item.key, value),
                );
              }).toList(),
            ),
          ),

        if (domain.type == DomainType.behavioral)
          wrapContent(
            ResponsiveItemGrid(
              minItemWidth: 320,
              maxColumns: 3,
              children: domain.items.map((item) {
                return BehavioralItemCard(
                  item: item,
                  data: data[item.key] as Map<String, dynamic>? ?? {},
                  onChanged: (val) => onChanged(item.key, val),
                );
              }).toList(),
            ),
          ),

        if (domain.type == DomainType.sensory) ...[
          wrapContent(
            Padding(
              padding: EdgeInsets.only(
                bottom: r.h(12, tablet: 14, desktop: 16),
              ),
              child: Text(
                'For each sensory modality, select whether the child is Seeking, Avoiding, or Typical, then rate the severity.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: r.sp(12, tablet: 13, desktop: 14),
                ),
              ),
            ),
          ),

          wrapContent(
            ResponsiveItemGrid(
              minItemWidth: 320,
              maxColumns: 2,
              children: domain.items.map((item) {
                return SensoryItemCard(
                  item: item,
                  data: data[item.key] as Map<String, dynamic>? ?? {},
                  color: domain.color,
                  onChanged: (val) => onChanged(item.key, val),
                );
              }).toList(),
            ),
          ),
        ],

        // The bottom nav is a normal Column sibling below the PageView
        // (see AssessmentWizardScreen), not a floating overlay, so the
        // PageView is already sized to leave room for it — this only
        // needs to be a small closing gap, not a large spacer.
        r.gapH(16, tablet: 20, desktop: 24),
      ],
    );
  }
}
