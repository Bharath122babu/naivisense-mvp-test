import React, { useEffect, useMemo, useState } from 'react';
import { Pressable, StyleSheet, Switch, Text, View } from 'react-native';
import { asMessage } from '../api/client';
import { workflows } from '../api/workflowRuntime';
import type { SessionNoteFields } from '../api/workflows';
import { useRemote } from '../hooks/useRemote';
import { borders, colors, radius, space, typography, typographyStyles } from '../theme/tokens';
import { Icon } from './Icons';
import {
  Button,
  Card,
  ConfirmationDialog,
  Divider,
  FormField,
  InlineError,
  LoadState,
  NoticeBanner,
  StatusBadge,
  Tag,
} from './Ui';
import { VoiceDictationButton } from './VoiceDictationButton';
import {
  MOOD_OPTIONS,
  SESSION_SCORE_FIELDS,
  STANDARD_SESSION_ACTIVITIES,
  countDocumentedNoteSections,
  validateAllSessionScores,
} from './clinical/workflowSpecs';

type SectionId = 'mood' | 'activities' | 'scores' | 'family' | 'internal';

/**
 * Progressive-disclosure clinical documentation workspace with strict Parent-Visible vs
 * Internal Team separation, quick 0-10 score steppers, private server draft recovery/discard,
 * explicit dirty tracking, and accessible confirmation dialogs (zero silent data loss).
 */
