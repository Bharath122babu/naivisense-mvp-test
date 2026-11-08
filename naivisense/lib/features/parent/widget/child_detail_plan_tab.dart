import 'package:naivisense/shared/widgets/plan_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/models/diet_plan.dart';
import 'package:naivisense/data/models/goal.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/data/models/scheduled_session_model.dart';
import 'package:naivisense/features/parent/widget/accepted_goals_section.dart';
import 'package:naivisense/features/parent/widget/diet_plan_section.dart';
import 'package:naivisense/features/parent/widget/home_plan.dart';
import 'package:naivisense/features/parent/widget/scheduled_sessions.dart';

/// Plan tab — §3c of the approved Parent redesign. Composes the existing
/// home-plan, diet-plan, goals and recurring-schedule sections unchanged
/// (same providers, same widgets); this tab only owns their layout/grouping.
///
/// Mobile keeps the already-approved single stacked column. Tablet/desktop
/// split into two columns per the approved design's Child Detail dashboard
/// (sessions + goals left, diet plan right) — same sections, same data,
/// just grouped side by side instead of one long scroll.
class ChildDetailPlanTab extends StatelessWidget {
  final AsyncValue<HomePlanModel?> plan;
  final AsyncValue<DietPlanModel?> dietPlan;
  final AsyncValue<List<GoalModel>> goals;
  final AsyncValue<List<ScheduledSessionModel>> scheduledSession;

  const ChildDetailPlanTab({
    super.key,
    required this.plan,
    required this.dietPlan,
    required this.goals,
    required this.scheduledSession,
  });

  @override
  Widget build(BuildContext context) {
    return PlanSections(
      labels: const ['Home plan', 'Diet plan', 'Goals', 'Schedule'],
      sections: [
        HomePlanSection(plan: plan),
        DietPlanSection(dietPlan: dietPlan),
        AcceptedGoalsSection(goals: goals),
        ScheduledSessions(scheduledSession: scheduledSession),
      ],
    );
  }
}
