import React, { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { asMessage } from '../../api/client';
import { data } from '../../data/repositories';
import type { GoalItem } from '../../data/domain';
import { prettyDate, recordId } from '../../data/domain';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import {
  Button,
  Card,
  DateField,
  EmptyState,
  FormField,
  InlineError,
  LoadState,
  NoticeBanner,
  ProgressIndicator,
  SectionHeader,
  StatusBadge,
  Tag,
} from '../Ui';
import type { ChildProfileCapabilities } from './helpers';

type GoalFilterKey = 'all' | 'active' | 'proposed' | 'completed' | 'paused';

export interface ChildGoalsTabProps {
  childId: string;
  caps: ChildProfileCapabilities;
  goals?: GoalItem[] | null;
  loading?: boolean;
  error?: string | null;
  onRetry: () => void;
  onReload: () => Promise<void> | void;
}

const PRIORITY_OPTIONS = [1, 2, 3, 5, 8, 10] as const;

const GOAL_FILTERS: readonly { key: GoalFilterKey; label: string }[] = [
  { key: 'all', label: 'All' },
  { key: 'active', label: 'Active' },
  { key: 'proposed', label: 'Proposed' },
  { key: 'completed', label: 'Completed' },
  { key: 'paused', label: 'Paused' },
];

/**
 * Clinical Therapy Goals workspace with lifecycle status transitions (`expected_version`),
 * priority ordering, parent visibility boundaries, and inline creation/editing.
 */
export function ChildGoalsTab({
  childId,
  caps,
  goals,
  loading = false,
  error = null,
  onRetry,
  onReload,
}: ChildGoalsTabProps) {
  const [filter, setFilter] = useState<GoalFilterKey>('all');
  const [showCreateForm, setShowCreateForm] = useState(false);

  // Create form state
  const [newTitle, setNewTitle] = useState('');
  const [newDesc, setNewDesc] = useState('');
  const [newPriority, setNewPriority] = useState(5);
  const [newTargetDate, setNewTargetDate] = useState('');
  const [newInitialStatus, setNewInitialStatus] = useState<'proposed' | 'active'>('proposed');

  // Inline edit state
  const [editingGoalId, setEditingGoalId] = useState<string | null>(null);
  const [editTitle, setEditTitle] = useState('');
  const [editDesc, setEditDesc] = useState('');
  const [editPriority, setEditPriority] = useState(5);
  const [editTargetDate, setEditTargetDate] = useState('');

  const [busyKey, setBusyKey] = useState<string | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);
  const [feedback, setFeedback] = useState<string | null>(null);

  const visibleGoals = useMemo(() => {
    const raw = goals ?? [];
    if (caps.canViewDraftGoals) return raw;
    return raw.filter(
      (g) => g.status === 'accepted' || g.status === 'active' || g.status === 'completed'
    );
  }, [goals, caps.canViewDraftGoals]);

  const filterDefs = useMemo(
    () =>
      caps.canViewDraftGoals
        ? GOAL_FILTERS
        : GOAL_FILTERS.filter((f) => f.key !== 'proposed' && f.key !== 'paused'),
    [caps.canViewDraftGoals]
  );

  const filtered = useMemo(() => {
    if (filter === 'all') return visibleGoals;
    if (filter === 'active') {
      return visibleGoals.filter((g) => g.status === 'active' || g.status === 'accepted');
    }
    return visibleGoals.filter((g) => g.status === filter);
  }, [visibleGoals, filter]);

  const completedCount = visibleGoals.filter((g) => g.status === 'completed').length;
  const completionPct =
    visibleGoals.length > 0 ? Math.round((completedCount / visibleGoals.length) * 100) : 0;

  const beginEdit = (goal: GoalItem) => {
    setEditingGoalId(recordId(goal));
    setEditTitle(goal.title);
    setEditDesc(goal.description || '');
    setEditPriority(typeof goal.priority === 'number' ? goal.priority : 5);
    setEditTargetDate(goal.target_date ? goal.target_date.slice(0, 10) : '');
    setActionError(null);
  };

  const handleCreateGoal = async () => {
    if (!newTitle.trim()) {
      setActionError('Goal title is required.');
      return;
    }
    setBusyKey('create');
    setActionError(null);
    setFeedback(null);
    try {
      await data.care.createGoal({
        child_id: childId,
        title: newTitle.trim(),
        description: newDesc.trim() || undefined,
        priority: newPriority,
        status: newInitialStatus,
        ...(newTargetDate.trim() ? { target_date: `${newTargetDate.trim()}T00:00:00Z` } : {}),
      });
      setNewTitle('');
      setNewDesc('');
      setNewTargetDate('');
      setShowCreateForm(false);
      await onReload();
      setFeedback('Clinical therapy goal created.');
    } catch (e) {
      setActionError(asMessage(e));
    } finally {
      setBusyKey(null);
    }
  };

  const handleTransition = async (goal: GoalItem, nextStatus: GoalItem['status']) => {
    const gid = recordId(goal);
    setBusyKey(gid);
    setActionError(null);
    setFeedback(null);
    try {
      await data.care.updateGoal(gid, {
        status: nextStatus,
        expected_version: goal.version ?? 1,
      });
      await onReload();
      setFeedback(`Goal moved to ${nextStatus}.`);
    } catch (e) {
      setActionError(asMessage(e));
    } finally {
      setBusyKey(null);
    }
  };

  const handleSaveEdit = async (goal: GoalItem) => {
    const gid = recordId(goal);
    if (!editTitle.trim()) {
      setActionError('Goal title is required.');
      return;
    }
    setBusyKey(gid);
    setActionError(null);
    setFeedback(null);
    try {
      await data.care.updateGoal(gid, {
        title: editTitle.trim(),
        description: editDesc.trim() || null,
        priority: editPriority,
        target_date: editTargetDate.trim() ? `${editTargetDate.trim()}T00:00:00Z` : null,
        expected_version: goal.version ?? 1,
      });
      setEditingGoalId(null);
      await onReload();
      setFeedback('Therapy goal updated.');
    } catch (e) {
      setActionError(asMessage(e));
    } finally {
      setBusyKey(null);
    }
  };

  return (
    <View style={localStyles.container}>
      <SectionHeader title="Clinical Therapy Goals" count={visibleGoals.length} />

      {feedback ? <NoticeBanner tone="teal" title="Goal Updated" message={feedback} /> : null}
      <InlineError message={actionError} />

      {visibleGoals.length > 0 ? (
        <Card variant="clinical" padding="compact">
          <ProgressIndicator
            label={`Goal attainment (${completedCount} of ${visibleGoals.length} completed)`}
            value={completionPct}
            tone="teal"
          />
        </Card>
      ) : null}

      {caps.canManageGoals ? (
        <View style={localStyles.toolbarRow}>
          <Button
            label={showCreateForm ? 'Hide New Goal Form' : 'Add Therapy Goal'}
            variant={showCreateForm ? 'outline' : 'primary'}
            size="small"
            leadingIcon={showCreateForm ? 'chevron-up' : 'plus'}
            fullWidth={false}
            onPress={() => setShowCreateForm((prev) => !prev)}
          />
        </View>
      ) : null}

      {showCreateForm && caps.canManageGoals ? (
        <Card variant="information" style={localStyles.formCard}>
          <FormField
            label="Goal Title"
            placeholder="e.g. Sustain 3-turn joint attention during play"
            value={newTitle}
            onChange={setNewTitle}
            required
          />
          <FormField
            label="Clinical Measurable Target"
            placeholder="Describe prompting criteria and mastery threshold..."
            value={newDesc}
            onChange={setNewDesc}
            type="multiline"
          />

          <Text style={localStyles.subLabel}>Priority Weight</Text>
          <View style={localStyles.chipRow}>
            {PRIORITY_OPTIONS.map((p) => {
              const active = newPriority === p;
              return (
                <Pressable
                  key={p}
                  accessibilityRole="button"
                  accessibilityState={{ selected: active }}
                  onPress={() => setNewPriority(p)}
                  style={[localStyles.chip, active && localStyles.chipActive]}
                >
                  <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                    Priority {p}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          <Text style={localStyles.subLabel}>Initial Visibility & Status</Text>
          <View style={localStyles.chipRow}>
            {(['proposed', 'active'] as const).map((st) => {
              const active = newInitialStatus === st;
              return (
                <Pressable
                  key={st}
                  accessibilityRole="button"
                  accessibilityState={{ selected: active }}
                  onPress={() => setNewInitialStatus(st)}
                  style={[localStyles.chip, active && localStyles.chipActive]}
                >
                  <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                    {st === 'proposed' ? 'Proposed (Clinical Draft)' : 'Active (Share with Family)'}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          <DateField
            label="Target Date (Optional)"
            value={newTargetDate}
            onChange={setNewTargetDate}
            allowTodayAction={false}
          />

          <View style={localStyles.formActions}>
            <Button
              label="Cancel"
              variant="outline"
              size="small"
              fullWidth={false}
              onPress={() => setShowCreateForm(false)}
            />
            <Button
              label={busyKey === 'create' ? 'Saving…' : 'Create Goal'}
              variant="primary"
              size="small"
              leadingIcon="check"
              fullWidth={false}
              loading={busyKey === 'create'}
              onPress={() => void handleCreateGoal()}
            />
          </View>
        </Card>
      ) : null}

      <View style={localStyles.filterRow}>
        {filterDefs.map((f) => {
          const active = filter === f.key;
          return (
            <Pressable
              key={f.key}
              accessibilityRole="tab"
              accessibilityState={{ selected: active }}
              onPress={() => setFilter(f.key)}
              style={[localStyles.chip, active && localStyles.chipActive]}
            >
              <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                {f.label}
              </Text>
            </Pressable>
          );
        })}
      </View>

      <LoadState loading={loading && !(goals ?? []).length} error={error} retry={onRetry}>
        {filtered.length > 0 ? (
          filtered.map((goal) => {
            const gid = recordId(goal);
            const busy = busyKey === gid;
            const isEditing = editingGoalId === gid;

            return (
              <Card key={gid} variant="standard" style={localStyles.goalCard}>
                {isEditing ? (
                  <View>
                    <FormField
                      label="Goal Title"
                      value={editTitle}
                      onChange={setEditTitle}
                      required
                    />
                    <FormField
                      label="Clinical Target Description"
                      value={editDesc}
                      onChange={setEditDesc}
                      type="multiline"
                    />
                    <Text style={localStyles.subLabel}>Priority</Text>
                    <View style={localStyles.chipRow}>
                      {PRIORITY_OPTIONS.map((p) => {
                        const active = editPriority === p;
                        return (
                          <Pressable
                            key={p}
                            accessibilityRole="button"
                            accessibilityState={{ selected: active }}
                            onPress={() => setEditPriority(p)}
                            style={[localStyles.chip, active && localStyles.chipActive]}
                          >
                            <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                              Priority {p}
                            </Text>
                          </Pressable>
                        );
                      })}
                    </View>
                    <DateField
                      label="Target Date"
                      value={editTargetDate}
                      onChange={setEditTargetDate}
                      allowTodayAction={false}
                    />
                    <View style={localStyles.formActions}>
                      <Button
                        label="Cancel"
                        variant="outline"
                        size="small"
                        fullWidth={false}
                        onPress={() => setEditingGoalId(null)}
                      />
                      <Button
                        label={busy ? 'Saving…' : 'Save Goal'}
                        variant="primary"
                        size="small"
                        leadingIcon="check"
                        fullWidth={false}
                        loading={busy}
                        onPress={() => void handleSaveEdit(goal)}
                      />
                    </View>
                  </View>
                ) : (
                  <>
                    <View style={localStyles.goalHeader}>
                      <View style={{ flex: 1 }}>
                        <Text style={localStyles.goalTitle}>{goal.title}</Text>
                        <View style={localStyles.goalTags}>
                          <StatusBadge status={goal.status} size="compact" />
                          <Tag tone={goal.priority >= 7 ? 'amber' : 'blue'} size="compact">
                            Priority {goal.priority}
                          </Tag>
                          {goal.target_date ? (
                            <Tag tone="neutral" size="compact" icon="calendar">
                              Target {goal.target_date.slice(0, 10)}
                            </Tag>
                          ) : null}
                        </View>
                      </View>
                    </View>

                    {goal.description ? (
                      <Text style={localStyles.goalDesc}>{goal.description}</Text>
                    ) : null}

                    {goal.accepted_at ? (
                      <Text style={localStyles.acceptedMeta}>
                        Activated {prettyDate(goal.accepted_at)}
                      </Text>
                    ) : null}

                    {caps.canManageGoals ? (
                      <View style={localStyles.transitionRow}>
                        <Button
                          label="Edit"
                          variant="outline"
                          size="small"
                          leadingIcon="edit"
                          fullWidth={false}
                          disabled={busy}
                          onPress={() => beginEdit(goal)}
                        />
                        {goal.status === 'proposed' ? (
                          <Button
                            label="Accept & Activate"
                            variant="primary"
                            size="small"
                            fullWidth={false}
                            loading={busy}
                            onPress={() => void handleTransition(goal, 'active')}
                          />
                        ) : null}
                        {goal.status === 'accepted' ? (
                          <Button
                            label="Mark Active"
                            variant="primary"
                            size="small"
                            fullWidth={false}
                            loading={busy}
                            onPress={() => void handleTransition(goal, 'active')}
                          />
                        ) : null}
                        {(goal.status === 'active' || goal.status === 'accepted') ? (
                          <>
                            <Button
                              label="Pause"
                              variant="secondary"
                              size="small"
                              fullWidth={false}
                              loading={busy}
                              onPress={() => void handleTransition(goal, 'paused')}
                            />
                            <Button
                              label="Mark Completed"
                              variant="primary"
                              size="small"
                              leadingIcon="check-circle"
                              fullWidth={false}
                              loading={busy}
                              onPress={() => void handleTransition(goal, 'completed')}
                            />
                          </>
                        ) : null}
                        {goal.status === 'paused' ? (
                          <Button
                            label="Resume Active"
                            variant="primary"
                            size="small"
                            fullWidth={false}
                            loading={busy}
                            onPress={() => void handleTransition(goal, 'active')}
                          />
                        ) : null}
                        {goal.status !== 'archived' ? (
                          <Button
                            label="Archive"
                            variant="ghost"
                            size="small"
                            fullWidth={false}
                            loading={busy}
                            onPress={() => void handleTransition(goal, 'archived')}
                          />
                        ) : null}
                      </View>
                    ) : null}
                  </>
                )}
              </Card>
            );
          })
        ) : (
          <EmptyState
            title="No matching therapy goals"
            detail={
              caps.canManageGoals
                ? 'Add clinical goals to track measurable developmental milestones.'
                : 'Published and active therapy goals shared by your clinical team appear here.'
            }
            icon="check-circle"
          />
        )}
      </LoadState>
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    gap: space.md,
  },
  toolbarRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  formCard: {
    marginBottom: space.xs,
  },
  subLabel: {
    ...typographyStyles.label,
    marginBottom: space.xs,
    marginTop: space.xs,
  },
  filterRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  chipRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.sm,
  },
  chip: {
    paddingHorizontal: space.md,
    paddingVertical: 7,
    borderRadius: radius.full,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  chipActive: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accent,
  },
  chipText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
  },
  chipTextActive: {
    color: colors.accentDeep,
    fontWeight: typography.weight.semibold,
  },
  formActions: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.sm,
  },
  goalCard: {
    marginBottom: space.sm,
  },
  goalHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
  },
  goalTitle: {
    ...typographyStyles.cardTitle,
    marginBottom: space.xs,
  },
  goalTags: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  goalDesc: {
    ...typographyStyles.bodySecondary,
    color: colors.textPrimary,
    marginTop: space.sm,
  },
  acceptedMeta: {
    ...typographyStyles.caption,
    marginTop: space.xs,
  },
  transitionRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginTop: space.md,
    paddingTop: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
});
