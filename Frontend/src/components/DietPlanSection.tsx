import React, { useState } from 'react';
import { Alert, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../auth/AuthProvider';
import { data } from '../data/repositories';
import type { Child, DietPlan, Meal, AiHomePlanDraft } from '../data/domain';
import { planCurrent } from '../lib/schedule';
import { useRemote } from '../hooks/useRemote';
import { Action, Empty, InlineError, LoadState, NoticeBanner, Panel, RecordRow, SectionHeading, Tag } from './Ui';
import { Icon } from './Icons';
import { color, round, space, typography } from '../theme/tokens';
import { asMessage, ApiError } from '../api/client';
import { EditableDietPlan, type EditableDietData } from './EditableDietPlan';
import { DietMealCheckIn } from './DietMealCheckIn';

function optional<T>(promiseFn: () => Promise<T>): Promise<T | null> {
  return promiseFn().catch((err) => {
    if (err instanceof ApiError && err.status === 404) return null;
    throw err;
  });
}

export function DietPlanSection({ child, parent }: { child: Child; parent?: boolean }) {
  const router = useRouter();
  const { state } = useAuth();
  const role = state.user?.role;
  const childId = child._id;

  const canEdit = role === 'dietician' || role === 'therapist' || role === 'center_head';

  const activePlan = useRemote(() => optional(() => data.dietPlans.active(childId)), [childId]);
  const pendingDraft = useRemote(
    () => (canEdit ? optional(() => data.dietPlans.pendingDraft(childId)) : Promise.resolve(null)),
    [childId, canEdit]
  );

  const [mode, setMode] = useState<'view' | 'edit-draft' | 'edit-approved'>('view');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const reloadAll = async () => {
    await Promise.allSettled([activePlan.reload(), pendingDraft.reload()]);
  };

  const generateAiDraft = async () => {
    setBusy(true);
    setError(null);
    try {
      await data.dietPlans.generateDraft(childId);
      await reloadAll();
      Alert.alert('AI Draft Generated', 'A personalized nutrition plan draft has been prepared for clinical review.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const approveDraft = async (draftId: string) => {
    setBusy(true);
    setError(null);
    try {
      await data.dietPlans.approveDraft(draftId);
      await reloadAll();
      Alert.alert('Diet Plan Approved', 'The nutrition plan is now active and accessible to the family.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const saveDraft = async (draftId: string, updated: EditableDietData) => {
    setBusy(true);
    setError(null);
    try {
      await data.dietPlans.updateDraft(draftId, updated as unknown as Record<string, unknown>);
      await reloadAll();
      setMode('view');
      Alert.alert('Draft Updated', 'The nutrition plan draft has been saved.');
    } catch (e) {
      setError(asMessage(e));
      throw e;
    } finally {
      setBusy(false);
    }
  };

  const saveApprovedPlan = async (planId: string, updated: EditableDietData) => {
    setBusy(true);
    setError(null);
    try {
      await data.dietPlans.updateApprovedPlan(planId, updated as unknown as Record<string, unknown>);
      await reloadAll();
      setMode('view');
      Alert.alert('Plan Updated', 'Changes to the active nutrition plan were saved successfully.');
    } catch (e) {
      setError(asMessage(e));
      throw e;
    } finally {
      setBusy(false);
    }
  };

  const draft = pendingDraft.data;
  const draftContent = draft?.structured_content as Partial<DietPlan> | undefined;
  const plan = activePlan.data;

  // Editing draft mode
  if (mode === 'edit-draft' && draft) {
    return (
      <EditableDietPlan
        initialPlan={draftContent}
        isDraft={true}
        onSave={(data) => saveDraft(draft._id, data)}
        onCancel={() => setMode('view')}
        onRegenerate={generateAiDraft}
      />
    );
  }

  // Editing active plan mode
  if (mode === 'edit-approved' && plan) {
    return (
      <EditableDietPlan
        initialPlan={plan}
        isDraft={false}
        onSave={(data) => saveApprovedPlan(plan._id, data)}
        onCancel={() => setMode('view')}
      />
    );
  }

  return (
    <View style={styles.container}>
      <LoadState
        loading={activePlan.loading || pendingDraft.loading}
        error={activePlan.error ?? pendingDraft.error}
        retry={() => void reloadAll()}
      >
        <InlineError message={error} />

        {/* 1. Pending AI Draft Queue Banner */}
        {canEdit && draft ? (
          <Panel style={styles.draftPanel}>
            <NoticeBanner
              tone="warning"
              title="Pending AI Nutrition Draft"
              message="A proposed diet plan was drafted using child allergies, sensory preferences, and nutritional context."
            />

            <View style={styles.draftContentPreview}>
              <Text style={styles.draftTitle}>
                {draftContent?.title || 'Proposed Nutrition Plan'}
              </Text>
              {draftContent?.description ? (
                <Text style={styles.draftDesc}>{draftContent.description}</Text>
              ) : null}

              <Text style={styles.subHeading}>
                Proposed Meals ({(draftContent?.meals ?? []).length}):
              </Text>
              {(draftContent?.meals ?? []).map((m: Meal, i: number) => (
                <RecordRow
                  key={m.meal_id || i}
                  title={m.name || `Meal ${i + 1}`}
                  description={[m.meal_time, m.description].filter(Boolean).join(' · ')}
                  icon="diet"
                  right={m.scheduled_time || undefined}
                />
              ))}
            </View>

            <View style={styles.btnRow}>
              <View style={{ flex: 1 }}>
                <Action
                  label="Approve Diet Plan"
                  busy={busy}
                  icon="check-circle"
                  onPress={() =>
                    Alert.alert(
                      'Approve Diet Plan',
                      'Activate this nutrition plan? This will replace any previous active diet plan and notify the family.',
                      [
                        { text: 'Cancel', style: 'cancel' },
                        { text: 'Approve', onPress: () => void approveDraft(draft._id) },
                      ]
                    )
                  }
                />
              </View>
              <View style={{ flex: 1 }}>
                <Action
                  label="Edit Draft Details"
                  secondary
                  icon="edit"
                  onPress={() => setMode('edit-draft')}
                />
              </View>
            </View>
          </Panel>
        ) : null}

        {/* 2. Active Approved Diet Plan */}
        {plan ? (
          <Panel style={styles.activePlanPanel}>
            <View style={styles.planHeaderRow}>
              <View style={{ flex: 1 }}>
                <View style={{ flexDirection: 'row', alignItems: 'center', gap: space.xs, marginBottom: 4 }}>
                  <Tag tone={planCurrent(plan) ? 'teal' : 'amber'} size="compact">
                    {planCurrent(plan) ? 'Active Nutritional Plan' : 'Past Plan'}
                  </Tag>
                </View>
                <Text style={styles.planTitle}>{plan.title || 'Personalized Diet Chart'}</Text>
              </View>
            </View>

            {plan.notes ? <Text style={styles.planDescription}>{plan.notes}</Text> : null}

            {/* Meals List */}
            <SectionHeading count={(plan.meals ?? []).length}>Scheduled Daily Meals</SectionHeading>
            {(plan.meals ?? []).map((meal: Meal, idx: number) => {
              const foods = Array.isArray(meal.foods)
                ? meal.foods.map((f) => (typeof f === 'string' ? f : f.name || 'Food item')).join(', ')
                : '';
              return (
                <View key={meal.meal_id || idx} style={styles.mealItem}>
                  <View style={styles.mealTop}>
                    <Text style={styles.mealName}>{meal.name || `Meal ${idx + 1}`}</Text>
                    <Tag tone="blue" size="compact">
                      {meal.meal_time || 'Meal'}
                    </Tag>
                  </View>
                  {foods ? <Text style={styles.mealFoods}>Includes: {foods}</Text> : null}
                  {meal.description ? <Text style={styles.mealDesc}>{meal.description}</Text> : null}
                </View>
              );
            })}

            {/* Parent Meal Logging */}
            {parent && <DietMealCheckIn plan={plan} />}

            {/* Clinician Action Buttons */}
            {canEdit && (
              <View style={{ marginTop: space.md, gap: space.sm }}>
                <Action
                  label="Edit Approved Plan"
                  secondary
                  icon="edit"
                  onPress={() => setMode('edit-approved')}
                />
                <Action
                  label="Generate Replacement AI Draft"
                  secondary
                  busy={busy}
                  icon="refresh"
                  onPress={() =>
                    Alert.alert(
                      'Generate Replacement Draft',
                      'Generate a new AI nutrition draft? This will not alter the active plan until approved.',
                      [
                        { text: 'Cancel', style: 'cancel' },
                        { text: 'Generate', onPress: () => void generateAiDraft() },
                      ]
                    )
                  }
                />
              </View>
            )}
          </Panel>
        ) : !draft ? (
          <View style={styles.emptyContainer}>
            <Empty
              title="No active diet plan recorded"
              detail="Personalized pediatric nutrition plans outline daily meal schedules, sensory feeding adaptations, and allergen guidance."
              icon="diet"
            />
            {canEdit && (
              <View style={styles.emptyActionRow}>
                <Action
                  label="Generate AI Diet Plan"
                  busy={busy}
                  icon="activity"
                  onPress={() => void generateAiDraft()}
                />
                <Action
                  label="Author Manual Diet Chart"
                  secondary
                  icon="plus"
                  onPress={() =>
                    router.push({ pathname: '/(app)/diet/new', params: { childId } })
                  }
                />
                <Action
                  label="Request Dietician Review"
                  secondary
                  icon="diet"
                  onPress={() =>
                    router.push({ pathname: '/(app)/diet/requests', params: { childId } })
                  }
                />
              </View>
            )}
          </View>
        ) : null}
      </LoadState>
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    marginBottom: space.lg,
  },
  draftPanel: {
    borderLeftWidth: 4,
    borderLeftColor: color.warning,
    marginBottom: space.lg,
  },
  draftContentPreview: {
    marginVertical: space.md,
  },
  draftTitle: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  draftDesc: {
    fontSize: typography.size.body,
    color: color.inkSecondary,
    marginTop: 4,
  },
  subHeading: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
    color: color.inkSecondary,
    marginTop: space.md,
    marginBottom: space.xs,
    textTransform: 'uppercase',
  },
  btnRow: {
    flexDirection: 'row',
    gap: space.sm,
    marginTop: space.sm,
  },
  activePlanPanel: {
    borderLeftWidth: 4,
    borderLeftColor: color.teal,
    marginBottom: space.md,
  },
  planHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    marginBottom: space.xs,
  },
  planTitle: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  planDescription: {
    fontSize: typography.size.body,
    color: color.inkSecondary,
    marginVertical: space.xs,
  },
  mealItem: {
    backgroundColor: color.surfaceMuted,
    borderRadius: round.md,
    padding: space.sm,
    marginBottom: space.xs,
    borderWidth: 1,
    borderColor: color.border,
  },
  mealTop: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: 2,
  },
  mealName: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  mealFoods: {
    fontSize: typography.size.small,
    color: color.teal,
    fontWeight: typography.weight.medium,
    marginTop: 2,
  },
  mealDesc: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    marginTop: 2,
  },
  emptyContainer: {
    marginVertical: space.md,
  },
  emptyActionRow: {
    marginTop: space.md,
    gap: space.sm,
  },
});
