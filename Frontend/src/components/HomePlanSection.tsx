import React, { useMemo, useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useAuth } from '../auth/AuthProvider';
import { data } from '../data/repositories';
import type { AiHomePlanDraft, Child, HomePlan, TaskLog } from '../data/domain';
import { prettyDate, recordId } from '../data/domain';
import { useRemote } from '../hooks/useRemote';
import { ApiError, asMessage } from '../api/client';
import { borders, colors, radius, space, typography, typographyStyles } from '../theme/tokens';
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
  StatusBadge,
  Tag,
} from './Ui';
import { Icon } from './Icons';
import { ActivePlan } from './DomainCard';
import { EditableHomePlan, type EditablePlanData } from './EditableHomePlan';
import {
  formatPlanRecurrence,
  groupTasksByTimeOfDay,
  normalizeGuidelineEntry,
} from './child/helpers';

function optional<T>(load: () => Promise<T>): Promise<T | null> {
  return load().catch((error: unknown) => {
    if (error instanceof ApiError && error.status === 404) return null;
    throw error;
  });
}

interface HomePlanSectionProps {
  child: Child;
  onDataChanged?: () => void;
}

const CAREGIVER_SECTION_LABELS: Record<string, string> = {
  routine_support: 'Routine Support',
  communication: 'Communication Tips',
  reward_system: 'Positive Reinforcement',
  observation_points: 'What to Observe',
};

