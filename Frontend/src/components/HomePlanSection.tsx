import React, { useState } from 'react';
import { Alert, StyleSheet, Text, View } from 'react-native';
import { useAuth } from '../auth/AuthProvider';
import { data } from '../data/repositories';
import type { Child, HomePlan, AiHomePlanDraft, Task } from '../data/domain';
import { recordId } from '../data/domain';
import { useRemote } from '../hooks/useRemote';
import { asMessage, ApiError } from '../api/client';
import {
  Action,
  Empty,
  InlineError,
  LoadState,
  NoticeBanner,
  Panel,
  RecordRow,
  SectionHeading,
  Tag,
} from './Ui';
import { ActivePlan } from './DomainCard';
import { EditableHomePlan, type EditablePlanData } from './EditableHomePlan';
import { color, round, space, typography } from '../theme/tokens';

function optional<T>(load: () => Promise<T>): Promise<T | null> {
  return load().catch((error: unknown) => {
    if (error instanceof ApiError && error.status === 404) return null;
    throw error;
  });
}

interface HomePlanSectionProps {
  child: Child;
}

export function HomePlanSection({ child }: HomePlanSectionProps) {
  const childId = recordId(child);
  const { state } = useAuth();
  const role = state.user?.role;
  const canManage = role === 'therapist' || role === 'lead_therapist' || role === 'center_head';

  const [editingMode, setEditingMode] = useState<'none' | 'draft' | 'approved'>('none');
  const [generating, setGenerating] = useState(false);
  const [approving, setApproving] = useState(false);
  const [actionError, setActionError] = useState<string | null>(null);

  // Queries
  const activePlanQuery = useRemote<HomePlan | null>(
    () => optional(() => data.homePlans.active(childId)),
    [childId]
  );

  const pendingDraftQuery = useRemote<AiHomePlanDraft | null>(
    () => optional(() => data.homePlans.pendingDraft(childId)),
    [childId]
  );

  const reloadAll = async () => {
    await Promise.allSettled([activePlanQuery.reload(), pendingDraftQuery.reload()]);
  };

  // Generate AI Draft
  const handleGenerate = async () => {
    setActionError(null);
    setGenerating(true);
    try {
      await data.homePlans.generateDraft(childId);
      await reloadAll();
      Alert.alert(
        'AI Home Plan Draft Generated',
        'A clinical draft has been structured from child context and clinical reference guides. Review and approve before it becomes active.'
      );
    } catch (e) {
      setActionError(asMessage(e));
    } finally {
      setGenerating(false);
    }
  };

  // Approve Draft
  const handleApprove = async (draftId: string) => {
    setActionError(null);
    setApproving(true);
    try {
      await data.homePlans.approveDraft(draftId);
      await reloadAll();
      Alert.alert(
        'Home Plan Approved',
        'The home plan is now active. Caregivers and clinical team members can view scheduled activities on their dashboards.'
      );
    } catch (e) {
      setActionError(asMessage(e));
    } finally {
      setApproving(false);
    }
  };

  // Save Draft Edits (Calls PATCH /home-plans/drafts/{draft_id})
  const handleSaveDraftEdits = async (draftId: string, planData: EditablePlanData) => {
    setActionError(null);
    try {
      await data.homePlans.updateDraft(draftId, planData as unknown as Record<string, unknown>);
      setEditingMode('none');
      await pendingDraftQuery.reload();
      Alert.alert('Draft Updated', 'Draft activities and instructions have been updated successfully.');
    } catch (e) {
      setActionError(asMessage(e));
      throw e;
    }
  };

  // Save Approved Plan Edits (CRITICAL: Calls PATCH /home-plans/{plan_id})
  const handleSaveApprovedEdits = async (planId: string, planData: EditablePlanData) => {
    setActionError(null);
    try {
      await data.homePlans.updateApprovedPlan(planId, planData as unknown as Record<string, unknown>);
      setEditingMode('none');
      await activePlanQuery.reload();
      Alert.alert('Approved Plan Updated', 'Active clinical plan updated successfully without creating duplicate drafts.');
    } catch (e) {
      setActionError(asMessage(e));
      throw e;
    }
  };

  const draft = pendingDraftQuery.data;
  const activePlan = activePlanQuery.data;
  const draftContent = draft?.structured_content as unknown as Partial<HomePlan> | undefined;

  // 1. EDITING MODE
  if (editingMode === 'draft' && draft) {
    return (
      <EditableHomePlan
        initialPlan={draftContent}
        isDraft={true}
        onSave={(data) => handleSaveDraftEdits(draft._id, data)}
        onCancel={() => setEditingMode('none')}
        onRegenerate={handleGenerate}
      />
    );
  }

  if (editingMode === 'approved' && activePlan) {
    return (
      <EditableHomePlan
        initialPlan={activePlan}
        isDraft={false}
        onSave={(data) => handleSaveApprovedEdits(activePlan._id, data)}
        onCancel={() => setEditingMode('none')}
        onRegenerate={handleGenerate}
      />
    );
  }

  return (
    <View style={styles.sectionContainer}>
      <InlineError message={actionError} />

      {/* 2. PENDING AI DRAFT VIEW (If unapproved draft exists) */}
      {draft && draft.status === 'pending' ? (
        <Panel style={styles.draftPanel}>
          <View style={styles.bannerRow}>
            <View style={{ flex: 1 }}>
              <Text style={styles.draftBadge}>PENDING SUPERVISORY APPROVAL</Text>
              <Text style={styles.draftTitle}>
                {draftContent?.title || 'AI Generated Home Care Plan Draft'}
              </Text>
              <Text style={styles.draftSubtitle}>
                Generated by {draft.model_used || 'Clinical AI'} · Requires clinician review before activation
              </Text>
            </View>
            <Tag tone="amber" size="compact">
              DRAFT
            </Tag>
          </View>

          {draftContent?.description ? (
            <Text style={styles.draftDescription}>{draftContent.description}</Text>
          ) : null}

          {/* Draft Tasks */}
          <View style={{ marginTop: space.sm }}>
            <Text style={styles.subHeading}>
              Scheduled Activities ({draftContent?.tasks?.length ?? 0}):
            </Text>
            {(draftContent?.tasks ?? []).map((task, i) => (
              <View key={task.task_id || i} style={styles.taskRow}>
                <View style={{ flex: 1 }}>
                  <Text style={styles.taskTitle}>
                    {task.title || `Activity ${i + 1}`} ({task.duration_min || 15}m · {task.time_of_day || 'morning'})
                  </Text>
                  <Text style={styles.taskDesc}>{task.description || 'Caregiver instructions...'}</Text>
                </View>
                <Tag tone="teal" size="compact">
                  {task.frequency || 'daily'}
                </Tag>
              </View>
            ))}
          </View>

          {/* Draft Actions for Clinicians */}
          {canManage ? (
            <View style={styles.draftActionRow}>
              <Action
                label="Edit Draft Details"
                secondary
                compact
                icon="edit"
                onPress={() => setEditingMode('draft')}
              />
              <Action
                label="Regenerate Draft"
                secondary
                compact
                busy={generating}
                icon="refresh"
                onPress={() => void handleGenerate()}
              />
              <Action
                label="Approve Home Plan"
                compact
                busy={approving}
                icon="check"
                onPress={() => void handleApprove(draft._id)}
              />
            </View>
          ) : (
            <NoticeBanner
              tone="info"
              title="Awaiting Clinician Sign-off"
              message="Your child's attending therapist is currently reviewing this care draft."
            />
          )}
        </Panel>
      ) : null}

      {/* 3. ACTIVE APPROVED PLAN VIEW */}
      <LoadState
        loading={activePlanQuery.loading && !activePlan}
        error={activePlanQuery.error}
        retry={() => void activePlanQuery.reload()}
      >
        {activePlan ? (
          <Panel style={styles.activePlanPanel}>
            <View style={styles.activeHeaderRow}>
              <View style={{ flex: 1 }}>
                <Text style={styles.activePlanTitle}>{activePlan.title}</Text>
                <Text style={styles.activePlanSubtitle}>Active Approved Clinical Home Plan</Text>
              </View>
              <Tag tone="teal" size="compact">
                ACTIVE
              </Tag>
            </View>

            <ActivePlan plan={activePlan} />

            {/* Clinician plan management actions */}
            {canManage ? (
              <View style={styles.approvedActionRow}>
                <Action
                  label="Edit Approved Plan"
                  secondary
                  compact
                  icon="edit"
                  onPress={() => setEditingMode('approved')}
                />
                <Action
                  label="Generate Replacement Draft"
                  secondary
                  compact
                  busy={generating}
                  icon="refresh"
                  onPress={() => void handleGenerate()}
                />
              </View>
            ) : null}
          </Panel>
        ) : !draft ? (
          <Panel style={styles.emptyPanel}>
            <Empty
              title="No Active Home Plan"
              detail="No structured activities are currently active for this child."
              icon="activity"
            />
            {canManage ? (
              <View style={{ marginTop: space.md, alignItems: 'center' }}>
                <Action
                  label={generating ? 'Synthesizing Care Plan...' : 'Generate AI Home Plan'}
                  busy={generating}
                  icon="plus"
                  onPress={() => void handleGenerate()}
                />
              </View>
            ) : null}
          </Panel>
        ) : null}
      </LoadState>
    </View>
  );
}