export function SessionNotesEditor({
  sessionId,
  revision,
  sessionStatus,
  publishedInitially = false,
  onSaved,
}: {
  sessionId: string;
  revision?: string;
  sessionStatus?: string;
  publishedInitially?: boolean;
  onSaved: () => Promise<void>;
}) {
  const draft = useRemote(() => workflows.getDraft(sessionId), [sessionId]);
  const published = useRemote(() => workflows.getNotes(sessionId), [sessionId]);
  const [initialised, setInitialised] = useState(false);
  const [restoredFromDraft, setRestoredFromDraft] = useState(false);

  const [notes, setNotes] = useState<SessionNoteFields>({ publish_to_parent: false });
  const [scores, setScores] = useState<Record<string, string>>({});
  const [activities, setActivities] = useState<string[]>([]);
  const [newActivity, setNewActivity] = useState('');
  const [dirty, setDirty] = useState(false);

  const [openSections, setOpenSections] = useState<Record<SectionId, boolean>>({
    mood: true,
    activities: true,
    scores: true,
    family: true,
    internal: false,
  });

  const [confirmModal, setConfirmModal] = useState<'submit' | 'discard_draft' | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [success, setSuccess] = useState<string | null>(null);

  useEffect(() => {
    setInitialised(false);
    setRestoredFromDraft(false);
    setNotes({ publish_to_parent: publishedInitially });
    setScores({});
    setActivities([]);
    setNewActivity('');
    setDirty(false);
    setError(null);
    setSuccess(null);
  }, [sessionId, publishedInitially]);

  const version = draft.data?.draft_version;
  const hasServerDraft = Boolean(draft.data?.data && version && version !== 'none');

  useEffect(() => {
    if (draft.loading || published.loading || !draft.data || !published.data || initialised) return;
    const loaded = draft.data.data ?? published.data.data;
    const form: SessionNoteFields = loaded ?? { publish_to_parent: publishedInitially };
    setNotes({
      ...form,
      publish_to_parent:
        typeof form.publish_to_parent === 'boolean' ? form.publish_to_parent : publishedInitially,
    });
    setScores(
      Object.fromEntries(
        SESSION_SCORE_FIELDS.map(({ key }) => [
          key,
          form[key] === null || form[key] === undefined ? '' : String(form[key]),
        ])
      )
    );
    setActivities(Array.isArray(form.activities) ? form.activities : []);
    setRestoredFromDraft(Boolean(draft.data.data));
    setDirty(false);
    setInitialised(true);
  }, [draft.data, published.data, draft.loading, published.loading, initialised, publishedInitially]);

  const toggleSection = (id: SectionId) =>
    setOpenSections((prev) => ({ ...prev, [id]: !prev[id] }));

  const update = (key: keyof SessionNoteFields, value: string | boolean | undefined | null) => {
    setDirty(true);
    setNotes((s) => ({ ...s, [key]: value }));
  };

  const updateScore = (key: string, next: string) => {
    setDirty(true);
    setScores((s) => ({ ...s, [key]: next }));
  };

  const stepScore = (key: string, delta: number) => {
    const raw = (scores[key] ?? '').trim();
    const cur = raw === '' ? (delta > 0 ? 4 : 5) : Number(raw);
    const safe = Number.isInteger(cur) ? cur : 5;
    const next = Math.max(0, Math.min(10, safe + delta));
    updateScore(key, String(next));
  };

  const clearAllScores = () => {
    setDirty(true);
    setScores({});
  };

  const toggleActivity = (act: string) => {
    setDirty(true);
    setActivities((prev) =>
      prev.includes(act) ? prev.filter((a) => a !== act) : [...prev, act]
    );
  };

  const addCustomActivity = () => {
    const clean = newActivity.trim();
    if (!clean) return;
    if (!activities.includes(clean)) {
      setDirty(true);
      setActivities((prev) => [...prev, clean]);
    }
    setNewActivity('');
  };

  const collect = (): SessionNoteFields => {
    const changed = { ...notes };
    for (const { key } of SESSION_SCORE_FIELDS) {
      const value = (scores[key] ?? '').trim();
      changed[key] = value === '' ? null : Number(value);
    }
    changed.activities = activities.length ? activities : undefined;
    return changed;
  };

  const sectionProgress = useMemo(
    () => countDocumentedNoteSections(notes, scores, activities),
    [notes, scores, activities]
  );

  async function saveDraft() {
    if (!version) {
      setError('Draft revision is missing. Reload the session first.');
      return;
    }
    const scoreError = validateAllSessionScores(scores);
    if (scoreError) {
      setError(scoreError);
      return;
    }
    setBusy(true);
    setError(null);
    setSuccess(null);
    try {
      await workflows.saveDraft(sessionId, collect(), version);
      await draft.reload();
      setDirty(false);
      setRestoredFromDraft(true);
      setSuccess('Private clinical draft saved securely on the centre server.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function discardDraft() {
    setConfirmModal(null);
    if (!version || version === 'none') return;
    setBusy(true);
    setError(null);
    setSuccess(null);
    try {
      await workflows.deleteDraft(sessionId, version);
      setInitialised(false);
      setRestoredFromDraft(false);
      await Promise.all([draft.reload(), published.reload()]);
      setSuccess('Server draft discarded. Showing saved session notes.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function publish() {
    setConfirmModal(null);
    if (!revision || !version) {
      setError('Session or draft revision is missing. Reload the appointment.');
      return;
    }
    const scoreError = validateAllSessionScores(scores);
    if (scoreError) {
      setError(scoreError);
      return;
    }
    setBusy(true);
    setError(null);
    setSuccess(null);
    try {
      const payload = collect();
      if (published.data?.data) {
        await workflows.editNotes(sessionId, payload, revision, version);
      } else {
        await workflows.submitNotes(sessionId, payload, revision, version);
      }
      setInitialised(false);
      setRestoredFromDraft(false);
      setDirty(false);
      await Promise.all([draft.reload(), published.reload(), onSaved()]);
      setSuccess(
        notes.publish_to_parent
          ? 'Clinical notes submitted and shared with the parent care portal.'
          : 'Clinical notes saved securely for internal clinical staff only.'
      );
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  const isAlreadySubmitted = Boolean(published.data?.data);
  const canEditNotes = sessionStatus !== 'cancelled' && sessionStatus !== 'no_show';

  return (
    <Card
      variant="clinical"
      leadingIcon="file-text"
      eyebrow="Session Documentation"
      title="Clinical Session Notes"
      subtitle={`${sectionProgress.populated} of ${sectionProgress.total} clinical sections documented`}
      trailing={
        <StatusBadge
          status={isAlreadySubmitted ? 'approved' : dirty ? 'warning' : 'pending'}
          label={isAlreadySubmitted ? (dirty ? 'Submitted · Unsaved Edits' : 'Notes Submitted') : dirty ? 'Unsaved Edits' : 'Draft / Pending'}
          size="compact"
        />
      }
      style={localStyles.rootCard}
    >
      <LoadState
        loading={draft.loading || published.loading}
        error={draft.error ?? published.error}
        retry={() => void Promise.all([draft.reload(), published.reload()])}
      >
        {!canEditNotes ? (
          <NoticeBanner
            tone="warning"
            title="Documentation Closed"
            message={`Clinical notes cannot be submitted when a session is marked ${sessionStatus?.replace(/_/g, ' ')}.`}
          />
        ) : null}

        {restoredFromDraft && hasServerDraft ? (
          <View style={{ marginBottom: space.sm }}>
            <NoticeBanner
              tone="info"
              title="Private Draft Restored"
              message="Showing your saved private draft from the server. Drafts remain hidden from parents until you submit notes."
            />
          </View>
        ) : null}

        {success ? (
          <View style={{ marginBottom: space.sm }}>
            <NoticeBanner tone="teal" title="Notes Saved" message={success} />
          </View>
        ) : null}
        <InlineError message={error} />

        {/* SECTION A: Mood & Engagement */}
        <AccordionSection
          title="1. Child Mood & Engagement"
          summary={notes.mood ? `Mood: ${notes.mood}` : 'Select observed session mood'}
          expanded={openSections.mood}
          onToggle={() => toggleSection('mood')}
        >
          <View style={localStyles.chipRow}>
            {MOOD_OPTIONS.map((m) => {
              const active = notes.mood === m;
              return (
                <Pressable
                  key={m}
                  accessibilityRole="button"
                  accessibilityState={{ selected: active }}
                  onPress={() => update('mood', active ? null : m)}
                  style={[localStyles.chip, active && localStyles.chipActive]}
                >
                  <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                    {m}
                  </Text>
                </Pressable>
              );
            })}
          </View>
        </AccordionSection>

        {/* SECTION B: Activities & Therapeutic Focus */}
        <AccordionSection
          title="2. Activities & Interventions"
          summary={
            activities.length > 0
              ? `${activities.length} activity${activities.length === 1 ? '' : 's'} selected`
              : 'Tap activities performed during session'
          }
          expanded={openSections.activities}
          onToggle={() => toggleSection('activities')}
        >
          <View style={localStyles.chipRow}>
            {STANDARD_SESSION_ACTIVITIES.map((act) => {
              const selected = activities.includes(act);
              return (
                <Pressable
                  key={act}
                  accessibilityRole="button"
                  accessibilityState={{ selected }}
                  onPress={() => toggleActivity(act)}
                  style={[localStyles.chip, selected && localStyles.chipActive]}
                >
                  <Text style={[localStyles.chipText, selected && localStyles.chipTextActive]}>
                    {act}
                  </Text>
                </Pressable>
              );
            })}
            {activities
              .filter((a) => !(STANDARD_SESSION_ACTIVITIES as readonly string[]).includes(a))
              .map((custom) => (
                <Pressable
                  key={custom}
                  accessibilityRole="button"
                  accessibilityState={{ selected: true }}
                  onPress={() => toggleActivity(custom)}
                  style={[localStyles.chip, localStyles.chipActive]}
                >
                  <Text style={[localStyles.chipText, localStyles.chipTextActive]}>
                    {custom} ×
                  </Text>
                </Pressable>
              ))}
          </View>

          <View style={localStyles.customActivityRow}>
            <View style={{ flex: 1 }}>
              <FormField
                label="Add Custom Activity"
                placeholder="e.g. Bilateral pegboard sequencing"
                value={newActivity}
                onChange={setNewActivity}
                onSubmitEditing={addCustomActivity}
              />
            </View>
            <Button
              label="Add"
              variant="secondary"
              size="small"
              fullWidth={false}
              disabled={!newActivity.trim()}
              onPress={addCustomActivity}
              style={{ marginTop: 22 }}
            />
          </View>
        </AccordionSection>

        {/* SECTION C: Structured Milestone Scores (0-10) */}
        <AccordionSection
          title="3. Developmental Milestone Ratings (0–10)"
          summary="Optional whole-number ratings across 4 domains"
          expanded={openSections.scores}
          onToggle={() => toggleSection('scores')}
        >
          <View style={localStyles.scoresGrid}>
            {SESSION_SCORE_FIELDS.map(({ key, label }) => {
              const val = scores[key] ?? '';
              return (
                <View key={key} style={localStyles.scoreCard}>
                  <Text style={localStyles.scoreLabel}>{label}</Text>
                  <View style={localStyles.stepperRow}>
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel={`Decrease ${label} score`}
                      onPress={() => stepScore(key, -1)}
                      style={localStyles.stepperBtn}
                    >
                      <Text style={localStyles.stepperBtnText}>−</Text>
                    </Pressable>
                    <View style={localStyles.scoreInputWrap}>
                      <FormField
                        value={val}
                        onChange={(v) => updateScore(key, v.replace(/[^\d]/g, '').slice(0, 2))}
                        placeholder="—"
                        type="number"
                        maxLength={2}
                        accessibilityLabel={`${label} score 0 to 10`}
                        containerStyle={{ marginBottom: 0 }}
                      />
                    </View>
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel={`Increase ${label} score`}
                      onPress={() => stepScore(key, 1)}
                      style={localStyles.stepperBtn}
                    >
                      <Text style={localStyles.stepperBtnText}>+</Text>
                    </Pressable>
                  </View>
                </View>
              );
            })}
          </View>
          {Object.values(scores).some((v) => v.trim() !== '') ? (
            <Button
              label="Clear All Scores"
              variant="ghost"
              size="small"
              fullWidth={false}
              onPress={clearAllScores}
            />
          ) : null}
        </AccordionSection>

        {/* SECTION D: Parent-Visible Observations & Homework */}
        <AccordionSection
          title="4. Parent-Visible Guidance"
          summary="Shared when Publish to Family Portal is enabled"
          badge={<Tag tone="teal" size="compact">Family Portal</Tag>}
          expanded={openSections.family}
          onToggle={() => toggleSection('family')}
        >
          <DictatedNoteField
            label="General Session Observations"
            value={notes.observations ?? ''}
            onChange={(v) => update('observations', v)}
            placeholder="Sensory responses, joint attention, regulation, and participation highlights..."
          />
          <DictatedNoteField
            label="What Worked (Child Strengths)"
            value={notes.what_worked ?? ''}
            onChange={(v) => update('what_worked', v)}
            placeholder="Approaches or cues that elicited strong engagement..."
          />
          <DictatedNoteField
            label="Home Practice & Parent Guidance"
            value={notes.homework ?? ''}
            onChange={(v) => update('homework', v)}
            placeholder="Practical daily activities and cues for caregivers to continue at home..."
          />
        </AccordionSection>

        {/* SECTION E: Internal Clinical Notes & Follow-Up */}
        <AccordionSection
          title="5. Confidential Team Documentation"
          summary="Strictly restricted to authorized clinical staff"
          badge={<Tag tone="neutral" size="compact" icon="lock">Internal Only</Tag>}
          expanded={openSections.internal}
          onToggle={() => toggleSection('internal')}
        >
          <DictatedNoteField
            label="Observed Tantrums & Dysregulation"
            value={notes.tantrums_observed ?? ''}
            onChange={(v) => update('tantrums_observed', v)}
            placeholder="Antecedents, triggers, duration, and intensity..."
          />
          <DictatedNoteField
            label="Resolution & De-escalation Strategies"
            value={notes.resolution_notes ?? ''}
            onChange={(v) => update('resolution_notes', v)}
            placeholder="Co-regulation steps or supports that helped restore calm..."
          />
          <DictatedNoteField
            label="What Did Not Work / Challenges"
            value={notes.what_didnt_work ?? ''}
            onChange={(v) => update('what_didnt_work', v)}
            placeholder="Activities or sensory demands causing fatigue or refusal..."
          />
          <DictatedNoteField
            label="Internal Clinical Progress Log"
            value={notes.progress_log ?? ''}
            onChange={(v) => update('progress_log', v)}
            placeholder="Objective clinical progress tracking notes hidden from parents..."
          />
          <DictatedNoteField
            label="Confidential Clinical Supervision Notes"
            value={notes.notes ?? ''}
            onChange={(v) => update('notes', v)}
            placeholder="Private clinician-to-supervisor team context..."
          />

          <View style={localStyles.switchRow}>
            <View style={{ flex: 1, paddingRight: space.md }}>
              <Text style={localStyles.switchTitle}>Flag for Clinical Follow-up</Text>
              <Text style={localStyles.switchSub}>
                Creates an open supervisory follow-up item if none exists yet on this session.
              </Text>
            </View>
            <Switch
              accessibilityLabel="Clinical follow-up required"
              value={notes.follow_up_required === true}
              onValueChange={(v) => update('follow_up_required', v)}
            />
          </View>
        </AccordionSection>

        <Divider spacing="md" />

        {/* SECTION F: Family Visibility & Save Controls */}
        <View style={localStyles.switchRowNoBorder}>
          <View style={{ flex: 1, paddingRight: space.md }}>
            <Text style={localStyles.switchTitle}>Publish Selected Guidance to Family Portal</Text>
            <Text style={localStyles.switchSub}>
              Parents see observations, strengths, homework, scores, mood, and activities. Internal notes always stay confidential.
            </Text>
          </View>
          <Switch
            accessibilityLabel="Publish clinical notes to parent"
            value={notes.publish_to_parent === true}
            onValueChange={(v) => update('publish_to_parent', v)}
          />
        </View>

        <View style={localStyles.actionCluster}>
          <View style={localStyles.draftBtnRow}>
            <Button
              label="Save Private Draft"
              variant="secondary"
              size="small"
              leadingIcon="edit"
              loading={busy}
              disabled={!initialised || !canEditNotes}
              onPress={() => void saveDraft()}
              style={{ flex: 1 }}
            />
            {hasServerDraft ? (
              <Button
                label="Discard Draft"
                variant="outline"
                size="small"
                leadingIcon="trash"
                disabled={busy}
                onPress={() => setConfirmModal('discard_draft')}
                style={{ flex: 1 }}
              />
            ) : null}
          </View>

          <Button
            label={isAlreadySubmitted ? 'Update Clinical Notes' : 'Submit Clinical Notes'}
            variant="primary"
            leadingIcon="check-circle"
            loading={busy}
            disabled={!initialised || !revision || !canEditNotes}
            onPress={() => {
              const scoreError = validateAllSessionScores(scores);
              if (scoreError) {
                setError(scoreError);
                return;
              }
              setConfirmModal('submit');
            }}
          />
        </View>

        <ConfirmationDialog
          visible={confirmModal === 'submit'}
          title={isAlreadySubmitted ? 'Update Clinical Notes?' : 'Submit Clinical Notes?'}
          message={
            notes.publish_to_parent
              ? 'Save these clinical notes and publish family-facing guidance to the parent portal?'
              : 'Save these clinical notes for internal clinical staff only (hidden from the parent portal)?'
          }
          confirmLabel={isAlreadySubmitted ? 'Update Notes' : 'Submit Notes'}
          loading={busy}
          onCancel={() => setConfirmModal(null)}
          onConfirm={() => void publish()}
        />

        <ConfirmationDialog
          visible={confirmModal === 'discard_draft'}
          title="Discard Private Draft?"
          message="Remove your unsaved server draft and revert to the last submitted clinical notes? This cannot be undone."
          confirmLabel="Discard Draft"
          destructive
          loading={busy}
          onCancel={() => setConfirmModal(null)}
          onConfirm={() => void discardDraft()}
        />
      </LoadState>
    </Card>
  );
}

function AccordionSection({
  title,
  summary,
  badge,
  expanded,
  onToggle,
  children,
}: {
  title: string;
  summary: string;
  badge?: React.ReactNode;
  expanded: boolean;
  onToggle: () => void;
  children: React.ReactNode;
}) {
  return (
    <View style={localStyles.accordionBox}>
      <Pressable
        accessibilityRole="button"
        accessibilityState={{ expanded }}
        onPress={onToggle}
        style={localStyles.accordionHeader}
      >
        <View style={{ flex: 1, gap: 2 }}>
          <View style={localStyles.accordionTitleRow}>
            <Text style={localStyles.accordionTitle}>{title}</Text>
            {badge}
          </View>
          <Text style={localStyles.accordionSummary}>{summary}</Text>
        </View>
        <Icon
          name={expanded ? 'chevron-up' : 'chevron-down'}
          size={18}
          color={colors.textSecondary}
        />
      </Pressable>
      {expanded ? <View style={localStyles.accordionBody}>{children}</View> : null}
    </View>
  );
}

function DictatedNoteField({
  label,
  value,
  onChange,
  placeholder,
}: {
  label: string;
  value: string;
  onChange: (next: string) => void;
  placeholder: string;
}) {
  return (
    <View style={{ marginBottom: space.xs }}>
      <View style={localStyles.dictationRow}>
        <Text style={localStyles.dictationLabel}>{label}</Text>
        <VoiceDictationButton currentText={value} onUpdateText={onChange} />
      </View>
      <FormField
        value={value}
        onChange={onChange}
        placeholder={placeholder}
        type="multiline"
        accessibilityLabel={label}
      />
    </View>
  );
}

const localStyles = StyleSheet.create({
  rootCard: {
    marginTop: space.md,
  },
  accordionBox: {
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    borderRadius: radius.md,
    backgroundColor: colors.surface,
    marginBottom: space.sm,
    overflow: 'hidden',
  },
  accordionHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    padding: space.md,
    backgroundColor: colors.surfaceSecondary,
    gap: space.sm,
    minHeight: 52,
  },
  accordionTitleRow: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  accordionTitle: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.callout,
  },
  accordionSummary: {
    ...typographyStyles.caption,
  },
  accordionBody: {
    padding: space.md,
    backgroundColor: colors.surface,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
  chipRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  chip: {
    paddingHorizontal: space.md,
    paddingVertical: space.xs + 2,
    borderRadius: radius.chip,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surfaceSecondary,
    minHeight: 38,
    justifyContent: 'center',
  },
  chipActive: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accent,
  },
  chipText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  chipTextActive: {
    color: colors.accentDeep,
    fontWeight: typography.weight.semibold,
  },
  customActivityRow: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: space.sm,
    marginTop: space.md,
  },
  scoresGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  scoreCard: {
    flex: 1,
    minWidth: 140,
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    padding: space.sm,
    gap: space.xs,
  },
  scoreLabel: {
    ...typographyStyles.label,
    color: colors.textPrimary,
  },
  stepperRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  stepperBtn: {
    width: 38,
    height: 38,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surface,
    alignItems: 'center',
    justifyContent: 'center',
  },
  stepperBtnText: {
    ...typographyStyles.sectionTitle,
    color: colors.primary,
  },
  scoreInputWrap: {
    flex: 1,
  },
  dictationRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.xs,
    gap: space.sm,
  },
  dictationLabel: {
    ...typographyStyles.label,
    color: colors.textSecondary,
    flex: 1,
  },
  switchRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingTop: space.md,
    marginTop: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
  switchRowNoBorder: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    marginBottom: space.md,
  },
  switchTitle: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.callout,
  },
  switchSub: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  actionCluster: {
    gap: space.sm,
  },
  draftBtnRow: {
    flexDirection: 'row',
    gap: space.sm,
  },
});
