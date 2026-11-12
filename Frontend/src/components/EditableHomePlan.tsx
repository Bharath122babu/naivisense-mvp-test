import React, { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import type { HomePlan, HomePlanGuideline, HomePlanTask, Task } from '../data/domain';
import { asMessage } from '../api/client';
import { borders, colors, radius, space, typography, typographyStyles } from '../theme/tokens';
import {
  Button,
  Card,
  ConfirmationDialog,
  DateField,
  FormField,
  InlineError,
  NoticeBanner,
  SectionHeader,
  Tag,
} from './Ui';
import { Icon } from './Icons';

export interface EditablePlanData {
  title: string;
  description: string;
  notes: string;
  start_date?: string;
  end_date?: string;
  tasks: HomePlanTask[];
  general_guidelines: HomePlanGuideline[];
  dos: string[];
  donts: string[];
  safety: string[];
  caregiver_instructions: {
    routine_support?: string[];
    communication?: string[];
    reward_system?: string[];
    observation_points?: string[];
  };
}

interface EditableHomePlanProps {
  initialPlan?: Partial<HomePlan>;
  isDraft: boolean;
  loggedTaskIds?: Set<string>;
  onSave: (data: EditablePlanData) => Promise<void>;
  onCancel: () => void;
  onRegenerate?: () => Promise<void>;
}

const WEEKDAYS = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
] as const;

const DAY_INDEX_NAMES: Record<number, string> = {
  0: 'Monday',
  1: 'Tuesday',
  2: 'Wednesday',
  3: 'Thursday',
  4: 'Friday',
  5: 'Saturday',
  6: 'Sunday',
};

function normalizeDayNames(days: (string | number)[] | undefined): string[] {
  if (!Array.isArray(days) || !days.length) {
    return ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];
  }
  const out: string[] = [];
  for (const raw of days) {
    if (typeof raw === 'number' && raw >= 0 && raw <= 6) {
      out.push(DAY_INDEX_NAMES[raw]!);
      continue;
    }
    const clean = String(raw).trim();
    if (/^\d$/.test(clean) && Number(clean) >= 0 && Number(clean) <= 6) {
      out.push(DAY_INDEX_NAMES[Number(clean)]!);
      continue;
    }
    const matched = WEEKDAYS.find((d) => d.toLowerCase().startsWith(clean.toLowerCase().slice(0, 3)));
    if (matched) out.push(matched);
  }
  return out.length ? Array.from(new Set(out)) : ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];
}

function defaultStartDay(): string {
  return new Date().toISOString().slice(0, 10);
}

function defaultEndDay(): string {
  const future = new Date(Date.now() + 28 * 24 * 60 * 60 * 1000);
  return future.toISOString().slice(0, 10);
}