export function HomePlanSection({ child, onDataChanged }: HomePlanSectionProps) {
  const childId = recordId(child);
  const { state } = useAuth();
  const role = state.user?.role;
  const isParent = role === 'parent';
  const canViewDraft = role !== 'parent' && role !== 'platform_admin';
  const canManage = role === 'therapist' || role === 'lead_therapist';

  const [editingMode, setEditingMode] = useState<'none' | 'draft' | 'approved'>('none');
  const [generating, setGenerating] = useState(false);
  const [approving, setApproving] = useState(false);
  const [confirmAction, setConfirmAction] = useState<'approve' | 'generate' | null>(null);
  const [feedback, setFeedback] = useState<string | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);

  const activePlanQuery = useRemote<HomePlan | null>(
    () => optional(() => data.homePlans.active(childId)),
    [childId]
  );

  const pendingDraftQuery = useRemote<AiHomePlanDraft | null>(
    () => (canViewDraft ? optional(() => data.homePlans.pendingDraft(childId)) : Promise.resolve(null)),
    [childId, canViewDraft]
  );

  const activePlanId = activePlanQuery.data ? recordId(activePlanQuery.data) : '';
  const logsQuery = useRemote<TaskLog[]>(
    () => (activePlanId ? data.care.taskLogs(activePlanId) : Promise.resolve([])),
    [activePlanId]
  );

  const loggedTaskIds = useMemo(() => {
    const set = new Set<string>();
    for (const log of logsQuery.data ?? []) {
      if (log.task_id) set.add(String(log.task_id));
    }
    return set;
  }, [logsQuery.data]);

  const reloadAll = async () => {
    await Promise.allSettled([
      activePlanQuery.reload(),
      pendingDraftQuery.reload(),
      logsQuery.reload(),
    ]);
  };

  const handleGenerate = async () => {
    setConfirmAction(null);
    setActionError(null);
    setFeedback(null);
    setGenerating(true);
    try {
      await data.homePlans.generateDraft(childId);
      setEditingMode('none');
      await reloadAll();
      setFeedback(
        'AI home plan draft created. Review and edit activities carefully before approving it into active care.'
      );
      onDataChanged?.();
    } catch (e) {
      setActionError(asMessage(e));
    } finally {
      setGenerating(false);
    }
  };

  const handleApprove = async (draftId: string) => {
    setConfirmAction(null);
    setActionError(null);
    setFeedback(null);
    setApproving(true);
    try {
      await data.homePlans.approveDraft(draftId);
      setEditingMode('none');
      await reloadAll();
      setFeedback('Home plan approved and activated for caregivers and the care team.');
      onDataChanged?.();
    } catch (e) {
      setActionError(asMessage(e));
    } finally {
      setApproving(false);
    }
  };

  const handleSaveDraftEdits = async (draftId: string, updatedAt: string | undefined, planData: EditablePlanData) => {
    setActionError(null);
    setFeedback(null);
    try {
      await data.homePlans.updateDraft(
        draftId,
        planData as unknown as Record<string, unknown>,
        updatedAt
      );
      setEditingMode('none');
      await pendingDraftQuery.reload();
      setFeedback('Pending home-plan draft updated.');
      onDataChanged?.();
    } catch (e) {
      setActionError(asMessage(e));
      throw e;
    }
  };

  const handleSaveApprovedEdits = async (planId: string, updatedAt: string | undefined, planData: EditablePlanData) => {
    setActionError(null);
    setFeedback(null);
    try {
      await data.homePlans.updateApprovedPlan(
        planId,
        planData as unknown as Record<string, unknown>,
        updatedAt
      );
      setEditingMode('none');
      await activePlanQuery.reload();
      setFeedback('Active approved home plan updated.');
      onDataChanged?.();
    } catch (e) {
      setActionError(asMessage(e));
      throw e;
    }
  };

  const draft = pendingDraftQuery.data;
  const activePlan = activePlanQuery.data;
  const draftContent = draft?.structured_content as unknown as Partial<HomePlan> | undefined;

  if (editingMode === 'draft' && draft && canManage) {
    return (
      <EditableHomePlan
        initialPlan={draftContent}
        isDraft={true}
        onSave={(planData) => handleSaveDraftEdits(draft._id, draft.updated_at, planData)}
        onCancel={() => setEditingMode('none')}
        onRegenerate={handleGenerate}
      />
    );
  }

  if (editingMode === 'approved' && activePlan && canManage) {
    return (
      <EditableHomePlan
        initialPlan={activePlan}
        isDraft={false}
        loggedTaskIds={loggedTaskIds}
        onSave={(planData) => handleSaveApprovedEdits(activePlan._id, activePlan.updated_at, planData)}
        onCancel={() => setEditingMode('none')}
        onRegenerate={handleGenerate}
      />
    );
  }

  const groupedActiveTasks = groupTasksByTimeOfDay(activePlan?.tasks);
  const recentLogs = [...(logsQuery.data ?? [])].reverse().slice(0, 6);

  return (
    <View style={localStyles.sectionContainer}>
      {feedback ? <NoticeBanner tone="teal" title="Home plan updated" message={feedback} /> : null}
      <InlineError message={actionError} />

      {canViewDraft && draft && draft.status === 'pending' ? (
        <Card variant="standard" style={localStyles.draftCard}>
          <NoticeBanner
            tone="warning"
            title="Pending Supervisory Review"
            message={`Draft structured by ${draft.model_used || 'Clinical AI'}. Approving replaces the current active plan for caregivers.`}
          />

          <View style={localStyles.draftHeader}>
            <View style={{ flex: 1 }}>
              <Text style={localStyles.draftTitle}>
                {draftContent?.title || 'AI Generated Home Care Plan Draft'}
              </Text>
              {draftContent?.description ? (
                <Text style={localStyles.draftDesc}>{draftContent.description}</Text>
              ) : null}
            </View>
            <Tag tone="amber" size="compact">
              Pending Draft
            </Tag>
          </View>

          <Text style={localStyles.subHeading}>
            Proposed Activities ({draftContent?.tasks?.length ?? 0})
          </Text>
          {(draftContent?.tasks ?? []).map((task, i) => (
            <View key={task.task_id || i} style={localStyles.taskPreviewRow}>
              <View style={{ flex: 1 }}>
                <Text style={localStyles.taskPreviewTitle}>
                  {task.title || task.name || `Activity ${i + 1}`}
                </Text>
                <Text style={localStyles.taskPreviewMeta}>
                  {(task.time_of_day || 'morning').replace(/^./, (c) => c.toUpperCase())} ·{' '}
                  {task.duration_min || 15} min · {formatPlanRecurrence(task.frequency, task.days_of_week)}
                </Text>
                {task.description ? (
                  <Text style={localStyles.taskPreviewDesc}>{task.description}</Text>
                ) : null}
              </View>
            </View>
          ))}

          {canManage ? (
            <View style={localStyles.actionsRow}>
              <Button
                label="Edit Draft"
                variant="outline"
                size="small"
                leadingIcon="edit"
                fullWidth={false}
                onPress={() => setEditingMode('draft')}
              />
              <Button
                label="Regenerate"
                variant="secondary"
                size="small"
                leadingIcon="refresh"
                fullWidth={false}
                loading={generating}
                onPress={() => setConfirmAction('generate')}
              />
              <Button
                label="Approve Home Plan"
                variant="primary"
                size="small"
                leadingIcon="check-circle"
                fullWidth={false}
                loading={approving}
                onPress={() => setConfirmAction('approve')}
              />
            </View>
          ) : (
            <NoticeBanner
              tone="info"
              title="Read-Only Draft Preview"
              message="Only an assigned therapist or lead therapist can modify or approve pending home-plan drafts."
            />
          )}
        </Card>
      ) : null}

      <LoadState
        loading={activePlanQuery.loading && !activePlan}
        error={activePlanQuery.error}
        retry={() => void reloadAll()}
      >
        {activePlan ? (
          <View>
            <ActivePlan plan={activePlan} />

            {canManage ? (
              <View style={localStyles.manageRow}>
                <Button
                  label="Edit Approved Plan"
                  variant="secondary"
                  size="small"
                  leadingIcon="edit"
                  fullWidth={false}
                  onPress={() => setEditingMode('approved')}
                />
                <Button
                  label="Generate Replacement Draft"
                  variant="outline"
                  size="small"
                  leadingIcon="refresh"
                  fullWidth={false}
                  loading={generating}
                  onPress={() => setConfirmAction('generate')}
                />
              </View>
            ) : null}

            <SectionHeader
              title="Scheduled Home Activities"
              count={activePlan.tasks?.length ?? 0}
              style={{ marginTop: space.md }}
            />

            {groupedActiveTasks.map((group) => (
              <Card key={group.timeOfDay} variant="standard" style={localStyles.groupCard}>
                <View style={localStyles.groupHeader}>
                  <Text style={localStyles.groupTitle}>{group.label}</Text>
                  <Tag tone="teal" size="compact">
                    {group.tasks.length} {group.tasks.length === 1 ? 'activity' : 'activities'}
                  </Tag>
                </View>

                {group.tasks.map((task, idx) => {
                  const tid = String(task.task_id ?? task.id ?? idx);
                  const isLogged = loggedTaskIds.has(tid);
                  return (
                    <View
                      key={tid}
                      style={[
                        localStyles.taskItem,
                        idx === group.tasks.length - 1 && localStyles.taskItemLast,
                      ]}
                    >
                      <View style={localStyles.taskTop}>
                        <Text style={localStyles.taskTitle}>
                          {task.title || task.name || `Activity ${idx + 1}`}
                        </Text>
                        <View style={localStyles.taskTags}>
                          <Tag tone="blue" size="compact">
                            {formatPlanRecurrence(task.frequency, task.days_of_week)}
                          </Tag>
                          {task.duration_min ? (
                            <Tag tone="neutral" size="compact">
                              {task.duration_min} min
                            </Tag>
                          ) : null}
                          {!isParent && isLogged ? (
                            <Tag tone="amber" size="compact" icon="lock">
                              Has logs
                            </Tag>
                          ) : null}
                        </View>
                      </View>
                      {task.description ? (
                        <Text style={localStyles.taskDesc}>{task.description}</Text>
                      ) : null}
                      {Array.isArray(task.materials) && task.materials.length > 0 ? (
                        <Text style={localStyles.taskMetaLine}>
                          Materials: {task.materials.join(', ')}
                        </Text>
                      ) : null}
                    </View>
                  );
                })}
              </Card>
            ))}

            {(activePlan.general_guidelines?.length ||
              activePlan.dos?.length ||
              activePlan.donts?.length ||
              activePlan.safety?.length) ? (
              <Card variant="standard" style={localStyles.cardSpacing}>
                <SectionHeader title="Clinical Guidance & Home Safety" />
                {(activePlan.general_guidelines ?? []).map((entry, idx) => {
                  const norm = normalizeGuidelineEntry(entry);
                  if (!norm) return null;
                  return (
                    <View key={`g-${idx}`} style={localStyles.guidelineRow}>
                      <Icon name="info" size={16} color={colors.info} />
                      <View style={{ flex: 1 }}>
                        {norm.title ? <Text style={localStyles.guidelineTitle}>{norm.title}</Text> : null}
                        <Text style={localStyles.guidelineText}>{norm.description}</Text>
                      </View>
                    </View>
                  );
                })}
                {(activePlan.dos ?? []).map((entry, idx) => {
                  const norm = normalizeGuidelineEntry(entry);
                  if (!norm) return null;
                  return (
                    <View key={`do-${idx}`} style={localStyles.guidelineRow}>
                      <Icon name="check-circle" size={16} color={colors.accent} />
                      <Text style={localStyles.guidelineText}>{norm.description}</Text>
                    </View>
                  );
                })}
                {(activePlan.donts ?? []).map((entry, idx) => {
                  const norm = normalizeGuidelineEntry(entry);
                  if (!norm) return null;
                  return (
                    <View key={`dont-${idx}`} style={localStyles.guidelineRow}>
                      <Icon name="minus-circle" size={16} color={colors.warning} />
                      <Text style={localStyles.guidelineText}>{norm.description}</Text>
                    </View>
                  );
                })}
                {(activePlan.safety ?? []).map((entry, idx) => {
                  const norm = normalizeGuidelineEntry(entry);
                  if (!norm) return null;
                  return (
                    <View key={`safe-${idx}`} style={localStyles.guidelineRow}>
                      <Icon name="shield" size={16} color={colors.error} />
                      <Text style={localStyles.guidelineText}>{norm.description}</Text>
                    </View>
                  );
                })}
              </Card>
            ) : null}

            {activePlan.caregiver_instructions &&
            Object.keys(activePlan.caregiver_instructions).length > 0 ? (
              <Card variant="standard" style={localStyles.cardSpacing}>
                <SectionHeader title="Caregiver Guidance" />
                {Object.entries(activePlan.caregiver_instructions).map(([key, lines]) => {
                  if (!Array.isArray(lines) || !lines.length) return null;
                  return (
                    <View key={key} style={localStyles.caregiverBlock}>
                      <Text style={localStyles.caregiverBlockTitle}>
                        {CAREGIVER_SECTION_LABELS[key] || key.replace(/_/g, ' ')}
                      </Text>
                      {lines.map((line, i) => (
                        <Text key={i} style={localStyles.caregiverBullet}>
                          • {line}
                        </Text>
                      ))}
                    </View>
                  );
                })}
              </Card>
            ) : null}

            {!isParent && activePlan.notes ? (
              <NoticeBanner
                tone="info"
                title="Clinician Supervision Notes (Internal Only)"
                message={activePlan.notes}
              />
            ) : null}

            {recentLogs.length > 0 ? (
              <Card variant="standard" style={localStyles.cardSpacing}>
                <SectionHeader title="Recent Caregiver Submissions" count={logsQuery.data?.length} />
                {recentLogs.map((log, i) => {
                  const matchedTask = (activePlan.tasks ?? []).find(
                    (t) => String(t.task_id ?? t.id) === String(log.task_id)
                  );
                  return (
                    <RecordRow
                      key={recordId(log) || `${log.task_id}-${i}`}
                      icon="check-circle"
                      title={matchedTask?.title || matchedTask?.name || log.task_id}
                      description={[
                        log.log_date || (log.logged_at ? prettyDate(log.logged_at) : undefined),
                        log.notes || undefined,
                      ]
                        .filter(Boolean)
                        .join(' · ')}
                      right={log.status ? log.status.toUpperCase() : 'RECORDED'}
                    />
                  );
                })}
              </Card>
            ) : null}
          </View>
        ) : !draft ? (
          <EmptyState
            title="No Active Home Plan"
            detail="Structured daily and weekly activities for home practice have not been activated yet."
            icon="activity"
            actionLabel={canManage ? (generating ? 'Generating…' : 'Generate AI Home Plan') : undefined}
            onAction={canManage ? () => setConfirmAction('generate') : undefined}
          />
        ) : null}
      </LoadState>

      <ConfirmationDialog
        visible={confirmAction === 'approve'}
        title="Approve Home Plan?"
        message="This will activate the drafted home activities for caregivers and retire any previous active home plan."
        confirmLabel="Approve Home Plan"
        loading={approving}
        onConfirm={() => {
          if (draft) void handleApprove(draft._id);
        }}
        onCancel={() => setConfirmAction(null)}
      />

      <ConfirmationDialog
        visible={confirmAction === 'generate'}
        title={activePlan ? 'Generate Replacement Draft?' : 'Generate AI Home Plan?'}
        message="Generates a clinical draft from the child's baseline context and centre reference knowledge. Your currently active plan stays unchanged until you approve the draft."
        confirmLabel="Generate Draft"
        loading={generating}
        onConfirm={() => void handleGenerate()}
        onCancel={() => setConfirmAction(null)}
      />
    </View>
  );
}