const styles = StyleSheet.create({
  sectionContainer: {
    marginBottom: space.lg,
  },
  draftPanel: {
    backgroundColor: color.warningPale,
    borderColor: color.warningBorder,
    borderWidth: 1.5,
    marginBottom: space.md,
  },
  bannerRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
  },
  draftBadge: {
    fontSize: typography.size.tiny,
    fontWeight: '700',
    color: color.warning,
    letterSpacing: 0.5,
  },
  draftTitle: {
    fontSize: typography.size.titleSm,
    fontWeight: '700',
    color: color.ink,
    marginTop: 2,
  },
  draftSubtitle: {
    fontSize: typography.size.tiny,
    color: color.inkSecondary,
    marginTop: 2,
  },
  draftDescription: {
    fontSize: typography.size.small,
    color: color.ink,
    marginTop: space.xs,
    lineHeight: 18,
  },
  subHeading: {
    fontSize: typography.size.small,
    fontWeight: '700',
    color: color.inkSecondary,
    marginBottom: space.xs,
  },
  taskRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingVertical: space.xs,
    borderBottomWidth: 1,
    borderBottomColor: color.border,
  },
  taskTitle: {
    fontSize: typography.size.small,
    fontWeight: '600',
    color: color.ink,
  },
  taskDesc: {
    fontSize: typography.size.tiny,
    color: color.inkSecondary,
    marginTop: 1,
  },
  draftActionRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'flex-end',
    gap: space.xs,
    marginTop: space.md,
    paddingTop: space.xs,
    borderTopWidth: 1,
    borderTopColor: color.warningBorder,
  },
  activePlanPanel: {
    marginBottom: space.md,
  },
  activeHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    marginBottom: space.sm,
  },
  activePlanTitle: {
    fontSize: typography.size.titleMd,
    fontWeight: '700',
    color: color.ink,
  },
  activePlanSubtitle: {
    fontSize: typography.size.tiny,
    color: color.teal,
    fontWeight: '600',
  },
  approvedActionRow: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.md,
    paddingTop: space.sm,
    borderTopWidth: 1,
    borderTopColor: color.border,
  },
  emptyPanel: {
    alignItems: 'center',
    padding: space.lg,
  },
});