export function EditableHomePlan({
  initialPlan,
  isDraft,
  loggedTaskIds,
  onSave,
  onCancel,
  onRegenerate,
}: EditableHomePlanProps) {
  const rawTasksById = useMemo(() => {
    const map = new Map<string, Task>();
    for (const t of initialPlan?.tasks ?? []) {
      const id = String(t.task_id ?? t.id ?? '').trim();
      if (id) map.set(id, t);
    }
    return map;
  }, [initialPlan?.tasks]);

  const [title, setTitle] = useState(initialPlan?.title || 'Personalized Pediatric Home Plan');
  const [description, setDescription] = useState(initialPlan?.description || '');
  const [notes, setNotes] = useState(initialPlan?.notes || '');
  const [startDate, setStartDate] = useState(
    initialPlan?.start_date ? initialPlan.start_date.slice(0, 10) : defaultStartDay()
  );
  const [endDate, setEndDate] = useState(
    initialPlan?.end_date ? initialPlan.end_date.slice(0, 10) : defaultEndDay()
  );

  const [tasks, setTasks] = useState<HomePlanTask[]>(() => {
    const mapped: HomePlanTask[] = (initialPlan?.tasks ?? []).map((t, idx) => ({
      ...t,
      task_id: t.task_id || t.id || `task-${idx + 1}`,
      title: t.title || t.name || `Activity ${idx + 1}`,
      description: t.description || '',
      time_of_day: (t.time_of_day as 'morning' | 'afternoon' | 'evening') || 'morning',
      duration_min: typeof t.duration_min === 'number' && t.duration_min > 0 ? t.duration_min : 15,
      frequency: (t.frequency as 'daily' | 'weekly') || 'daily',
      days_of_week: Array.isArray(t.days_of_week) ? t.days_of_week : ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
    }));

    while (mapped.length < 3) {
      const idx = mapped.length + 1;
      mapped.push({
        task_id: `task-${Date.now()}-${idx}`,
        title: `Routine Activity ${idx}`,
        description: 'Caregiver-guided therapy reinforcement exercise.',
        time_of_day: 'morning',
        duration_min: 15,
        frequency: 'daily',
        days_of_week: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
      });
    }
    return mapped;
  });

  const [dos, setDos] = useState<string[]>(
    initialPlan?.dos?.length
      ? initialPlan.dos
      : ['Maintain positive verbal reinforcement', 'Follow a consistent daily routine']
  );
  const [newDo, setNewDo] = useState('');

  const [donts, setDonts] = useState<string[]>(
    initialPlan?.donts?.length
      ? initialPlan.donts
      : ['Do not rush sensory transitions', 'Avoid loud background distractions']
  );
  const [newDont, setNewDont] = useState('');

  const [safety, setSafety] = useState<string[]>(
    initialPlan?.safety?.length
      ? initialPlan.safety
      : ['Ensure adult caregiver supervision during all activities']
  );
  const [newSafety, setNewSafety] = useState('');

  const [guidelines, setGuidelines] = useState<HomePlanGuideline[]>(
    initialPlan?.general_guidelines?.length
      ? initialPlan.general_guidelines
      : [
          {
            category: 'general',
            title: 'Sensory Comfort',
            description: 'Prepare a calm, uncluttered space before starting exercises.',
          },
        ]
  );
  const [newGuideTitle, setNewGuideTitle] = useState('');
  const [newGuideDesc, setNewGuideDesc] = useState('');

  const [saving, setSaving] = useState(false);
  const [regenerating, setRegenerating] = useState(false);
  const [confirmRegenerate, setConfirmRegenerate] = useState(false);
  const [limitNotice, setLimitNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const isTaskLocked = (taskId: string) =>
    !isDraft && Boolean(loggedTaskIds && loggedTaskIds.has(taskId));

  const addTask = () => {
    setLimitNotice(null);
    if (tasks.length >= 10) {
      setLimitNotice('A clinical home plan supports a maximum of 10 scheduled activities.');
      return;
    }
    const idx = tasks.length + 1;
    setTasks([
      ...tasks,
      {
        task_id: `task-${Date.now()}-${idx}`,
        title: `New Activity ${idx}`,
        description: '',
        time_of_day: 'morning',
        duration_min: 15,
        frequency: 'daily',
        days_of_week: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
      },
    ]);
  };

  const removeTask = (index: number) => {
    setLimitNotice(null);
    const target = tasks[index];
    if (!target) return;
    if (isTaskLocked(target.task_id)) {
      setLimitNotice('Activities with caregiver progress logs cannot be removed from an active plan.');
      return;
    }
    if (tasks.length <= 3) {
      setLimitNotice('A clinical home plan requires at least 3 scheduled activities.');
      return;
    }
    setTasks(tasks.filter((_, i) => i !== index));
  };

  const updateTask = (index: number, patch: Partial<HomePlanTask>) => {
    const current = tasks[index];
    if (!current || isTaskLocked(current.task_id)) return;
    const next = [...tasks];
    next[index] = { ...current, ...patch };
    setTasks(next);
  };

  const toggleTaskWeekday = (index: number, weekday: string) => {
    const current = tasks[index];
    if (!current || isTaskLocked(current.task_id)) return;
    const normalized = normalizeDayNames(current.days_of_week);
    const exists = normalized.includes(weekday);
    if (exists && normalized.length <= 1) {
      setLimitNotice('Weekly activities require at least one selected day.');
      return;
    }
    setLimitNotice(null);
    const updatedDays = exists ? normalized.filter((d) => d !== weekday) : [...normalized, weekday];
    updateTask(index, { days_of_week: updatedDays });
  };

  const handleSave = async () => {
    if (!title.trim()) {
      setError('Plan title is required.');
      return;
    }
    if (!startDate || !endDate || new Date(`${endDate}T23:59:59.000Z`) <= new Date(`${startDate}T00:00:00.000Z`)) {
      setError('End date must be after start date (YYYY-MM-DD).');
      return;
    }
    if (tasks.length < 3 || tasks.length > 10) {
      setError('A home plan must contain between 3 and 10 scheduled activities.');
      return;
    }
    for (let i = 0; i < tasks.length; i++) {
      const task = tasks[i];
      if (!task || !task.title.trim()) {
        setError(`Activity #${i + 1} must have a title.`);
        return;
      }
    }

    // Preserve logged approved task entries byte-for-byte so backend immutability check never rejects untouched items.
    const serializedTasks: HomePlanTask[] = tasks.map((task) => {
      if (isTaskLocked(task.task_id)) {
        const original = rawTasksById.get(task.task_id);
        if (original) {
          return original as unknown as HomePlanTask;
        }
      }
      return task;
    });

    setError(null);
    setSaving(true);
    try {
      await onSave({
        title: title.trim(),
        description: description.trim(),
        notes: notes.trim(),
        start_date: `${startDate}T00:00:00.000Z`,
        end_date: `${endDate}T23:59:59.000Z`,
        tasks: serializedTasks,
        general_guidelines: guidelines,
        dos,
        donts,
        safety,
        caregiver_instructions: initialPlan?.caregiver_instructions ?? {
          routine_support: ['Establish predictable daily timing', 'Use calm visual transitions'],
          communication: ['Acknowledge communication attempts promptly'],
        },
      });
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setSaving(false);
    }
  };

  const handleConfirmRegenerate = async () => {
    if (!onRegenerate) return;
    setConfirmRegenerate(false);
    setRegenerating(true);
    setError(null);
    try {
      await onRegenerate();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setRegenerating(false);
    }
  };

  return (
    <Card variant="clinical" style={localStyles.editorCard}>
      <View style={localStyles.headerRow}>
        <View style={{ flex: 1 }}>
          <Text style={localStyles.editorTitle}>
            {isDraft ? 'Editing AI Home Plan Draft' : 'Editing Active Approved Plan'}
          </Text>
          <Text style={localStyles.editorSubtitle}>
            {isDraft
              ? 'Adjust activities, guidance, and schedule before supervisory sign-off.'
              : 'Updates the active plan directly. Activities with existing caregiver logs remain locked to preserve clinical audit history.'}
          </Text>
        </View>
        <Tag tone={isDraft ? 'amber' : 'teal'} size="compact">
          {isDraft ? 'Draft Mode' : 'Approved Plan'}
        </Tag>
      </View>

      <FormField
        label="Plan Title"
        value={title}
        onChange={setTitle}
        placeholder="e.g. 4-Week Sensory & Communication Routine"
        required
      />
      <FormField
        label="Clinical Summary & Caregiver Goals"
        value={description}
        onChange={setDescription}
        placeholder="Primary functional focus and home reinforcement instructions..."
        type="multiline"
      />

      <View style={localStyles.twoColRow}>
        <View style={localStyles.halfCol}>
          <DateField
            label="Start Date"
            value={startDate}
            onChange={setStartDate}
            allowTodayAction={false}
            required
          />
        </View>
        <View style={localStyles.halfCol}>
          <DateField
            label="End Date"
            value={endDate}
            onChange={setEndDate}
            allowTodayAction={false}
            required
          />
        </View>
      </View>

      <SectionHeader
        title="Scheduled Activities (3–10)"
        count={tasks.length}
        style={{ marginTop: space.md }}
      />

      {limitNotice ? (
        <NoticeBanner tone="warning" title="Activity constraint" message={limitNotice} />
      ) : null}

      {tasks.map((task, idx) => {
        const locked = isTaskLocked(task.task_id);
        const dayNames = normalizeDayNames(task.days_of_week);
        return (
          <Card key={task.task_id || idx} variant="information" padding="compact" style={localStyles.taskCard}>
            <View style={localStyles.taskTopRow}>
              <View style={localStyles.taskBadgeGroup}>
                <Text style={localStyles.taskBadge}>Activity #{idx + 1}</Text>
                {locked ? (
                  <Tag tone="amber" size="compact" icon="lock">
                    Logged · Immutable
                  </Tag>
                ) : null}
              </View>
              {tasks.length > 3 && !locked ? (
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel={`Remove activity ${idx + 1}`}
                  onPress={() => removeTask(idx)}
                  hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }}
                  style={localStyles.removeBtn}
                >
                  <Icon name="trash" size={14} color={colors.error} />
                  <Text style={localStyles.removeBtnText}>Remove</Text>
                </Pressable>
              ) : null}
            </View>

            <FormField
              label="Activity Title"
              value={task.title}
              onChange={(val) => updateTask(idx, { title: val })}
              placeholder="e.g. Two-Handed Block Stacking"
              disabled={locked}
              required
            />

            <FormField
              label="Caregiver Instructions"
              value={task.description || ''}
              onChange={(val) => updateTask(idx, { description: val })}
              placeholder="Step-by-step instructions for home practice..."
              type="multiline"
              disabled={locked}
            />

            <Text style={localStyles.subLabel}>Time of Day</Text>
            <View style={localStyles.chipRow}>
              {(['morning', 'afternoon', 'evening'] as const).map((tod) => {
                const active = task.time_of_day === tod;
                return (
                  <Pressable
                    key={tod}
                    accessibilityRole="button"
                    accessibilityState={{ selected: active, disabled: locked }}
                    disabled={locked}
                    onPress={() => updateTask(idx, { time_of_day: tod })}
                    style={[
                      localStyles.chip,
                      active && localStyles.chipActive,
                      locked && localStyles.chipDisabled,
                    ]}
                  >
                    <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                      {tod.charAt(0).toUpperCase() + tod.slice(1)}
                    </Text>
                  </Pressable>
                );
              })}
            </View>

            <View style={localStyles.twoColRow}>
              <View style={localStyles.halfCol}>
                <Text style={localStyles.subLabel}>Frequency</Text>
                <View style={localStyles.chipRow}>
                  {(['daily', 'weekly'] as const).map((freq) => {
                    const active = task.frequency === freq;
                    return (
                      <Pressable
                        key={freq}
                        accessibilityRole="button"
                        accessibilityState={{ selected: active, disabled: locked }}
                        disabled={locked}
                        onPress={() => updateTask(idx, { frequency: freq })}
                        style={[
                          localStyles.chip,
                          active && localStyles.chipActive,
                          locked && localStyles.chipDisabled,
                        ]}
                      >
                        <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                          {freq === 'daily' ? 'Daily' : 'Weekly'}
                        </Text>
                      </Pressable>
                    );
                  })}
                </View>
              </View>
              <View style={{ width: 132 }}>
                <FormField
                  label="Duration (min)"
                  value={String(task.duration_min || 15)}
                  onChange={(val) => {
                    const num = parseInt(val.replace(/[^\d]/g, ''), 10);
                    if (!Number.isNaN(num) && num >= 1 && num <= 240) {
                      updateTask(idx, { duration_min: num });
                    }
                  }}
                  type="number"
                  disabled={locked}
                />
              </View>
            </View>

            {task.frequency === 'weekly' ? (
              <View style={{ marginTop: space.xs }}>
                <Text style={localStyles.subLabel}>Scheduled Days (Mon–Sun)</Text>
                <View style={localStyles.chipRow}>
                  {WEEKDAYS.map((day) => {
                    const active = dayNames.includes(day);
                    return (
                      <Pressable
                        key={day}
                        accessibilityRole="button"
                        accessibilityState={{ selected: active, disabled: locked }}
                        disabled={locked}
                        onPress={() => toggleTaskWeekday(idx, day)}
                        style={[
                          localStyles.chip,
                          active && localStyles.chipActive,
                          locked && localStyles.chipDisabled,
                        ]}
                      >
                        <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                          {day.slice(0, 3)}
                        </Text>
                      </Pressable>
                    );
                  })}
                </View>
              </View>
            ) : null}
          </Card>
        );
      })}

      {tasks.length < 10 ? (
        <View style={{ marginVertical: space.sm }}>
          <Button
            label="Add Another Activity"
            variant="secondary"
            size="small"
            leadingIcon="plus"
            fullWidth={false}
            onPress={addTask}
          />
        </View>
      ) : null}

      <SectionHeader title="General Guidelines" count={guidelines.length} style={{ marginTop: space.md }} />
      {guidelines.map((g, i) => (
        <View key={`${g.title}-${i}`} style={localStyles.listItemRow}>
          <View style={{ flex: 1, paddingRight: space.sm }}>
            <Text style={localStyles.listItemTitle}>{g.title}</Text>
            <Text style={localStyles.listItemDesc}>{g.description}</Text>
          </View>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel={`Remove guideline ${g.title}`}
            hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }}
            onPress={() => setGuidelines(guidelines.filter((_, idx) => idx !== i))}
          >
            <Icon name="x" size={16} color={colors.error} />
          </Pressable>
        </View>
      ))}
      <View style={localStyles.addCard}>
        <FormField
          label="Guideline Title"
          placeholder="e.g. Environment Setup"
          value={newGuideTitle}
          onChange={setNewGuideTitle}
        />
        <FormField
          label="Guideline Detail"
          placeholder="Calm instructions for parents..."
          value={newGuideDesc}
          onChange={setNewGuideDesc}
          type="multiline"
        />
        <Button
          label="Add Guideline"
          variant="outline"
          size="small"
          leadingIcon="plus"
          fullWidth={false}
          disabled={!newGuideTitle.trim() && !newGuideDesc.trim()}
          onPress={() => {
            if (!newGuideTitle.trim() && !newGuideDesc.trim()) return;
            setGuidelines([
              ...guidelines,
              {
                category: 'general',
                title: newGuideTitle.trim() || 'Clinical Guidance',
                description: newGuideDesc.trim() || newGuideTitle.trim(),
              },
            ]);
            setNewGuideTitle('');
            setNewGuideDesc('');
          }}
        />
      </View>

      <SectionHeader title="Recommended Practices (Do's)" count={dos.length} style={{ marginTop: space.md }} />
      {dos.map((item, i) => (
        <View key={`${i}-${item.slice(0, 12)}`} style={localStyles.listItemRow}>
          <Icon name="check-circle" size={15} color={colors.accent} />
          <Text style={localStyles.listItemText}>{item}</Text>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Remove recommended practice"
            hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }}
            onPress={() => setDos(dos.filter((_, idx) => idx !== i))}
          >
            <Icon name="x" size={16} color={colors.error} />
          </Pressable>
        </View>
      ))}
      <View style={localStyles.addRow}>
        <View style={{ flex: 1 }}>
          <FormField
            label="Add Recommended Practice"
            placeholder="e.g. Praise effort consistently"
            value={newDo}
            onChange={setNewDo}
          />
        </View>
        <Button
          label="Add"
          variant="secondary"
          size="small"
          fullWidth={false}
          disabled={!newDo.trim()}
          onPress={() => {
            if (newDo.trim()) {
              setDos([...dos, newDo.trim()]);
              setNewDo('');
            }
          }}
        />
      </View>

      <SectionHeader title="Practices to Avoid (Don'ts)" count={donts.length} style={{ marginTop: space.md }} />
      {donts.map((item, i) => (
        <View key={`${i}-${item.slice(0, 12)}`} style={localStyles.listItemRow}>
          <Icon name="minus-circle" size={15} color={colors.warning} />
          <Text style={localStyles.listItemText}>{item}</Text>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Remove practice to avoid"
            hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }}
            onPress={() => setDonts(donts.filter((_, idx) => idx !== i))}
          >
            <Icon name="x" size={16} color={colors.error} />
          </Pressable>
        </View>
      ))}
      <View style={localStyles.addRow}>
        <View style={{ flex: 1 }}>
          <FormField
            label="Add Practice to Avoid"
            placeholder="e.g. Avoid rushing sensory transitions"
            value={newDont}
            onChange={setNewDont}
          />
        </View>
        <Button
          label="Add"
          variant="secondary"
          size="small"
          fullWidth={false}
          disabled={!newDont.trim()}
          onPress={() => {
            if (newDont.trim()) {
              setDonts([...donts, newDont.trim()]);
              setNewDont('');
            }
          }}
        />
      </View>

      <SectionHeader title="Safety Guidelines" count={safety.length} style={{ marginTop: space.md }} />
      {safety.map((item, i) => (
        <View key={`${i}-${item.slice(0, 12)}`} style={localStyles.listItemRow}>
          <Icon name="shield" size={15} color={colors.error} />
          <Text style={localStyles.listItemText}>{item}</Text>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Remove safety instruction"
            hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }}
            onPress={() => setSafety(safety.filter((_, idx) => idx !== i))}
          >
            <Icon name="x" size={16} color={colors.error} />
          </Pressable>
        </View>
      ))}
      <View style={localStyles.addRow}>
        <View style={{ flex: 1 }}>
          <FormField
            label="Add Safety Instruction"
            placeholder="e.g. Ensure clear floor space"
            value={newSafety}
            onChange={setNewSafety}
          />
        </View>
        <Button
          label="Add"
          variant="secondary"
          size="small"
          fullWidth={false}
          disabled={!newSafety.trim()}
          onPress={() => {
            if (newSafety.trim()) {
              setSafety([...safety, newSafety.trim()]);
              setNewSafety('');
            }
          }}
        />
      </View>

      <View style={{ marginTop: space.md }}>
        <FormField
          label="Internal Clinician Supervision Notes"
          value={notes}
          onChange={setNotes}
          placeholder="Visible to clinical staff only (excluded from parent view)..."
          type="multiline"
        />
      </View>

      <InlineError message={error} />

      <View style={localStyles.footerActions}>
        <Button label="Cancel" variant="outline" size="small" fullWidth={false} onPress={onCancel} disabled={saving} />
        {onRegenerate ? (
          <Button
            label={regenerating ? 'Regenerating…' : 'Regenerate Draft'}
            variant="secondary"
            size="small"
            leadingIcon="refresh"
            fullWidth={false}
            loading={regenerating}
            disabled={saving}
            onPress={() => setConfirmRegenerate(true)}
          />
        ) : null}
        <Button
          label={saving ? 'Saving…' : 'Save Plan Changes'}
          variant="primary"
          size="small"
          leadingIcon="check"
          fullWidth={false}
          loading={saving}
          onPress={() => void handleSave()}
        />
      </View>

      <ConfirmationDialog
        visible={confirmRegenerate}
        title="Regenerate AI Home Draft?"
        message="This will create a fresh AI draft from the child's latest clinical context without changing any currently active plan."
        confirmLabel="Regenerate Draft"
        loading={regenerating}
        onConfirm={() => void handleConfirmRegenerate()}
        onCancel={() => setConfirmRegenerate(false)}
      />
    </Card>
  );
}

