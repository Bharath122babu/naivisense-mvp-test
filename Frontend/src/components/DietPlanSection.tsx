import React, { useMemo, useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../auth/AuthProvider';
import { data } from '../data/repositories';
import type { AiHomePlanDraft, Child, DietPlan, Meal } from '../data/domain';
import { recordId } from '../data/domain';
import { planCurrent } from '../lib/schedule';
import { useRemote } from '../hooks/useRemote';
import {
  Button,
  Card,
  ConfirmationDialog,
  EmptyState,
  InlineError,
  LoadState,
  NoticeBanner,
  RecordRow,
  SectionHeader,
  Tag,
} from './Ui';
import { borders, colors, radius, space, typography, typographyStyles } from '../theme/tokens';
import { ApiError, asMessage } from '../api/client';
import { EditableDietPlan, type EditableDietData } from './EditableDietPlan';
import { DietMealCheckIn } from './DietMealCheckIn';
import { sortMealsByTime } from './child/helpers';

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
  const childId = recordId(child);

  const canViewDraft = role !== 'parent' && role !== 'platform_admin';
  const canEdit = role === 'dietician' || role === 'therapist';
  const canRequest = role === 'therapist' || role === 'center_head';

  const activePlan = useRemote(() => optional(() => data.dietPlans.active(childId)), [childId]);
  const pendingDraft = useRemote<AiHomePlanDraft | null>(
    () => (canViewDraft ? optional(() => data.dietPlans.pendingDraft(childId)) : Promise.resolve(null)),
    [childId, canViewDraft]
  );

  const activePlanId = activePlan.data ? recordId(activePlan.data) : '';
  const mealLogs = useRemote(
    () => (activePlanId ? data.care.mealLogs(activePlanId) : Promise.resolve([])),
    [activePlanId]
  );

  const loggedMealIds = useMemo(() => {
    const set = new Set<string>();
    for (const log of mealLogs.data ?? []) {
      const mid = (log as Record<string, unknown>).meal_id;
      if (typeof mid === 'string' && mid) set.add(mid);
    }
    return set;
  }, [mealLogs.data]);

  const [mode, setMode] = useState<'view' | 'edit-draft' | 'edit-approved'>('view');
  const [confirmAction, setConfirmAction] = useState<'approve' | 'generate' | null>(null);
  const [busy, setBusy] = useState(false);
  const [feedback, setFeedback] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const reloadAll = async () => {
    await Promise.allSettled([activePlan.reload(), pendingDraft.reload(), mealLogs.reload()]);
  };

  const generateAiDraft = async () => {
    setConfirmAction(null);
    setBusy(true);
    setError(null);
    setFeedback(null);
    try {
      await data.dietPlans.generateDraft(childId);
      setMode('view');
      await reloadAll();
      setFeedback('A personalized nutrition draft has been prepared for clinical review.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const approveDraft = async (draftId: string) => {
    setConfirmAction(null);
    setBusy(true);
    setError(null);
    setFeedback(null);
    try {
      await data.dietPlans.approveDraft(draftId);
      setMode('view');
      await reloadAll();
      setFeedback('The nutrition plan is now active and visible to caregivers.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const saveDraft = async (draftId: string, updatedAt: string | undefined, updated: EditableDietData) => {
    setBusy(true);
    setError(null);
    setFeedback(null);
    try {
      await data.dietPlans.updateDraft(
        draftId,
        updated as unknown as Record<string, unknown>,
        updatedAt
      );
      await reloadAll();
      setMode('view');
      setFeedback('Nutrition plan draft saved.');
    } catch (e) {
      setError(asMessage(e));
      throw e;
    } finally {
      setBusy(false);
    }
  };

  const saveApprovedPlan = async (planId: string, updatedAt: string | undefined, updated: EditableDietData) => {
    setBusy(true);
    setError(null);
    setFeedback(null);
    try {
      await data.dietPlans.updateApprovedPlan(
        planId,
        updated as unknown as Record<string, unknown>,
        updatedAt
      );
      await reloadAll();
      setMode('view');
      setFeedback('Changes to the active nutrition plan saved.');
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

  if (mode === 'edit-draft' && draft && canEdit) {
    return (
      <EditableDietPlan
        initialPlan={draftContent}
        isDraft={true}
        onSave={(planData) => saveDraft(draft._id, draft.updated_at, planData)}
        onCancel={() => setMode('view')}
        onRegenerate={generateAiDraft}
      />
    );
  }

  if (mode === 'edit-approved' && plan && canEdit) {
    return (
      <EditableDietPlan
        initialPlan={plan}
        isDraft={false}
        loggedMealIds={loggedMealIds}
        onSave={(planData) => saveApprovedPlan(plan._id, plan.updated_at, planData)}
        onCancel={() => setMode('view')}
      />
    );
  }

  return (
    <View style={localStyles.container}>
      {feedback ? <NoticeBanner tone="teal" title="Nutrition Plan Updated" message={feedback} /> : null}

      <LoadState
        loading={activePlan.loading || pendingDraft.loading}
        error={activePlan.error ?? pendingDraft.error}
        retry={() => void reloadAll()}
      >
        <InlineError message={error} />

        {canViewDraft && draft ? (
          <Card variant="standard" style={localStyles.draftCard}>
            <NoticeBanner
              tone="warning"
              title="Pending AI Nutrition Draft"
              message="Proposed diet chart drafted from child allergies, sensory profile, and clinical notes."
            />

            <View style={localStyles.draftContentPreview}>
              <Text style={localStyles.draftTitle}>
                {draftContent?.title || 'Proposed Nutrition Plan'}
              </Text>
              {draftContent?.description ? (
                <Text style={localStyles.draftDesc}>{draftContent.description}</Text>
              ) : null}

              <Text style={localStyles.subHeading}>
                Proposed Meals ({(draftContent?.meals ?? []).length})
              </Text>
              {sortMealsByTime(draftContent?.meals).map((m: Meal, i: number) => (
                <RecordRow
                  key={m.meal_id || i}
                  title={m.name || `Meal ${i + 1}`}
                  description={[m.meal_time, m.description].filter(Boolean).join(' · ')}
                  icon="diet"
                  right={m.scheduled_time || undefined}
                />
              ))}
            </View>

            {canEdit ? (
              <View style={localStyles.btnRow}>
                <Button
                  label="Edit Draft"
                  variant="outline"
                  size="small"
                  leadingIcon="edit"
                  fullWidth={false}
                  onPress={() => setMode('edit-draft')}
                />
                <Button
                  label="Approve Diet Plan"
                  variant="primary"
                  size="small"
                  leadingIcon="check-circle"
                  fullWidth={false}
                  loading={busy}
                  onPress={() => setConfirmAction('approve')}
                />
              </View>
            ) : (
              <NoticeBanner
                tone="info"
                title="Read-Only Draft Preview"
                message="Only a dietician or assigned therapist can modify or approve pending diet drafts."
              />
            )}
          </Card>
        ) : null}

        {plan ? (
          <Card variant="clinical" style={localStyles.activePlanCard}>
            <View style={localStyles.planHeaderRow}>
              <View style={{ flex: 1 }}>
                <View style={localStyles.tagRow}>
                  <Tag tone={planCurrent(plan) ? 'teal' : 'amber'} size="compact">
                    {planCurrent(plan) ? 'Active Nutritional Plan' : 'Past Plan'}
                  </Tag>
                </View>
                <Text style={localStyles.planTitle}>{plan.title || 'Personalized Diet Chart'}</Text>
              </View>
            </View>

            {plan.notes ? <Text style={localStyles.planDescription}>{plan.notes}</Text> : null}

            <SectionHeader title="Scheduled Daily Meals" count={(plan.meals ?? []).length} />
            {sortMealsByTime(plan.meals).map((meal: Meal, idx: number) => {
              const foods = Array.isArray(meal.foods)
                ? meal.foods.map((f) => (typeof f === 'string' ? f : f.name || 'Food item')).join(', ')
                : '';
              return (
                <View key={meal.meal_id || idx} style={localStyles.mealItem}>
                  <View style={localStyles.mealTop}>
                    <Text style={localStyles.mealName}>{meal.name || `Meal ${idx + 1}`}</Text>
                    <Tag tone="blue" size="compact">
                      {meal.meal_time || 'Meal'}
                    </Tag>
                  </View>
                  {foods ? <Text style={localStyles.mealFoods}>Includes: {foods}</Text> : null}
                  {meal.description ? <Text style={localStyles.mealDesc}>{meal.description}</Text> : null}
                </View>
              );
            })}

            {parent ? <DietMealCheckIn plan={plan} /> : null}

            {canEdit ? (
              <View style={localStyles.actionsColumn}>
                <Button
                  label="Edit Approved Plan"
                  variant="secondary"
                  size="small"
                  leadingIcon="edit"
                  fullWidth={false}
                  onPress={() => setMode('edit-approved')}
                />
                <Button
                  label="Generate Replacement Draft"
                  variant="outline"
                  size="small"
                  leadingIcon="refresh"
                  fullWidth={false}
                  loading={busy}
                  onPress={() => setConfirmAction('generate')}
                />
              </View>
            ) : null}
          </Card>
        ) : !draft ? (
          <View style={localStyles.emptyContainer}>
            <EmptyState
              title="No active diet plan recorded"
              detail="Personalized pediatric nutrition plans outline daily meal schedules, sensory adaptations, and allergen safety."
              icon="diet"
            />
            {(canEdit || canRequest) ? (
              <View style={localStyles.emptyActionRow}>
                {canEdit ? (
                  <>
                    <Button
                      label="Generate AI Diet Plan"
                      variant="primary"
                      size="small"
                      leadingIcon="activity"
                      fullWidth={false}
                      loading={busy}
                      onPress={() => setConfirmAction('generate')}
                    />
                    <Button
                      label="Author Manual Diet Chart"
                      variant="secondary"
                      size="small"
                      leadingIcon="plus"
                      fullWidth={false}
                      onPress={() => router.push({ pathname: '/(app)/diet/new', params: { childId } })}
                    />
                  </>
                ) : null}
                {canRequest ? (
                  <Button
                    label="Request Dietician Review"
                    variant="outline"
                    size="small"
                    leadingIcon="diet"
                    fullWidth={false}
                    onPress={() => router.push({ pathname: '/(app)/diet/requests', params: { childId } })}
                  />
                ) : null}
              </View>
            ) : null}
          </View>
        ) : null}
      </LoadState>

      <ConfirmationDialog
        visible={confirmAction === 'approve'}
        title="Approve Diet Plan?"
        message="Activate this nutrition plan for caregivers and retire any previous active diet plan?"
        confirmLabel="Approve Plan"
        loading={busy}
        onConfirm={() => {
          if (draft) void approveDraft(draft._id);
        }}
        onCancel={() => setConfirmAction(null)}
      />

      <ConfirmationDialog
        visible={confirmAction === 'generate'}
        title="Generate AI Nutrition Draft?"
        message="Create a new AI nutrition draft from the child's allergy and feeding baseline? Active plans stay unchanged until approved."
        confirmLabel="Generate Draft"
        loading={busy}
        onConfirm={() => void generateAiDraft()}
        onCancel={() => setConfirmAction(null)}
      />
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    marginBottom: space.lg,
    gap: space.md,
  },
  draftCard: {
    borderLeftWidth: borders.thick + 1,
    borderLeftColor: colors.warning,
  },
  draftContentPreview: {
    marginVertical: space.md,
  },
  draftTitle: {
    ...typographyStyles.sectionTitle,
  },
  draftDesc: {
    ...typographyStyles.bodySecondary,
    marginTop: space.xs,
  },
  subHeading: {
    ...typographyStyles.label,
    marginTop: space.md,
    marginBottom: space.xs,
  },
  btnRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.sm,
  },
  activePlanCard: {
    marginBottom: space.md,
  },
  planHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    marginBottom: space.xs,
  },
  tagRow: {
    flexDirection: 'row',
    marginBottom: space.xs,
  },
  planTitle: {
    ...typographyStyles.sectionTitle,
  },
  planDescription: {
    ...typographyStyles.bodySecondary,
    marginVertical: space.xs,
  },
  mealItem: {
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    padding: space.sm,
    marginBottom: space.xs,
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  mealTop: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.xxs,
  },
  mealName: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
  },
  mealFoods: {
    ...typographyStyles.caption,
    color: colors.accentDeep,
    fontWeight: typography.weight.medium,
    marginTop: space.xxs,
  },
  mealDesc: {
    ...typographyStyles.caption,
    marginTop: space.xxs,
  },
  actionsColumn: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginTop: space.md,
  },
  emptyContainer: {
    marginVertical: space.sm,
    gap: space.md,
  },
  emptyActionRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
});
