import 'package:naivisense/shared/widgets/plan_sections.dart';
import 'package:flutter/material.dart';
import 'package:naivisense/data/models/ai_draft.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/diet_plan.dart';
import 'package:naivisense/data/models/goal.dart';
import 'package:naivisense/data/models/home_plan.dart';
import 'package:naivisense/features/therapist/providers/therapist_provider.dart'
    show HomePlanState, DietPlanState;
import 'package:naivisense/features/therapist/widgets/child/ai_drafts_section.dart';
import 'package:naivisense/features/therapist/widgets/child/diet_plan_section.dart';
import 'package:naivisense/features/therapist/widgets/child/goals_section.dart';
import 'package:naivisense/features/therapist/widgets/child/home_plan_section.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Plan tab — matches Parent's Plan tab role (Home Plan / Diet Plan /
/// Goals grouped together) while preserving every Therapist-only
/// capability Parent doesn't have: AI draft generation/approval
/// (`AiDraftsSection`) and the approve/update flows inside
/// `HomePlanSection`/`DietPlanSection` (`EditableHomePlan`/
/// `EditableDietPlan`, untouched). 2-column on tablet/desktop (Home Plan
/// + Goals left, Diet Plan + AI Drafts right), stacked on mobile.
class TherapistPlanTab extends StatelessWidget {
  final ChildModel child;
  final AsyncValue<HomePlanModel?> activeHomePlan;
  final HomePlanState homePlanDraftState;
  final AsyncValue<DietPlanModel?> approvedDietPlan;
  final DietPlanState dietPlanDraftState;
  final AsyncValue<List<GoalModel>> goals;
  final AsyncValue<List<AiDraftModel>> aiDrafts;

  const TherapistPlanTab({
    super.key,
    required this.child,
    required this.activeHomePlan,
    required this.homePlanDraftState,
    required this.approvedDietPlan,
    required this.dietPlanDraftState,
    required this.goals,
    required this.aiDrafts,
  });

  @override
  Widget build(BuildContext context) {
    return PlanSections(
      labels: const ['Home plan', 'Diet plan', 'Goals', 'AI drafts'],
      sections: [
        HomePlanSection(
          child: child,
          activePlan: activeHomePlan,
          generatedPlan: homePlanDraftState,
        ),
        DietPlanSection(
          child: child,
          approvedPlan: approvedDietPlan,
          generatedPlan: dietPlanDraftState,
        ),
        GoalsSection(goals: goals),
        AiDraftsSection(child: child, aiDrafts: aiDrafts),
      ],
    );
  }
}