const localStyles = StyleSheet.create({
  editorCard: {
    marginBottom: space.lg,
  },
  headerRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.md,
    marginBottom: space.md,
  },
  editorTitle: {
    ...typographyStyles.sectionTitle,
  },
  editorSubtitle: {
    ...typographyStyles.caption,
    marginTop: space.xxs,
  },
  twoColRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.md,
    alignItems: 'flex-start',
  },
  halfCol: {
    flex: 1,
    minWidth: 150,
  },
  taskCard: {
    marginVertical: space.xs,
  },
  taskTopRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.sm,
    marginBottom: space.sm,
  },
  taskBadgeGroup: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    flexWrap: 'wrap',
  },
  taskBadge: {
    ...typographyStyles.cardTitle,
    color: colors.primary,
  },
  removeBtn: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    paddingHorizontal: space.xs,
    paddingVertical: space.xxs,
  },
  removeBtnText: {
    ...typographyStyles.caption,
    color: colors.error,
    fontWeight: typography.weight.semibold,
  },
  subLabel: {
    ...typographyStyles.label,
    marginBottom: space.xs,
    marginTop: space.xs,
  },
  chipRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.sm,
  },
  chip: {
    paddingHorizontal: space.md,
    paddingVertical: 6,
    borderRadius: radius.full,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  chipActive: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accent,
  },
  chipDisabled: {
    opacity: 0.6,
  },
  chipText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
  },
  chipTextActive: {
    color: colors.accentDeep,
    fontWeight: typography.weight.semibold,
  },
  listItemRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingVertical: space.sm,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  listItemTitle: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
  },
  listItemDesc: {
    ...typographyStyles.caption,
  },
  listItemText: {
    ...typographyStyles.bodySecondary,
    color: colors.textPrimary,
    flex: 1,
  },
  addCard: {
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    padding: space.md,
    marginTop: space.xs,
  },
  addRow: {
    flexDirection: 'row',
    gap: space.sm,
    alignItems: 'flex-end',
    marginTop: space.xs,
  },
  footerActions: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.lg,
    paddingTop: space.md,
    borderTopWidth: borders.thin,
    borderTopColor: colors.borderSubtle,
  },
});
