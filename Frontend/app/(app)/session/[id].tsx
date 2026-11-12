import React, { useEffect, useState } from 'react';
import { Alert, Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { SessionNotesEditor } from '../../../src/components/SessionNotesEditor';
import { SessionActions } from '../../../src/components/SessionActions';
import { SessionEditPanel } from '../../../src/components/SessionEditPanel';
import { useAuth } from '../../../src/auth/AuthProvider';
import { ApiError, asMessage } from '../../../src/api/client';
import { data } from '../../../src/data/repositories';
import type { Session, SessionFeedback } from '../../../src/data/domain';
import { personName, sessionCentreDate } from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
import { locationService } from '../../../src/services/LocationService';
import {
  Action,
  AppHeader,
  Empty,
  InlineError,
  Input,
  Labeled,
  LoadState,
  NoticeBanner,
  Panel,
  Screen,
  SectionHeading,
  Tag,
  type Tone,
} from '../../../src/components/Ui';
import { Icon } from '../../../src/components/Icons';
import { color, round, space, typography } from '../../../src/theme/tokens';
import { useSafeBack } from '../../../src/navigation/back';

const allowMissing = <T,>(fn: () => Promise<T>): Promise<T | null> =>
  fn().catch((e) => {
    if (e instanceof ApiError && e.status === 404) return null;
    throw e;
  });

export default function SessionDetail() {
  const { id: param } = useLocalSearchParams<{ id: string }>();
  const id = String(param || '');
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const session = useRemote<Session>(() => data.sessions.one(id), [id]);
  const feedback = useRemote(() => allowMissing<SessionFeedback>(() => data.sessions.feedback(id)), [id]);

  const [rating, setRating] = useState(5);
  const [comment, setComment] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    setRating(5);
    setComment('');
    setError(null);
  }, [id]);

  const canSubmit = state.user?.role === 'parent' && session.data?.status === 'completed';
  const existing = feedback.data;

  useEffect(() => {
    if (existing) {
      setRating(existing.rating ?? 5);
      setComment(existing.comment ?? '');
    }
  }, [existing?._id, existing?.updated_at]);

  const publicNotes = useRemote<Record<string, unknown>>(
    () =>
      state.user?.role === 'parent'
        ? data.sessions.notes(id)
        : Promise.resolve({} as Record<string, unknown>),
    [id, state.user?.role]
  );

  async function submit() {
    if (comment.length > 2000) {
      setError('Feedback must be at most 2,000 characters.');
      return;
    }
    setBusy(true);
    setError(null);
    try {
      if (existing) {
        if (!existing.updated_at)
          throw new Error('Cannot safely edit feedback without its server revision. Reload the screen.');
        await data.sessions.updateFeedback(id, rating, comment.trim(), existing.updated_at);
      } else {
        await data.sessions.submitFeedback(id, rating, comment.trim());
      }
      await feedback.reload();
      setComment('');
      Alert.alert('Feedback Recorded', 'Your feedback has been securely saved by the centre.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  const isRefreshing = session.loading || feedback.loading || publicNotes.loading;
  const refreshAll = async () => {
    await Promise.allSettled([session.reload(), feedback.reload(), publicNotes.reload()]);
  };

  const status = session.data?.status || 'Scheduled';
  let statusTone: Tone = 'blue';
  if (status.toLowerCase() === 'completed') statusTone = 'green';
  else if (status.toLowerCase().includes('progress')) statusTone = 'amber';
  else if (status.toLowerCase() === 'cancelled') statusTone = 'red';

  const therapyTitle =
    session.data?.therapy_type ||
    session.data?.session_type ||
    session.data?.type ||
    'Therapy Session';

  return (
    <Screen
      refreshControl={
        <RefreshControl refreshing={isRefreshing} onRefresh={() => void refreshAll()} tintColor={color.primary} />
      }
    >
      <AppHeader
        title={therapyTitle.replace(/_/g, ' ')}
        subtitle="Appointment Record & Notes"
        onBack={goBack}
      />

      <LoadState loading={session.loading} error={session.error} retry={() => void session.reload()}>
        {session.data && (
          <Panel>
            <View style={styles.headerRow}>
              <Text style={styles.sessionTitle}>{therapyTitle.replace(/_/g, ' ')}</Text>
              <Tag tone={statusTone} size="compact">
                {status.replace(/_/g, ' ')}
              </Tag>
            </View>

            <View style={{ marginTop: space.sm }}>
              <Labeled label="Scheduled wall time" value={sessionCentreDate(session.data)} icon="calendar" />
              <Labeled
                label="Therapist"
                value={
                  personName(session.data.therapist_id) ||
                  (typeof session.data.therapist_id === 'string' ? 'Assigned therapist' : 'Not assigned')
                }
                icon="users"
              />
              <Labeled label="Attendance record" value={session.data.attendance || 'Not yet recorded'} icon="clock" />
            </View>

            {/* Parent Attendance Action */}
            {session.data.hasPendingAttendance && state.user?.role === 'parent' ? (
              <View style={{ marginTop: space.md }}>
                <NoticeBanner
                  tone="warning"
                  title="Session Attendance Pending"
                  message="Check-in is open for this session. Confirm your attendance with the centre."
                />
                <View style={{ marginTop: space.xs }}>
                  <Action
                    label="Confirm Session Attendance"
                    icon="check-circle"
                    busy={busy}
                    onPress={async () => {
                      setBusy(true);
                      setError(null);
                      try {
                        try {
                          await locationService.getCurrentPosition();
                        } catch {
                          // Fallback if location permission denied on web
                        }
                        await data.attendance.parentCheckin(id);
                        await session.reload();
                        Alert.alert('Attendance Recorded', 'Your check-in has been registered successfully.');
                      } catch (e) {
                        setError(asMessage(e));
                      } finally {
                        setBusy(false);
                      }
                    }}
                  />
                </View>
              </View>
            ) : null}
          </Panel>
        )}
      </LoadState>

      {/* Structured Session Ratings & Clinical Observations */}
      {session.data && (
        <SessionObservationsOverview
          notes={
            (state.user?.role === 'parent'
              ? publicNotes.data
              : ((session.data.notes ?? {}) as Record<string, unknown>)) ?? {}
          }
          isParent={state.user?.role === 'parent'}
        />
      )}

      {/* Published Notes for Parents */}
      {state.user?.role === 'parent' && (
        <>
          <SectionHeading>Published Session Notes</SectionHeading>
          <LoadState loading={publicNotes.loading} error={publicNotes.error} retry={() => void publicNotes.reload()}>
            <Panel>
              {(['homework', 'what_worked', 'observations', 'notes'] as const).map((field) => {
                const val = publicNotes.data?.[field];
                return val && typeof val === 'string' ? (
                  <Labeled key={field} label={field.replace(/_/g, ' ')} value={val} />
                ) : null;
              })}
              {!['homework', 'what_worked', 'observations', 'notes'].some(
                (k) => !!publicNotes.data?.[k]
              ) && <Text style={styles.emptyNote}>No notes have been published for this session yet.</Text>}
            </Panel>
          </LoadState>
        </>
      )}

      {/* Clinician Action Panels */}
      {session.data && (
        <SessionEditPanel session={session.data} role={state.user?.role ?? ''} onSaved={session.reload} />
      )}
      {session.data && (
        <SessionActions session={session.data} role={state.user?.role ?? ''} onSaved={session.reload} />
      )}
      {session.data && ['therapist', 'lead_therapist', 'center_head'].includes(state.user?.role ?? '') && (
        <SessionNotesEditor
          sessionId={id}
          revision={session.data.updated_at}
          publishedInitially={session.data.notes_published === true}
          onSaved={session.reload}
        />
      )}

      {/* Parent Feedback Section */}
      <SectionHeading>Family Experience & Feedback</SectionHeading>
      <LoadState loading={feedback.loading} error={feedback.error} retry={() => void feedback.reload()}>
        {existing ? (
          <Panel>
            <View style={styles.feedbackHeader}>
              <Tag tone="teal" size="compact">
                Feedback Recorded
              </Tag>
              <Text style={styles.ratingNumber}>{existing.rating || 0} / 5 Stars</Text>
            </View>
            <View style={styles.starDisplayRow}>
              {Array.from({ length: 5 }).map((_, i) => (
                <Icon
                  key={i}
                  name="heart"
                  size={16}
                  color={i < (existing.rating || 0) ? color.teal : color.dividerStrong}
                />
              ))}
            </View>
            <Labeled label="Parent comment" value={existing.comment || 'No written comment'} />
            {existing.therapist_reply && (
              <Labeled label="Therapist response" value={existing.therapist_reply} icon="chat" />
            )}
          </Panel>
        ) : (
          <Empty title="No feedback recorded for this session" icon="info" />
        )}

        {canSubmit && (
          <Panel style={{ marginTop: space.md }}>
            <SectionHeading>{existing ? 'Update Your Feedback' : 'Submit Session Feedback'}</SectionHeading>
            <Text style={styles.instructionText}>How satisfied were you with this therapy session?</Text>

            {/* Interactive Rating Chips */}
            <View style={styles.ratingRow}>
              {([1, 2, 3, 4, 5] as const).map((n) => {
                const isSelected = n === rating;
                return (
                  <Pressable
                    key={n}
                    onPress={() => setRating(n)}
                    accessibilityRole="button"
                    accessibilityLabel={`${n} star rating`}
                    style={[styles.ratingChip, isSelected && styles.ratingChipActive]}
                  >
                    <Icon
                      name="heart"
                      size={16}
                      color={isSelected ? color.primary : color.inkMuted}
                    />
                    <Text
                      style={[styles.ratingChipText, isSelected && styles.ratingChipTextActive]}
                    >
                      {n}
                    </Text>
                  </Pressable>
                );
              })}
            </View>

            <Input
              label="Feedback comment"
              placeholder="Share your experience or observations..."
              value={comment}
              onChange={setComment}
              multiline
            />
            <InlineError message={error} />
            <Action
              label={existing ? 'Save edited feedback' : 'Submit session feedback'}
              busy={busy}
              icon="check"
              onPress={() =>
                Alert.alert('Confirm Feedback', 'Share this session review with your care team?', [
                  { text: 'Cancel', style: 'cancel' },
                  { text: 'Submit', onPress: () => void submit() },
                ])
              }
            />
          </Panel>
        )}
      </LoadState>
    </Screen>
  );
}

function SessionObservationsOverview({
  notes,
  isParent,
}: {
  notes?: Record<string, unknown>;
  isParent: boolean;
}) {
  if (!notes || Object.keys(notes).length === 0) return null;

  const mood = typeof notes.mood === 'string' ? notes.mood : null;
  const activities = Array.isArray(notes.activities) ? (notes.activities as string[]) : [];
  const followUp = notes.follow_up_required === true;

  const scores = [
    { label: 'Attention', val: typeof notes.attention_score === 'number' ? notes.attention_score : null },
    { label: 'Communication', val: typeof notes.communication_score === 'number' ? notes.communication_score : null },
    { label: 'Motor Skills', val: typeof notes.motor_score === 'number' ? notes.motor_score : null },
    { label: 'Behavior', val: typeof notes.behavior_score === 'number' ? notes.behavior_score : null },
  ];
  const hasScores = scores.some((s) => s.val !== null);

  const hasAnyContent =
    mood ||
    hasScores ||
    activities.length > 0 ||
    notes.observations ||
    notes.tantrums_observed ||
    notes.resolution_notes ||
    notes.what_worked ||
    notes.homework;

  if (!hasAnyContent) return null;

  return (
    <>
      <SectionHeading>Session Observations & Clinical Progress</SectionHeading>
      <Panel>
        {/* Mood & Follow-up Row */}
        <View style={obsStyles.topRow}>
          {mood ? (
            <Tag tone="teal" size="compact">
              Mood: {mood}
            </Tag>
          ) : (
            <View />
          )}
          {followUp && !isParent ? (
            <Tag tone="amber" size="compact">
              Follow-up Required
            </Tag>
          ) : null}
        </View>

        {/* 4-Domain Scores */}
        {hasScores ? (
          <View style={obsStyles.scoreRow}>
            {scores.map(
              (s) =>
                s.val !== null && (
                  <View key={s.label} style={obsStyles.scoreTile}>
                    <Text style={obsStyles.scoreTileLabel}>{s.label}</Text>
                    <Text style={obsStyles.scoreTileVal}>{s.val}</Text>
                    <Text style={obsStyles.scoreTileMax}>/ 10</Text>
                  </View>
                )
            )}
          </View>
        ) : null}

        {/* Activities Performed */}
        {activities.length > 0 ? (
          <View style={{ marginTop: space.sm }}>
            <Text style={obsStyles.fieldLabel}>Activities Performed</Text>
            <View style={obsStyles.activityPillContainer}>
              {activities.map((act, i) => (
                <View key={i} style={obsStyles.activityPill}>
                  <Text style={obsStyles.activityPillText}>{act}</Text>
                </View>
              ))}
            </View>
          </View>
        ) : null}

        {/* General Observations */}
        {typeof notes.observations === 'string' && notes.observations.trim() ? (
          <Labeled label="General observations" value={notes.observations} icon="activity" />
        ) : null}

        {/* Tantrums & Dysregulation */}
        {!isParent && typeof notes.tantrums_observed === 'string' && notes.tantrums_observed.trim() ? (
          <Labeled label="Observed tantrums & dysregulation" value={notes.tantrums_observed} icon="alert-circle" />
        ) : null}

        {/* Resolution Notes */}
        {!isParent && typeof notes.resolution_notes === 'string' && notes.resolution_notes.trim() ? (
          <Labeled label="Resolution & de-escalation notes" value={notes.resolution_notes} icon="check-circle" />
        ) : null}

        {/* What Worked */}
        {typeof notes.what_worked === 'string' && notes.what_worked.trim() ? (
          <Labeled label="What worked (strengths)" value={notes.what_worked} icon="check" />
        ) : null}

        {/* Homework */}
        {typeof notes.homework === 'string' && notes.homework.trim() ? (
          <Labeled label="Homework & home reinforcement" value={notes.homework} icon="file-text" />
        ) : null}

        {/* Private Clinical Progress Log */}
        {!isParent && typeof notes.progress_log === 'string' && notes.progress_log.trim() ? (
          <Labeled label="Private progress log (internal)" value={notes.progress_log} icon="lock" />
        ) : null}
      </Panel>
    </>
  );
}

const obsStyles = StyleSheet.create({
  topRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.sm,
  },
  scoreRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.md,
  },
  scoreTile: {
    flex: 1,
    minWidth: 65,
    backgroundColor: color.surfaceMuted,
    borderRadius: round.md,
    paddingVertical: space.sm,
    paddingHorizontal: space.xs,
    alignItems: 'center',
    borderWidth: 1,
    borderColor: color.border,
  },
  scoreTileLabel: {
    fontSize: typography.size.tiny,
    color: color.inkSecondary,
    marginBottom: 2,
  },
  scoreTileVal: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.heavy,
    color: color.primary,
  },
  scoreTileMax: {
    fontSize: 9,
    color: color.inkMuted,
  },
  fieldLabel: {
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.bold,
    color: color.inkSecondary,
    marginBottom: space.xs,
    textTransform: 'uppercase',
  },
  activityPillContainer: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.sm,
  },
  activityPill: {
    backgroundColor: color.primaryPale,
    borderRadius: round.full,
    paddingHorizontal: space.sm,
    paddingVertical: 4,
  },
  activityPillText: {
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.medium,
    color: color.primary,
  },
});

const styles = StyleSheet.create({
  headerRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.sm,
    marginBottom: space.xs,
  },
  sessionTitle: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
    textTransform: 'capitalize',
    flex: 1,
  },
  emptyNote: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    fontStyle: 'italic',
  },
  feedbackHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.xs,
  },
  ratingNumber: {
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  starDisplayRow: {
    flexDirection: 'row',
    gap: 4,
    marginVertical: space.sm,
  },
  instructionText: {
    fontSize: typography.size.body,
    color: color.inkSecondary,
    marginBottom: space.sm,
  },
  ratingRow: {
    flexDirection: 'row',
    gap: space.sm,
    marginBottom: space.md,
  },
  ratingChip: {
    flex: 1,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 4,
    paddingVertical: 10,
    borderRadius: round.md,
    backgroundColor: color.bgSubtle,
    borderWidth: 1,
    borderColor: color.border,
  },
  ratingChipActive: {
    backgroundColor: color.primaryPale,
    borderColor: color.primary,
  },
  ratingChipText: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.medium,
    color: color.inkSecondary,
  },
  ratingChipTextActive: {
    color: color.primary,
    fontWeight: typography.weight.bold,
  },
});
