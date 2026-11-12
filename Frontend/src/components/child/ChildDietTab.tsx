import React, { useMemo, useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useAuth } from '../../auth/AuthProvider';
import { ApiError, asMessage } from '../../api/client';
import { data } from '../../data/repositories';
import type {
  AiHomePlanDraft,
  Child,
  DietPlan,
  DietRequestItem,
  Meal,
  User,
} from '../../data/domain';
import { prettyDate, recordId } from '../../data/domain';
import { useRemote } from '../../hooks/useRemote';
import { planCurrent } from '../../lib/schedule';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import {
  Button,
  Card,
  ConfirmationDialog,
  EmptyState,
  FormField,
  InlineError,
  LoadState,
  NoticeBanner,
  RecordRow,
  SectionHeader,
  SelectField,
  StatusBadge,
  Tag,
} from '../Ui';
import { Icon } from '../Icons';
import { EditableDietPlan, type EditableDietData } from '../EditableDietPlan';
import { DietMealCheckIn } from '../DietMealCheckIn';
import {
  formatPlanRecurrence,
  normalizeGuidelineEntry,
  normalizeMealFood,
  sortMealsByTime,
  type ChildProfileCapabilities,
} from './helpers';

function optional<T>(load: () => Promise<T>): Promise<T | null> {
  return load().catch((error: unknown) => {
    if (error instanceof ApiError && error.status === 404) return null;
    throw error;
  });
}

export interface ChildDietTabProps {
  child: Child;
  caps: ChildProfileCapabilities;
  onOpenNewDiet: () => void;
  onOpenDietRequests: () => void;
  onDataChanged?: () => void;
}

/**
 * Integrated Nutrition & Diet workspace respecting strict FastAPI RBAC:
 * - Pending AI draft preview/edit/approve (mutations limited to therapist & dietician)
 * - Active diet plan (meals sorted Breakfast->Lunch->Snack->Dinner, allergen & safety guidelines)
 * - Dietician consultation queue (therapist/center_head request, center_head dietician assignment, dietician advancement)
 * - Parent meal logging check-in + meal verification history
 */
