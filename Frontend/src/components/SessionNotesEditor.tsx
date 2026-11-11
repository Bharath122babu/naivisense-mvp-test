import React, { useEffect, useState } from 'react';
import { Alert, Pressable, StyleSheet, Switch, Text, View } from 'react-native';
import { asMessage } from '../api/client';
import { workflows } from '../api/workflowRuntime';
import type { SessionNoteFields } from '../api/workflows';
import { useRemote } from '../hooks/useRemote';
import { Action, InlineError, Input, LoadState, Panel, SectionHeading, Tag } from './Ui';
import { Icon } from './Icons';
import { VoiceDictationButton } from './VoiceDictationButton';
import { color, round, space, typography } from '../theme/tokens';

const STANDARD_ACTIVITIES = [
  'Sensory Processing',
  'Fine Motor Grasp',
  'Gross Motor Obstacle',
  'Receptive Language',
  'Turn Taking & Sharing',
  'Speech Articulation',
  'Visual Tracking',
  'Self-Regulation Break',
  'Symbolic Play',
  'Focus & Attention Task',
];

const MOODS = ['Happy', 'Calm', 'Neutral', 'Frustrated', 'Upset'] as const;

/** Clinical notes are never stored locally or uploaded for processing outside the existing backend. */
export function SessionNotesEditor({
  sessionId,
  revision,
  publishedInitially = false,
  onSaved,
}: {
  sessionId: string;
  revision?: string;
  publishedInitially?: boolean;
  onSaved: () => Promise<void>;
}) {
  const draft = useRemote(() => workflows.getDraft(sessionId), [sessionId]);
  const published = useRemote(() => workflows.getNotes(sessionId), [sessionId]);
  const [initialised, setInitialised] = useState(false);

  useEffect(() => {
    setInitialised(false);
    setNotes({ publish_to_parent: false });
    setScores({});
    setActivities([]);
    setError(null);
    setSuccess(null);
  }, [sessionId]);

  const [notes, setNotes] = useState<SessionNoteFields>({ publish_to_parent: false });
  const [scores, setScores] = useState<Record<string, string>>({});
  const [activities, setActivities] = useState<string[]>([]);
  const [newActivity, setNewActivity] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [success, setSuccess] = useState<string | null>(null);

  const version = draft.data?.draft_version;

  useEffect(() => {
    if (draft.loading || published.loading || !draft.data || !published.data || initialised) return;
    const loaded = draft.data.data ?? published.data.data;
    const form: SessionNoteFields = loaded ?? { publish_to_parent: false };
    setNotes({
      ...form,
      publish_to_parent: typeof form.publish_to_parent === 'boolean' ? form.publish_to_parent : publishedInitially,
    });
    setScores(
      Object.fromEntries(
        ['attention_score', 'communication_score', 'motor_score', 'behavior_score'].map((k) => [
          k,
          form[k as keyof SessionNoteFields] === null || form[k as keyof SessionNoteFields] === undefined
            ? ''
            : String(form[k as keyof SessionNoteFields]),
        ])
      )
    );
    setActivities(Array.isArray(form.activities) ? form.activities : []);
    setInitialised(true);
  }, [draft.data, published.data, draft.loading, published.loading, initialised, publishedInitially]);

  const update = (key: keyof SessionNoteFields, value: string | boolean | undefined | null) =>
    setNotes((s) => ({ ...s, [key]: value }));

  const toggleActivity = (act: string) => {
    if (activities.includes(act)) {
      setActivities(activities.filter((a) => a !== act));
    } else {
      setActivities([...activities, act]);
    }
  };

  const addCustomActivity = () => {
    if (!newActivity.trim()) return;
    if (!activities.includes(newActivity.trim())) {
      setActivities([...activities, newActivity.trim()]);
    }
    setNewActivity('');
  };

  const collect = (): SessionNoteFields => {
    const changed = { ...notes };
    for (const key of ['attention_score', 'communication_score', 'motor_score', 'behavior_score'] as const) {
      const value = scores[key]?.trim() ?? '';
      changed[key] = value === '' ? null : Number(value);
    }
    changed.activities = activities.length ? activities : undefined;
    return changed;
  };

  async function saveDraft() {
    if (!version) {
      setError('Draft version is missing. Reload first.');
      return;
    }
    setBusy(true);
    setError(null);
    setSuccess(null);
    try {
      await workflows.saveDraft(sessionId, collect(), version);
      await draft.reload();
      setSuccess('Private clinical draft saved to the centre server.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function publish() {
    if (!revision || !version) {
      setError('Session or draft revision is missing. Reload the appointment.');
      return;
    }
    setBusy(true);
    setError(null);
    setSuccess(null);
    try {
      if (published.data?.data) await workflows.editNotes(sessionId, collect(), revision, version);
      else await workflows.submitNotes(sessionId, collect(), revision, version);
      await Promise.all([draft.reload(), published.reload(), onSaved()]);
      setSuccess(
        notes.publish_to_parent
          ? 'Notes saved and published to the family care portal.'
          : 'Clinical notes saved securely for authorized staff only.'
      );
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      <SectionHeading>Clinical Session Documentation</SectionHeading>
      <LoadState
        loading={draft.loading || published.loading}
        error={draft.error ?? published.error}
        retry={() => {
          void Promise.all([draft.reload(), published.reload()]);
        }}
      >
        <Panel>
          <View style={editorStyles.statusHeader}>
            <Tag tone="amber">Clinical Record</Tag>
            {published.data?.data ? (
              <Tag tone="green" size="compact">
                Notes Submitted
              </Tag>
            ) : (
              <Tag tone="neutral" size="compact">
                Draft Pending
              </Tag>
            )}
          </View>

          <Text style={editorStyles.subText}>
            Drafts are private to the author until published. Submitting completes clinical record documentation.
          </Text>

          {/* 1. Session Mood Selection */}
          <Text style={editorStyles.fieldLabel}>Child Mood During Session</Text>
          <View style={editorStyles.chipRow}>
            {MOODS.map((m) => {
              const active = notes.mood === m;
              return (
                <Pressable
                  key={m}
                  onPress={() => update('mood', m)}
                  style={[editorStyles.chip, active && editorStyles.chipActive]}
                >
                  <Text style={[editorStyles.chipText, active && editorStyles.chipTextActive]}>{m}</Text>
                </Pressable>
              );
            })}
          </View>

          {/* 2. Structured Clinical Scores (0–10) */}
          <Text style={editorStyles.fieldLabel}>Clinical Milestone Ratings (0–10)</Text>
          <View style={editorStyles.scoresGrid}>
            {(
              [
                { key: 'attention_score', label: 'Attention' },
                { key: 'communication_score', label: 'Communication' },
                { key: 'motor_score', label: 'Motor Skills' },
                { key: 'behavior_score', label: 'Behavior' },
              ] as const
            ).map(({ key, label }) => {
              const val = scores[key] ?? '';
              return (
                <View key={key} style={editorStyles.scoreItem}>
                  <Text style={editorStyles.scoreLabel}>{label}</Text>
                  <Input
                    label=""
                    value={val}
                    onChange={(v) => setScores((s) => ({ ...s, [key]: v }))}
                    placeholder="0–10"
                    keyboardType="number-pad"
                  />
                </View>
              );
            })}
          </View>

          {/* 3. Activities Performed */}
          <Text style={editorStyles.fieldLabel}>Activities Performed</Text>
          <View style={editorStyles.chipRow}>
            {STANDARD_ACTIVITIES.map((act) => {
              const selected = activities.includes(act);
              return (
                <Pressable
                  key={act}
                  onPress={() => toggleActivity(act)}
                  style={[editorStyles.chip, selected && editorStyles.chipActive]}
                >
                  <Text style={[editorStyles.chipText, selected && editorStyles.chipTextActive]}>{act}</Text>
                </Pressable>
              );
            })}
          </View>

          <View style={editorStyles.customActRow}>
            <View style={{ flex: 1 }}>
              <Input
                label=""
                placeholder="Add custom activity..."
                value={newActivity}
                onChange={setNewActivity}
              />
            </View>
            <Pressable onPress={addCustomActivity} style={editorStyles.addActBtn}>
              <Text style={editorStyles.addActBtnText}>Add</Text>
            </Pressable>
          </View>

          {/* 4. Observations & Notes */}
          <View style={editorStyles.sectionTitleRow}>
            <Text style={editorStyles.fieldLabel}>General Session Observations</Text>
            <VoiceDictationButton
              currentText={notes.observations ?? ''}
              onUpdateText={(v) => update('observations', v)}
            />
          </View>
          <Input
            label=""
            value={notes.observations ?? ''}
            onChange={(v) => update('observations', v)}
            multiline
            placeholder="Clinical observations regarding sensory response, focus, and participation."
          />

          <View style={editorStyles.sectionTitleRow}>
            <Text style={editorStyles.fieldLabel}>Observed Tantrums & Dysregulation</Text>
            <VoiceDictationButton
              currentText={notes.tantrums_observed ?? ''}
              onUpdateText={(v) => update('tantrums_observed', v)}
            />
          </View>
          <Input
            label=""
            value={notes.tantrums_observed ?? ''}
            onChange={(v) => update('tantrums_observed', v)}
            multiline
            placeholder="Triggers, frequency, duration, and behavioral patterns observed."
          />

          <View style={editorStyles.sectionTitleRow}>
            <Text style={editorStyles.fieldLabel}>Resolution & De-escalation Notes</Text>
            <VoiceDictationButton
              currentText={notes.resolution_notes ?? ''}
              onUpdateText={(v) => update('resolution_notes', v)}
            />
          </View>
          <Input
            label=""
            value={notes.resolution_notes ?? ''}
            onChange={(v) => update('resolution_notes', v)}
            multiline
            placeholder="Effective de-escalation strategies or self-regulation aids utilized."
          />

          <View style={editorStyles.sectionTitleRow}>
            <Text style={editorStyles.fieldLabel}>What Worked (Strengths)</Text>
            <VoiceDictationButton
              currentText={notes.what_worked ?? ''}
              onUpdateText={(v) => update('what_worked', v)}
            />
          </View>
          <Input
            label=""
            value={notes.what_worked ?? ''}
            onChange={(v) => update('what_worked', v)}
            multiline
            placeholder="Interventions that elicited positive responses and high engagement."
          />

          <View style={editorStyles.sectionTitleRow}>
            <Text style={editorStyles.fieldLabel}>What Did Not Work (Challenges)</Text>
            <VoiceDictationButton
              currentText={notes.what_didnt_work ?? ''}
              onUpdateText={(v) => update('what_didnt_work', v)}
            />
          </View>
          <Input
            label=""
            value={notes.what_didnt_work ?? ''}
            onChange={(v) => update('what_didnt_work', v)}
            multiline
            placeholder="Activities or sensory inputs that prompted fatigue, resistance, or withdrawal."
          />

          <View style={editorStyles.sectionTitleRow}>
            <Text style={editorStyles.fieldLabel}>Homework & Family Guidance (Published)</Text>
            <VoiceDictationButton
              currentText={notes.homework ?? ''}
              onUpdateText={(v) => update('homework', v)}
            />
          </View>
          <Input
            label=""
            value={notes.homework ?? ''}
            onChange={(v) => update('homework', v)}
            multiline
            placeholder="Specific tasks and routines for parents to reinforce at home."
          />

          <View style={editorStyles.sectionTitleRow}>
            <Text style={editorStyles.fieldLabel}>Private Progress Log (Internal Team Only)</Text>
            <VoiceDictationButton
              currentText={notes.progress_log ?? ''}
              onUpdateText={(v) => update('progress_log', v)}
            />
          </View>
          <Input
            label=""
            value={notes.progress_log ?? ''}
            onChange={(v) => update('progress_log', v)}
            multiline
            placeholder="Internal progress notes not visible to parents."
          />

          <View style={editorStyles.sectionTitleRow}>
            <Text style={editorStyles.fieldLabel}>Confidential Clinical Notes</Text>
            <VoiceDictationButton
              currentText={notes.notes ?? ''}
              onUpdateText={(v) => update('notes', v)}
            />
          </View>
          <Input
            label=""
            value={notes.notes ?? ''}
            onChange={(v) => update('notes', v)}
            multiline
            placeholder="Internal therapist-to-supervisor documentation."
          />

          {/* 5. Toggles */}
          <View style={editorStyles.switchRow}>
            <View style={{ flex: 1, paddingRight: space.md }}>
              <Text style={editorStyles.switchTitle}>Clinical Follow-up Required</Text>
              <Text style={editorStyles.switchSub}>
                Flags this session for supervisory review by the lead therapist or clinical psychologist.
              </Text>
            </View>
            <Switch
              accessibilityLabel="Follow-up required"
              value={notes.follow_up_required === true}
              onValueChange={(v: boolean) => update('follow_up_required', v)}
            />
          </View>

          <View style={editorStyles.switchRow}>
            <View style={{ flex: 1, paddingRight: space.md }}>
              <Text style={editorStyles.switchTitle}>Publish Notes to Family Care Portal</Text>
              <Text style={editorStyles.switchSub}>
                Makes homework, what worked, and general observations visible to parents.
              </Text>
            </View>
            <Switch
              accessibilityLabel="Publish clinical notes to parent"
              value={notes.publish_to_parent === true}
              onValueChange={(v: boolean) => update('publish_to_parent', v)}
            />
          </View>

          <InlineError message={error} />
          {success ? (
            <Text accessibilityRole="alert" style={editorStyles.successAlert}>
              {success}
            </Text>
          ) : null}

          {/* Action Buttons */}
          <View style={editorStyles.btnCol}>
            <Action
              label="Save Private Draft"
              secondary
              busy={busy}
              disabled={!initialised}
              onPress={() => void saveDraft()}
            />
            <Action
              label={published.data?.data ? 'Update Clinical Notes' : 'Submit Clinical Notes'}
              busy={busy}
              disabled={!initialised || !revision}
              onPress={() =>
                Alert.alert(
                  'Confirm Clinical Submission',
                  notes.publish_to_parent
                    ? 'Submit these notes and publish selected guidance to the family?'
                    : 'Submit these clinical notes for internal clinical staff only?',
                  [
                    { text: 'Keep editing', style: 'cancel' },
                    { text: 'Submit notes', onPress: () => void publish() },
                  ]
                )
              }
            />
          </View>
        </Panel>
      </LoadState>
    </>
  );
}

const editorStyles = StyleSheet.create({
  sectionTitleRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginTop: space.sm,
    marginBottom: space.xs,
  },
  statusHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.xs,
  },
  subText: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    lineHeight: 18,
    marginBottom: space.md,
  },
  fieldLabel: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
    color: color.inkSecondary,
    marginTop: space.sm,
    marginBottom: space.xs,
    textTransform: 'uppercase',
  },
  chipRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.sm,
  },
  chip: {
    paddingVertical: 6,
    paddingHorizontal: 12,
    borderRadius: round.full,
    backgroundColor: color.surfaceMuted,
    borderWidth: 1,
    borderColor: color.border,
  },
  chipActive: {
    backgroundColor: color.primaryPale,
    borderColor: color.primary,
  },
  chipText: {
    fontSize: typography.size.small,
    color: color.inkSecondary,
  },
  chipTextActive: {
    color: color.primary,
    fontWeight: typography.weight.bold,
  },
  scoresGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginBottom: space.sm,
  },
  scoreItem: {
    flex: 1,
    minWidth: 70,
  },
  scoreLabel: {
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.medium,
    color: color.inkSecondary,
    marginBottom: 2,
  },
  customActRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    marginBottom: space.sm,
  },
  addActBtn: {
    backgroundColor: color.teal,
    paddingVertical: 10,
    paddingHorizontal: 16,
    borderRadius: round.md,
    alignSelf: 'flex-end',
    marginBottom: 4,
  },
  addActBtnText: {
    color: color.inkInverse,
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
  },
  switchRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingVertical: space.sm,
    borderTopWidth: 1,
    borderTopColor: color.divider,
  },
  switchTitle: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.semibold,
    color: color.ink,
  },
  switchSub: {
    fontSize: typography.size.tiny,
    color: color.inkMuted,
    marginTop: 2,
    lineHeight: 16,
  },
  successAlert: {
    color: color.teal,
    fontSize: typography.size.body,
    fontWeight: typography.weight.medium,
    marginVertical: space.sm,
  },
  btnCol: {
    marginTop: space.md,
    gap: space.sm,
  },
});
