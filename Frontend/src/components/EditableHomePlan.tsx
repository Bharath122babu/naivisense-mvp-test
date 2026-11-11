import React, { useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, View } from 'react-native';
import type { HomePlan, HomePlanTask, HomePlanGuideline } from '../data/domain';
import { Action, Heading, InlineError, Input, Panel, SectionHeading, Tag } from './Ui';
import { Icon } from './Icons';
import { color, round, space, typography } from '../theme/tokens';
import { asMessage } from '../api/client';

export interface EditablePlanData {
  title: string;
  description: string;
  notes: string;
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
  onSave: (data: EditablePlanData) => Promise<void>;
  onCancel: () => void;
  onRegenerate?: () => Promise<void>;
}

export function EditableHomePlan({
  initialPlan,
  isDraft,
  onSave,
  onCancel,
  onRegenerate,
}: EditableHomePlanProps) {
  const [title, setTitle] = useState(initialPlan?.title || 'Personalized Pediatric Home Plan');
  const [description, setDescription] = useState(initialPlan?.description || '');
  const [notes, setNotes] = useState(initialPlan?.notes || '');

  // Tasks state (ensure min 3, max 10)
  const initialTasks: HomePlanTask[] = (initialPlan?.tasks ?? []).map((t, idx) => ({
    task_id: t.task_id || `task-${idx + 1}`,
    title: t.title || t.name || `Activity ${idx + 1}`,
    description: t.description || '',
    time_of_day: (t.time_of_day as 'morning' | 'afternoon' | 'evening') || 'morning',
    duration_min: t.duration_min || 15,
    frequency: (t.frequency as 'daily' | 'weekly') || 'daily',
    days_of_week: t.days_of_week ?? ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
  }));

  // Guarantee at least 3 tasks to satisfy clinical bounds
  while (initialTasks.length < 3) {
    const idx = initialTasks.length + 1;
    initialTasks.push({
      task_id: `task-${Date.now()}-${idx}`,
      title: `Routine Activity ${idx}`,
      description: 'Caregiver guided therapy reinforcement exercise.',
      time_of_day: 'morning',
      duration_min: 15,
      frequency: 'daily',
      days_of_week: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
    });
  }

  const [tasks, setTasks] = useState<HomePlanTask[]>(initialTasks);

  // Dos and Donts
  const [dos, setDos] = useState<string[]>(initialPlan?.dos ?? ['Maintain positive verbal reinforcement', 'Follow consistent daily schedule']);
  const [newDo, setNewDo] = useState('');
  const [donts, setDonts] = useState<string[]>(initialPlan?.donts ?? ['Do not rush sensory transitions', 'Avoid loud auditory distractions']);
  const [newDont, setNewDont] = useState('');

  // Safety
  const [safety, setSafety] = useState<string[]>(initialPlan?.safety ?? ['Ensure adult caregiver supervision during all activities']);
  const [newSafety, setNewSafety] = useState('');

  // Guidelines
  const [guidelines, setGuidelines] = useState<HomePlanGuideline[]>(
    initialPlan?.general_guidelines ?? [
      { category: 'general', title: 'Sensory Comfort', description: 'Create a quiet space with minimal clutter.' },
    ]
  );
  const [newGuideTitle, setNewGuideTitle] = useState('');
  const [newGuideDesc, setNewGuideDesc] = useState('');

  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const addTask = () => {
    if (tasks.length >= 10) {
      Alert.alert('Maximum Tasks Reached', 'A home plan cannot contain more than 10 activities.');
      return;
    }
    const idx = tasks.length + 1;
    setTasks([
      ...tasks,
      {
        task_id: `task-${Date.now()}-${idx}`,
        title: `New Activity ${idx}`,
        description: 'Describe caregiver instructions...',
        time_of_day: 'morning',
        duration_min: 15,
        frequency: 'daily',
        days_of_week: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'],
      },
    ]);
  };

  const removeTask = (index: number) => {
    if (tasks.length <= 3) {
      Alert.alert('Minimum Tasks Required', 'A clinical home plan requires at least 3 activities.');
      return;
    }
    setTasks(tasks.filter((_, i) => i !== index));
  };

  const updateTask = (index: number, patch: Partial<HomePlanTask>) => {
    const current = tasks[index];
    if (!current) return;
    const next = [...tasks];
    next[index] = { ...current, ...patch };
    setTasks(next);
  };

  const handleSave = async () => {
    if (!title.trim()) {
      setError('Plan title is required.');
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

    setError(null);
    setSaving(true);
    try {
      await onSave({
        title: title.trim(),
        description: description.trim(),
        notes: notes.trim(),
        tasks,
        general_guidelines: guidelines,
        dos,
        donts,
        safety,
        caregiver_instructions: initialPlan?.caregiver_instructions ?? {
          routine_support: ['Establish predictable morning routine', 'Use visual timers'],
          communication: ['Acknowledge communication attempts promptly'],
        },
      });
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setSaving(false);
    }
  };

  return (
    <Panel style={localStyles.editorPanel}>
      <View style={localStyles.headerRow}>
        <View style={{ flex: 1 }}>
          <Text style={localStyles.editorTitle}>
            {isDraft ? 'Editing AI Draft Home Plan' : 'Editing Approved Home Plan'}
          </Text>
          <Text style={localStyles.editorSubtitle}>
            {isDraft
              ? 'Changes will be saved to the pending draft before supervisory sign-off.'
              : 'Directly updates the active approved home plan for parents and clinicians.'}
          </Text>
        </View>
        <Tag tone={isDraft ? 'amber' : 'teal'} size="compact">
          {isDraft ? 'DRAFT MODE' : 'APPROVED PLAN'}
        </Tag>
      </View>

      {/* Plan Information */}
      <Input label="Plan Title" value={title} onChange={setTitle} placeholder="e.g. 4-Week Sensory & Motor Plan" />
      <Input
        label="Clinical Description"
        value={description}
        onChange={setDescription}
        placeholder="Plan objectives, focus areas, and caregiver targets..."
        multiline
      />

      {/* Scheduled Activities (Tasks) */}
      <SectionHeading count={tasks.length}>Scheduled Activities (Min 3, Max 10)</SectionHeading>

      {tasks.map((task, idx) => (
        <Panel key={task.task_id || idx} style={localStyles.taskCard}>
          <View style={localStyles.taskTopRow}>
            <Text style={localStyles.taskBadge}>Activity #{idx + 1}</Text>
            {tasks.length > 3 ? (
              <Pressable onPress={() => removeTask(idx)} style={localStyles.removeBtn}>
                <Text style={localStyles.removeBtnText}>Remove</Text>
              </Pressable>
            ) : null}
          </View>

          <Input
            label="Activity Name"
            value={task.title}
            onChange={(val) => updateTask(idx, { title: val })}
            placeholder="e.g. Two-Handed Block Stacking"
          />

          <Input
            label="Caregiver Instructions"
            value={task.description || ''}
            onChange={(val) => updateTask(idx, { description: val })}
            placeholder="Step-by-step guidance for home execution..."
            multiline
          />

          {/* Time of day picker */}
          <Text style={localStyles.subLabel}>Time of Day</Text>
          <View style={localStyles.chipRow}>
            {(['morning', 'afternoon', 'evening'] as const).map((tod) => {
              const active = task.time_of_day === tod;
              return (
                <Pressable
                  key={tod}
                  onPress={() => updateTask(idx, { time_of_day: tod })}
                  style={[localStyles.chip, active && localStyles.chipActive]}
                >
                  <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                    {tod.toUpperCase()}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          {/* Duration & Frequency */}
          <View style={localStyles.chipRow}>
            <View style={{ flex: 1 }}>
              <Text style={localStyles.subLabel}>Frequency</Text>
              <View style={localStyles.chipRow}>
                {(['daily', 'weekly'] as const).map((freq) => {
                  const active = task.frequency === freq;
                  return (
                    <Pressable
                      key={freq}
                      onPress={() => updateTask(idx, { frequency: freq })}
                      style={[localStyles.chip, active && localStyles.chipActive]}
                    >
                      <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                        {freq.toUpperCase()}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>
            </View>
            <View style={{ width: 120 }}>
              <Input
                label="Duration (min)"
                value={String(task.duration_min || 15)}
                onChange={(val) => {
                  const num = parseInt(val, 10);
                  if (!isNaN(num) && num > 0) updateTask(idx, { duration_min: num });
                }}
                keyboardType="numeric"
              />
            </View>
          </View>
        </Panel>
      ))}

      {tasks.length < 10 ? (
        <Action label="Add Another Activity" icon="plus" secondary compact onPress={addTask} />
      ) : null}

      {/* Recommended Practices (Dos) */}
      <View style={{ marginTop: space.md }}>
        <SectionHeading count={dos.length}>Recommended Practices (Do's)</SectionHeading>
        {dos.map((item, i) => (
          <View key={i} style={localStyles.listItemRow}>
            <Text style={localStyles.listItemText}>• {item}</Text>
            <Pressable onPress={() => setDos(dos.filter((_, idx) => idx !== i))}>
              <Text style={localStyles.removeSmallText}>Remove</Text>
            </Pressable>
          </View>
        ))}
        <View style={localStyles.addRow}>
          <View style={{ flex: 1 }}>
            <Input
              label="Add Recommended Practice"
              placeholder="e.g. Praise small efforts consistently"
              value={newDo}
              onChange={setNewDo}
            />
          </View>
          <Action
            label="Add"
            compact
            secondary
            onPress={() => {
              if (newDo.trim()) {
                setDos([...dos, newDo.trim()]);
                setNewDo('');
              }
            }}
          />
        </View>
      </View>

      {/* Practices to Avoid (Don'ts) */}
      <View style={{ marginTop: space.md }}>
        <SectionHeading count={donts.length}>Practices to Avoid (Don'ts)</SectionHeading>
        {donts.map((item, i) => (
          <View key={i} style={localStyles.listItemRow}>
            <Text style={localStyles.listItemText}>• {item}</Text>
            <Pressable onPress={() => setDonts(donts.filter((_, idx) => idx !== i))}>
              <Text style={localStyles.removeSmallText}>Remove</Text>
            </Pressable>
          </View>
        ))}
        <View style={localStyles.addRow}>
          <View style={{ flex: 1 }}>
            <Input
              label="Add Practice to Avoid"
              placeholder="e.g. Do not force interaction during tantrums"
              value={newDont}
              onChange={setNewDont}
            />
          </View>
          <Action
            label="Add"
            compact
            secondary
            onPress={() => {
              if (newDont.trim()) {
                setDonts([...donts, newDont.trim()]);
                setNewDont('');
              }
            }}
          />
        </View>
      </View>

      {/* Safety Instructions */}
      <View style={{ marginTop: space.md }}>
        <SectionHeading count={safety.length}>Safety Guidelines</SectionHeading>
        {safety.map((item, i) => (
          <View key={i} style={localStyles.listItemRow}>
            <Text style={localStyles.listItemText}>• {item}</Text>
            <Pressable onPress={() => setSafety(safety.filter((_, idx) => idx !== i))}>
              <Text style={localStyles.removeSmallText}>Remove</Text>
            </Pressable>
          </View>
        ))}
        <View style={localStyles.addRow}>
          <View style={{ flex: 1 }}>
            <Input
              label="Add Safety Instruction"
              placeholder="e.g. Ensure clear floor space free from tripping hazards"
              value={newSafety}
              onChange={setNewSafety}
            />
          </View>
          <Action
            label="Add"
            compact
            secondary
            onPress={() => {
              if (newSafety.trim()) {
                setSafety([...safety, newSafety.trim()]);
                setNewSafety('');
              }
            }}
          />
        </View>
      </View>

      {/* Clinical Notes */}
      <View style={{ marginTop: space.md }}>
        <Input
          label="Supervisory Clinician Notes"
          value={notes}
          onChange={setNotes}
          placeholder="Private internal clinical notes or supervision remarks..."
          multiline
        />
      </View>

      <InlineError message={error} />

      {/* Form Action Buttons */}
      <View style={localStyles.footerActions}>
        <Action label="Cancel" secondary compact onPress={onCancel} disabled={saving} />
        {onRegenerate ? (
          <Action
            label="Regenerate Draft"
            secondary
            compact
            icon="refresh"
            onPress={() => void onRegenerate()}
            disabled={saving}
          />
        ) : null}
        <Action
          label={saving ? 'Saving...' : 'Save Plan Changes'}
          compact
          busy={saving}
          icon="check"
          onPress={() => void handleSave()}
        />
      </View>
    </Panel>
  );
}

const localStyles = StyleSheet.create({
  editorPanel: {
    borderColor: color.primary,
    borderWidth: 2,
    marginBottom: space.lg,
  },
  headerRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    marginBottom: space.md,
  },
  editorTitle: {
    fontSize: typography.size.titleMd,
    fontWeight: '700',
    color: color.ink,
  },
  editorSubtitle: {
    fontSize: typography.size.small,
    color: color.inkSecondary,
    marginTop: 2,
  },
  taskCard: {
    marginVertical: space.xs,
    padding: space.sm,
    backgroundColor: color.surfaceMuted,
    borderColor: color.border,
    borderWidth: 1,
  },
  taskTopRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.xs,
  },
  taskBadge: {
    fontSize: typography.size.small,
    fontWeight: '700',
    color: color.primary,
  },
  removeBtn: {
    paddingHorizontal: space.xs,
    paddingVertical: 2,
  },
  removeBtnText: {
    fontSize: typography.size.tiny,
    color: color.danger,
    fontWeight: '600',
  },
  subLabel: {
    fontSize: typography.size.tiny,
    fontWeight: '600',
    color: color.inkSecondary,
    marginBottom: space.xs,
    textTransform: 'uppercase',
  },
  chipRow: {
    flexDirection: 'row',
    gap: space.xs,
    marginBottom: space.xs,
    alignItems: 'center',
  },
  chip: {
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
    borderRadius: round.full,
    backgroundColor: color.surface,
    borderWidth: 1,
    borderColor: color.border,
  },
  chipActive: {
    backgroundColor: color.primaryPale,
    borderColor: color.primary,
  },
  chipText: {
    fontSize: typography.size.tiny,
    fontWeight: '600',
    color: color.inkSecondary,
  },
  chipTextActive: {
    color: color.primary,
    fontWeight: '700',
  },
  listItemRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingVertical: space.xs,
    borderBottomWidth: 1,
    borderBottomColor: color.border,
  },
  listItemText: {
    fontSize: typography.size.small,
    color: color.ink,
    flex: 1,
    paddingRight: space.sm,
  },
  removeSmallText: {
    fontSize: typography.size.tiny,
    color: color.danger,
    fontWeight: '600',
  },
  addRow: {
    flexDirection: 'row',
    gap: space.xs,
    alignItems: 'flex-end',
    marginTop: space.xs,
  },
  footerActions: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.lg,
    paddingTop: space.sm,
    borderTopWidth: 1,
    borderTopColor: color.border,
  },
});
