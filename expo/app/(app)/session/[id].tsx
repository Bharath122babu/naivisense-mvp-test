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
import {
  Action,
  AppHeader,
  Empty,
  InlineError,
  Input,
  Labeled,
  LoadState,
  Panel,
  Screen,
  SectionHeading,
  Tag,
  type Tone,
} from '../../../src/components/Ui';
import { Icon } from '../../../src/components/Icons';
import { color, round, space, typography } from '../../../src/theme/tokens';

const allowMissing = <T,>(fn: () => Promise<T>): Promise<T | null> =>
  fn().catch((e) => {
    if (e instanceof ApiError && e.status === 404) return null;
    throw e;
  });

export default function SessionDetail() {
  const { id: param } = useLocalSearchParams<{ id: string }>();
  const id = String(param || '');
  const router = useRouter();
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
        onBack={() => router.back()}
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
          </Panel>
        )}
      </LoadState>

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