const localStyles = StyleSheet.create({
  sectionContainer: {
    marginBottom: space.lg,
    gap: space.md,
  },
  draftCard: {
    borderColor: colors.warningBorder,
    borderLeftWidth: borders.thick + 1,
    borderLeftColor: colors.warning,
  },
  draftHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
    marginTop: space.sm,
    marginBottom: space.sm,
  },
  draftTitle: {
    ...typographyStyles.sectionTitle,
  },
  draftDesc: {
    ...typographyStyles.bodySecondary,
    marginTop: space.xxs,
  },
  subHeading: {
    ...typographyStyles.label,
    marginTop: space.sm,
    marginBottom: space.xs,
  },
  taskPreviewRow: {
    paddingVertical: space.sm,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  taskPreviewTitle: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
  },
  taskPreviewMeta: {
    ...typographyStyles.caption,
    color: colors.accentDeep,
    marginTop: 2,
  },
  taskPreviewDesc: {
    ...typographyStyles.caption,
    marginTop: space.xxs,
  },
  actionsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.md,
    paddingTop: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.warningBorder,
  },
  manageRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginTop: space.sm,
  },
  cardSpacing: {
    marginTop: space.md,
  },
  groupCard: {
    marginBottom: space.md,
  },
  groupHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.sm,
  },
  groupTitle: {
    ...typographyStyles.cardTitle,
  },
  taskItem: {
    paddingVertical: space.sm,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  taskItemLast: {
    borderBottomWidth: borders.none,
    paddingBottom: space.none,
  },
  taskTop: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
    flexWrap: 'wrap',
  },
  taskTitle: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
    flex: 1,
    minWidth: 160,
  },
  taskTags: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  taskDesc: {
    ...typographyStyles.bodySecondary,
    marginTop: space.xs,
  },
  taskMetaLine: {
    ...typographyStyles.caption,
    marginTop: space.xs,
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
  guidelineText: {
    ...typographyStyles.bodySecondary,
    color: colors.textPrimary,
    flex: 1,
  },
  caregiverBlock: {
    marginBottom: space.sm,
  },
  caregiverBlockTitle: {
    ...typographyStyles.label,
    marginBottom: space.xxs,
  },
  caregiverBullet: {
    ...typographyStyles.bodySecondary,
    color: colors.textPrimary,
    marginVertical: 2,
  },
});