export function ChildDietTab({
  child,
  caps,
  onOpenNewDiet,
  onOpenDietRequests,
  onDataChanged,
}: ChildDietTabProps) {
  const childId = recordId(child);
  const { state } = useAuth();
  const isParent = state.user?.role === 'parent';

  const activePlan = useRemote<DietPlan | null>(
    () => optional(() => data.dietPlans.active(childId)),
    [childId]
  );

  const pendingDraft = useRemote<AiHomePlanDraft | null>(
    () =>
      caps.canViewPendingDietDraft
        ? optional(() => data.dietPlans.pendingDraft(childId))
        : Promise.resolve(null),
    [childId, caps.canViewPendingDietDraft]
  );

  const activePlanId = activePlan.data ? recordId(activePlan.data) : '';
  const mealLogs = useRemote<Record<string, unknown>[]>(
    () => (activePlanId ? data.care.mealLogs(activePlanId) : Promise.resolve([])),
    [activePlanId]
  );

  const dietRequests = useRemote<DietRequestItem[]>(
    () => (caps.canViewDietRequests ? data.dietRequests.list(childId) : Promise.resolve([])),
    [childId, caps.canViewDietRequests]
  );

  const dieticians = useRemote<User[]>(
    () => (caps.canAssignDietician ? data.users.staff('dietician') : Promise.resolve([])),
    [caps.canAssignDietician]
  );

  const loggedMealIds = useMemo(() => {
    const set = new Set<string>();
    for (const log of mealLogs.data ?? []) {
      const mid = log.meal_id;
      if (typeof mid === 'string' && mid) set.add(mid);
    }
    return set;
  }, [mealLogs.data]);

  const dieticianOptions = useMemo(
    () =>
      (dieticians.data ?? []).map((u) => ({
        value: recordId(u),
        label: u.name,
        description: u.email || u.phone || 'Clinical Dietician',
      })),
    [dieticians.data]
  );

  const dieticianNames = useMemo(() => {
    const map = new Map<string, string>();
    for (const u of dieticians.data ?? []) {
      map.set(recordId(u), u.name);
    }
    return map;
  }, [dieticians.data]);

  const [mode, setMode] = useState<'view' | 'edit-draft' | 'edit-approved'>('view');
  const [confirmAction, setConfirmAction] = useState<'approve' | 'generate' | null>(null);
  const [planBusy, setPlanBusy] = useState(false);
  const [planError, setPlanError] = useState<string | null>(null);
  const [planFeedback, setPlanFeedback] = useState<string | null>(null);

  // Consultation request creation
  const [showRequestForm, setShowRequestForm] = useState(false);
  const [requestReason, setRequestReason] = useState('');
  const [requestNotes, setRequestNotes] = useState('');
  const [requestBusy, setRequestBusy] = useState(false);
  const [requestError, setRequestError] = useState<string | null>(null);
  const [requestFeedback, setRequestFeedback] = useState<string | null>(null);
  const [rowBusyId, setRowBusyId] = useState<string | null>(null);

  const reloadPlans = async () => {
    await Promise.allSettled([activePlan.reload(), pendingDraft.reload(), mealLogs.reload()]);
  };

  const generateAiDraft = async () => {
    setConfirmAction(null);
    setPlanBusy(true);
    setPlanError(null);
    setPlanFeedback(null);
    try {
      await data.dietPlans.generateDraft(childId);
      setMode('view');
      await reloadPlans();
      setPlanFeedback('Personalized AI nutrition draft created for clinical review.');
      onDataChanged?.();
    } catch (e) {
      setPlanError(asMessage(e));
    } finally {
      setPlanBusy(false);
    }
  };

  const approveDraft = async (draftId: string) => {
    setConfirmAction(null);
    setPlanBusy(true);
    setPlanError(null);
    setPlanFeedback(null);
    try {
      await data.dietPlans.approveDraft(draftId);
      setMode('view');
      await reloadPlans();
      setPlanFeedback('Diet plan approved and activated.');
      onDataChanged?.();
    } catch (e) {
      setPlanError(asMessage(e));
    } finally {
      setPlanBusy(false);
    }
  };

  const saveDraft = async (draftId: string, updatedAt: string | undefined, updated: EditableDietData) => {
    setPlanBusy(true);
    setPlanError(null);
    setPlanFeedback(null);
    try {
      await data.dietPlans.updateDraft(
        draftId,
        updated as unknown as Record<string, unknown>,
        updatedAt
      );
      setMode('view');
      await pendingDraft.reload();
      setPlanFeedback('Pending nutrition draft saved.');
      onDataChanged?.();
    } catch (e) {
      setPlanError(asMessage(e));
      throw e;
    } finally {
      setPlanBusy(false);
    }
  };

  const saveApprovedPlan = async (planId: string, updatedAt: string | undefined, updated: EditableDietData) => {
    setPlanBusy(true);
    setPlanError(null);
    setPlanFeedback(null);
    try {
      await data.dietPlans.updateApprovedPlan(
        planId,
        updated as unknown as Record<string, unknown>,
        updatedAt
      );
      setMode('view');
      await activePlan.reload();
      setPlanFeedback('Active nutrition plan updated.');
      onDataChanged?.();
    } catch (e) {
      setPlanError(asMessage(e));
      throw e;
    } finally {
      setPlanBusy(false);
    }
  };

  const handleSubmitRequest = async () => {
    if (!requestReason.trim()) {
      setRequestError('Enter the clinical reason for requesting a dietician review.');
      return;
    }
    setRequestBusy(true);
    setRequestError(null);
    setRequestFeedback(null);
    try {
      await data.dietRequests.create({
        child_id: childId,
        reason: requestReason.trim(),
        ...(requestNotes.trim() ? { notes: requestNotes.trim() } : {}),
      });
      setRequestReason('');
      setRequestNotes('');
      setShowRequestForm(false);
      await dietRequests.reload();
      setRequestFeedback('Dietician consultation request submitted.');
      onDataChanged?.();
    } catch (e) {
      setRequestError(asMessage(e));
    } finally {
      setRequestBusy(false);
    }
  };

  const handleAssignDietician = async (reqId: string, dieticianId: string) => {
    setRowBusyId(reqId);
    setRequestError(null);
    setRequestFeedback(null);
    try {
      await data.dietRequests.update(reqId, { assigned_dietician_id: dieticianId });
      await dietRequests.reload();
      setRequestFeedback('Assigned dietician updated.');
    } catch (e) {
      setRequestError(asMessage(e));
    } finally {
      setRowBusyId(null);
    }
  };

  const handleAdvanceRequest = async (reqId: string, status: 'accepted' | 'in_progress' | 'completed') => {
    setRowBusyId(reqId);
    setRequestError(null);
    setRequestFeedback(null);
    try {
      await data.dietRequests.update(reqId, { status });
      await dietRequests.reload();
      setRequestFeedback(`Consultation status updated to ${status.replace(/_/g, ' ')}.`);
    } catch (e) {
      setRequestError(asMessage(e));
    } finally {
      setRowBusyId(null);
    }
  };

  const draft = pendingDraft.data;
  const draftContent = draft?.structured_content as Partial<DietPlan> | undefined;
  const plan = activePlan.data;

  if (mode === 'edit-draft' && draft && caps.canManageDietPlan) {
    return (
      <EditableDietPlan
        initialPlan={draftContent}
        isDraft={true}
        onSave={(payload) => saveDraft(draft._id, draft.updated_at, payload)}
        onCancel={() => setMode('view')}
        onRegenerate={generateAiDraft}
      />
    );
  }

  if (mode === 'edit-approved' && plan && caps.canManageDietPlan) {
    return (
      <EditableDietPlan
        initialPlan={plan}
        isDraft={false}
        loggedMealIds={loggedMealIds}
        onSave={(payload) => saveApprovedPlan(plan._id, plan.updated_at, payload)}
        onCancel={() => setMode('view')}
      />
    );
  }

  const sortedMeals = sortMealsByTime(plan?.meals);
  const recentMealLogs = [...(mealLogs.data ?? [])].reverse().slice(0, 6);

  return (
    <View style={localStyles.container}>
      <SectionHeader title="Nutrition & Diet Plan" />
      {planFeedback ? <NoticeBanner tone="teal" title="Nutrition Plan Updated" message={planFeedback} /> : null}
      <InlineError message={planError} />

      <LoadState
        loading={(activePlan.loading && !plan) || (pendingDraft.loading && !draft)}
        error={activePlan.error ?? pendingDraft.error}
        retry={() => void reloadPlans()}
      >
        {caps.canViewPendingDietDraft && draft && draft.status === 'pending' ? (
          <Card variant="standard" style={localStyles.draftCard}>
            <NoticeBanner
              tone="warning"
              title="Pending AI Nutrition Draft"
              message="Proposed nutrition schedule created from the child's allergy and sensory feeding baseline."
            />
            <Text style={localStyles.draftTitle}>
              {draftContent?.title || 'Proposed Nutrition Plan'}
            </Text>
            {draftContent?.description ? (
              <Text style={localStyles.draftDesc}>{draftContent.description}</Text>
            ) : null}

            <Text style={localStyles.subHeading}>
              Proposed Meals ({sortMealsByTime(draftContent?.meals).length})
            </Text>
            {sortMealsByTime(draftContent?.meals).map((m: Meal, idx: number) => (
              <RecordRow
                key={m.meal_id || idx}
                icon="diet"
                title={m.name || m.title || `Meal ${idx + 1}`}
                description={[m.meal_time ?? m.time_of_day, m.description].filter(Boolean).join(' · ')}
                right={m.scheduled_time || undefined}
              />
            ))}

            {caps.canManageDietPlan ? (
              <View style={localStyles.actionsRow}>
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
                  loading={planBusy}
                  onPress={() => setConfirmAction('approve')}
                />
              </View>
            ) : (
              <NoticeBanner
                tone="info"
                title="Read-Only Draft Preview"
                message="Only a dietician or assigned therapist can edit or approve diet plan drafts."
              />
            )}
          </Card>
        ) : null}

        {plan ? (
          <Card variant="clinical" clinicalCategoryAccent>
            <View style={localStyles.planHeaderRow}>
              <View style={{ flex: 1 }}>
                <View style={localStyles.tagRow}>
                  <Tag tone={planCurrent(plan) ? 'teal' : 'amber'} size="compact">
                    {planCurrent(plan) ? 'Active Plan' : 'Past / Inactive Plan'}
                  </Tag>
                  {plan.start_date && plan.end_date ? (
                    <Tag tone="neutral" size="compact">
                      {plan.start_date.slice(0, 10)} → {plan.end_date.slice(0, 10)}
                    </Tag>
                  ) : null}
                </View>
                <Text style={localStyles.planTitle}>{plan.title || 'Personalized Nutrition Plan'}</Text>
              </View>
            </View>

            {plan.description ? (
              <Text style={localStyles.planDesc}>{plan.description}</Text>
            ) : null}
            {!isParent && plan.notes ? (
              <Text style={localStyles.internalNote}>Clinical note: {plan.notes}</Text>
            ) : null}

            {caps.canManageDietPlan ? (
              <View style={localStyles.manageRow}>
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
                  loading={planBusy}
                  onPress={() => setConfirmAction('generate')}
                />
                <Button
                  label="Author New Diet Chart"
                  variant="outline"
                  size="small"
                  leadingIcon="plus"
                  fullWidth={false}
                  onPress={onOpenNewDiet}
                />
              </View>
            ) : null}

            <SectionHeader title="Daily Meal Schedule" count={sortedMeals.length} style={{ marginTop: space.md }} />
            {sortedMeals.map((meal, idx) => {
              const mid = String(meal.meal_id ?? meal.id ?? idx);
              const isLogged = loggedMealIds.has(mid);
              const foods = Array.isArray(meal.foods) ? meal.foods.map(normalizeMealFood) : [];
              return (
                <View key={mid} style={localStyles.mealCard}>
                  <View style={localStyles.mealHeader}>
                    <View style={{ flex: 1 }}>
                      <Text style={localStyles.mealName}>{meal.name || meal.title || `Meal ${idx + 1}`}</Text>
                      <Text style={localStyles.mealMeta}>
                        {[
                          (meal.meal_time || meal.time_of_day || 'meal').replace(/^./, (c) => c.toUpperCase()),
                          meal.scheduled_time,
                          typeof meal.calories_approx === 'number' && meal.calories_approx > 0
                            ? `${meal.calories_approx} kcal`
                            : undefined,
                          formatPlanRecurrence(meal.frequency, meal.days_of_week),
                        ]
                          .filter(Boolean)
                          .join(' · ')}
                      </Text>
                    </View>
                    {!isParent && isLogged ? (
                      <Tag tone="amber" size="compact" icon="lock">
                        Has logs
                      </Tag>
                    ) : null}
                  </View>

                  {foods.length > 0 ? (
                    <View style={localStyles.foodChips}>
                      {foods.map((food, fIdx) => (
                        <Tag key={fIdx} tone="teal" size="compact">
                          {food.portion ? `${food.name} (${food.portion})` : food.name}
                        </Tag>
                      ))}
                    </View>
                  ) : null}

                  {meal.description ? <Text style={localStyles.mealDesc}>{meal.description}</Text> : null}
                  {meal.instructions ? (
                    <Text style={localStyles.mealInstructions}>{meal.instructions}</Text>
                  ) : null}
                </View>
              );
            })}

            {(plan.general_guidelines?.length ||
              plan.dos?.length ||
              plan.donts?.length ||
              plan.safety?.length) ? (
              <View style={localStyles.guidelinesBox}>
                <SectionHeader title="Feeding Guidance & Allergen Safety" />
                {(plan.general_guidelines ?? []).map((entry, idx) => {
                  const norm = normalizeGuidelineEntry(entry);
                  if (!norm) return null;
                  return (
                    <View key={`dg-${idx}`} style={localStyles.guidelineRow}>
                      <Icon name="info" size={15} color={colors.info} />
                      <View style={{ flex: 1 }}>
                        {norm.title ? <Text style={localStyles.guidelineTitle}>{norm.title}</Text> : null}
                        <Text style={localStyles.guidelineDesc}>{norm.description}</Text>
                      </View>
                    </View>
                  );
                })}
                {(plan.dos ?? []).map((entry, idx) => {
                  const norm = normalizeGuidelineEntry(entry);
                  if (!norm) return null;
                  return (
                    <View key={`ddo-${idx}`} style={localStyles.guidelineRow}>
                      <Icon name="check-circle" size={15} color={colors.accent} />
                      <Text style={localStyles.guidelineDesc}>{norm.description}</Text>
                    </View>
                  );
                })}
                {(plan.donts ?? []).map((entry, idx) => {
                  const norm = normalizeGuidelineEntry(entry);
                  if (!norm) return null;
                  return (
                    <View key={`ddont-${idx}`} style={localStyles.guidelineRow}>
                      <Icon name="minus-circle" size={15} color={colors.warning} />
                      <Text style={localStyles.guidelineDesc}>{norm.description}</Text>
                    </View>
                  );
                })}
                {(plan.safety ?? []).map((entry, idx) => {
                  const norm = normalizeGuidelineEntry(entry);
                  if (!norm) return null;
                  return (
                    <View key={`dsafe-${idx}`} style={localStyles.guidelineRow}>
                      <Icon name="shield" size={15} color={colors.error} />
                      <Text style={localStyles.guidelineDesc}>{norm.description}</Text>
                    </View>
                  );
                })}
              </View>
            ) : null}

            {caps.canLogMeals ? <DietMealCheckIn plan={plan} onChanged={() => void mealLogs.reload()} /> : null}

            {recentMealLogs.length > 0 ? (
              <View style={{ marginTop: space.md }}>
                <SectionHeader title="Recent Meal Verification Logs" count={mealLogs.data?.length} />
                {recentMealLogs.map((log, i) => {
                  const mid = String(log.meal_id ?? '');
                  const matched = (plan.meals ?? []).find((m) => String(m.meal_id ?? m.id) === mid);
                  return (
                    <RecordRow
                      key={String(log._id ?? i)}
                      icon="diet"
                      title={matched?.name || matched?.title || mid || 'Recorded Meal'}
                      description={[
                        typeof log.log_date === 'string'
                          ? log.log_date
                          : typeof log.logged_at === 'string'
                            ? prettyDate(log.logged_at)
                            : undefined,
                        typeof log.notes === 'string' && log.notes ? log.notes : undefined,
                      ]
                        .filter(Boolean)
                        .join(' · ')}
                      right={typeof log.status === 'string' ? log.status.toUpperCase() : 'RECORDED'}
                    />
                  );
                })}
              </View>
            ) : null}
          </Card>
        ) : !draft ? (
          <View style={localStyles.emptyBlock}>
            <EmptyState
              title="No Active Nutrition Plan"
              detail="Meals, textures, allergen rules, and feeding adaptations appear here once authored and approved."
              icon="diet"
            />
            {caps.canManageDietPlan ? (
              <View style={localStyles.manageRow}>
                <Button
                  label="Generate AI Diet Plan"
                  variant="primary"
                  size="small"
                  leadingIcon="activity"
                  fullWidth={false}
                  loading={planBusy}
                  onPress={() => setConfirmAction('generate')}
                />
                <Button
                  label="Author Manual Diet Chart"
                  variant="secondary"
                  size="small"
                  leadingIcon="plus"
                  fullWidth={false}
                  onPress={onOpenNewDiet}
                />
              </View>
            ) : null}
          </View>
        ) : null}
      </LoadState>

      {caps.canViewDietRequests ? (
        <View style={localStyles.requestsSection}>
          <SectionHeader
            title="Dietician Consultation Requests"
            count={dietRequests.data?.length}
            actionLabel="Open Full Queue"
            onAction={onOpenDietRequests}
          />

          {requestFeedback ? (
            <NoticeBanner tone="teal" title="Consultation Updated" message={requestFeedback} />
          ) : null}
          <InlineError message={requestError} />

          {caps.canRequestDietician ? (
            <View style={{ marginBottom: space.sm }}>
              <Button
                label={showRequestForm ? 'Hide Request Form' : 'Request Dietician Review'}
                variant="secondary"
                size="small"
                leadingIcon={showRequestForm ? 'chevron-up' : 'diet'}
                fullWidth={false}
                onPress={() => setShowRequestForm((prev) => !prev)}
              />
            </View>
          ) : null}

          {showRequestForm && caps.canRequestDietician ? (
            <Card variant="information" style={localStyles.requestFormCard}>
              <FormField
                label="Clinical Referral Reason"
                placeholder="e.g. Selective eating of crunchy textures, suspected dairy sensitivity"
                value={requestReason}
                onChange={setRequestReason}
                type="multiline"
                required
              />
              <FormField
                label="Additional Context (Optional)"
                placeholder="Observations from sessions or caregiver feedback..."
                value={requestNotes}
                onChange={setRequestNotes}
                type="multiline"
              />
              <View style={localStyles.actionsRow}>
                <Button
                  label="Cancel"
                  variant="outline"
                  size="small"
                  fullWidth={false}
                  onPress={() => setShowRequestForm(false)}
                />
                <Button
                  label={requestBusy ? 'Submitting…' : 'Submit Consultation Request'}
                  variant="primary"
                  size="small"
                  leadingIcon="check"
                  fullWidth={false}
                  loading={requestBusy}
                  onPress={() => void handleSubmitRequest()}
                />
              </View>
            </Card>
          ) : null}

          <LoadState
            loading={dietRequests.loading && !dietRequests.data}
            error={dietRequests.error}
            retry={() => void dietRequests.reload()}
          >
            {(dietRequests.data ?? []).length > 0 ? (
              (dietRequests.data ?? []).map((req) => {
                const reqId = recordId(req);
                const assignedName = req.assigned_dietician_id
                  ? dieticianNames.get(req.assigned_dietician_id) || 'Assigned dietician'
                  : 'Unassigned';
                const busy = rowBusyId === reqId;

                return (
                  <Card key={reqId} variant="standard" padding="compact" style={localStyles.requestCard}>
                    <View style={localStyles.requestTop}>
                      <View style={{ flex: 1 }}>
                        <Text style={localStyles.requestReason}>{req.reason}</Text>
                        <Text style={localStyles.requestMeta}>
                          Assigned: {assignedName}
                          {req.created_at ? ` · ${prettyDate(req.created_at)}` : ''}
                        </Text>
                      </View>
                      <StatusBadge status={req.status} size="compact" />
                    </View>

                    {req.notes ? <Text style={localStyles.requestNotes}>{req.notes}</Text> : null}

                    {caps.canAssignDietician && dieticianOptions.length > 0 ? (
                      <SelectField
                        label="Assign Dietician"
                        value={req.assigned_dietician_id ?? null}
                        options={dieticianOptions}
                        placeholder="Select centre dietician…"
                        disabled={busy}
                        onSelect={(val) => void handleAssignDietician(reqId, val)}
                      />
                    ) : null}

                    {caps.canAdvanceDietRequest ? (
                      <View style={localStyles.advanceRow}>
                        {req.status === 'requested' ? (
                          <Button
                            label="Accept Review"
                            variant="secondary"
                            size="small"
                            fullWidth={false}
                            loading={busy}
                            onPress={() => void handleAdvanceRequest(reqId, 'accepted')}
                          />
                        ) : null}
                        {(req.status === 'requested' || req.status === 'accepted') ? (
                          <Button
                            label="Mark In Progress"
                            variant="outline"
                            size="small"
                            fullWidth={false}
                            loading={busy}
                            onPress={() => void handleAdvanceRequest(reqId, 'in_progress')}
                          />
                        ) : null}
                        {req.status !== 'completed' && req.status !== 'cancelled' && req.status !== 'rejected' ? (
                          <Button
                            label="Complete Review"
                            variant="primary"
                            size="small"
                            fullWidth={false}
                            loading={busy}
                            onPress={() => void handleAdvanceRequest(reqId, 'completed')}
                          />
                        ) : null}
                      </View>
                    ) : null}
                  </Card>
                );
              })
            ) : (
              <EmptyState
                title="No Dietician Requests"
                detail="No nutrition consultation requests are logged for this child."
                icon="diet"
              />
            )}
          </LoadState>
        </View>
      ) : null}

      <ConfirmationDialog
        visible={confirmAction === 'approve'}
        title="Approve Nutrition Plan?"
        message="Activate this nutrition plan for caregivers and retire any previous active diet plan?"
        confirmLabel="Approve Plan"
        loading={planBusy}
        onConfirm={() => {
          if (draft) void approveDraft(draft._id);
        }}
        onCancel={() => setConfirmAction(null)}
      />

      <ConfirmationDialog
        visible={confirmAction === 'generate'}
        title="Generate AI Nutrition Draft?"
        message="Generate a nutrition draft from the child's baseline feeding profile? Active plans stay unchanged until approved."
        confirmLabel="Generate Draft"
        loading={planBusy}
        onConfirm={() => void generateAiDraft()}
        onCancel={() => setConfirmAction(null)}
      />
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    gap: space.md,
  },
  draftCard: {
    borderColor: colors.warningBorder,
    borderLeftWidth: borders.thick + 1,
    borderLeftColor: colors.warning,
  },
  draftTitle: {
    ...typographyStyles.sectionTitle,
    marginTop: space.sm,
  },
  draftDesc: {
    ...typographyStyles.bodySecondary,
    marginTop: space.xxs,
  },
  subHeading: {
    ...typographyStyles.label,
    marginTop: space.md,
    marginBottom: space.xs,
  },
  actionsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.md,
  },
  planHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    marginBottom: space.xs,
  },
  tagRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.xs,
  },
  planTitle: {
    ...typographyStyles.sectionTitle,
  },
  planDesc: {
    ...typographyStyles.bodySecondary,
    marginBottom: space.xs,
  },
  internalNote: {
    ...typographyStyles.caption,
    color: colors.info,
    marginBottom: space.sm,
  },
  manageRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginVertical: space.sm,
  },
  mealCard: {
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.border,
    padding: space.md,
    marginBottom: space.sm,
  },
  mealHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  mealName: {
    ...typographyStyles.cardTitle,
  },
  mealMeta: {
    ...typographyStyles.caption,
    color: colors.accentDeep,
    marginTop: 2,
  },
  foodChips: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginTop: space.sm,
  },
  mealDesc: {
    ...typographyStyles.bodySecondary,
    marginTop: space.sm,
  },
  mealInstructions: {
    ...typographyStyles.caption,
    marginTop: space.xs,
  },
  guidelinesBox: {
    marginTop: space.md,
  },
  guidelineRow: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: space.sm,
    paddingVertical: space.xs,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  guidelineTitle: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
  },
  guidelineDesc: {
    ...typographyStyles.bodySecondary,
    color: colors.textPrimary,
    flex: 1,
  },
  emptyBlock: {
    gap: space.md,
  },
  requestsSection: {
    marginTop: space.md,
    gap: space.sm,
  },
  requestFormCard: {
    marginBottom: space.sm,
  },
  requestCard: {
    marginBottom: space.sm,
    gap: space.sm,
  },
  requestTop: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  requestReason: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
  },
  requestMeta: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  requestNotes: {
    ...typographyStyles.bodySecondary,
  },
  advanceRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
});
