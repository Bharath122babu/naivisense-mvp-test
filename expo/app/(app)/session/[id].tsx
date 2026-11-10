import React, { useEffect, useState } from 'react';
import { Alert, Text } from 'react-native';
import { useLocalSearchParams } from 'expo-router';
import { SessionNotesEditor } from '../../../src/components/SessionNotesEditor';
import { SessionActions } from '../../../src/components/SessionActions';
import { SessionEditPanel } from '../../../src/components/SessionEditPanel';
import { useAuth } from '../../../src/auth/AuthProvider';
import { ApiError, asMessage } from '../../../src/api/client';
import { data } from '../../../src/data/repositories';
import type { Session, SessionFeedback } from '../../../src/data/domain';
import { personName, sessionCentreDate } from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
import { Action, Empty, Heading, InlineError, Input, Labeled, LoadState, Panel, Screen, SectionHeading, Tag, styles } from '../../../src/components/Ui';

const allowMissing = <T,>(fn: () => Promise<T>): Promise<T|null> => fn().catch(e => { if (e instanceof ApiError && e.status===404) return null; throw e; });
export default function SessionDetail() {
  const { id: param } = useLocalSearchParams<{ id: string }>(); const id = String(param || '');
  const { state } = useAuth(); const session = useRemote<Session>(() => data.sessions.one(id), [id]);
  const feedback = useRemote(() => allowMissing<SessionFeedback>(() => data.sessions.feedback(id)), [id]);
  const [rating, setRating] = useState(5); const [comment, setComment] = useState('');
  const [busy, setBusy] = useState(false); const [error, setError] = useState<string|null>(null);
  useEffect(() => { setRating(5); setComment(''); setError(null); }, [id]);
  const canSubmit = state.user?.role === 'parent' && session.data?.status === 'completed';
  const existing = feedback.data;
  useEffect(() => { if (existing) { setRating(existing.rating ?? 5); setComment(existing.comment ?? ''); } }, [existing?._id, existing?.updated_at]);
  const publicNotes = useRemote<Record<string,unknown>>(() => state.user?.role === 'parent' ? data.sessions.notes(id) : Promise.resolve({} as Record<string,unknown>), [id, state.user?.role]);
  async function submit() {
    if (comment.length > 2000) { setError('Feedback must be at most 2,000 characters.'); return; }
    setBusy(true); setError(null);
    try {
      if (existing) {
        if (!existing.updated_at) throw new Error('Cannot safely edit feedback without its server revision. Reload the screen.');
        await data.sessions.updateFeedback(id, rating, comment.trim(), existing.updated_at);
      } else await data.sessions.submitFeedback(id, rating, comment.trim());
      await feedback.reload(); setComment('');
      Alert.alert('Submitted', 'Your feedback has been saved by the centre.');
    } catch(e) { setError(asMessage(e)); }
    finally { setBusy(false); }
  }
  return <Screen><Heading eyebrow="Appointment record" title="Session details" description="Session attendance and family feedback"/>
    <LoadState loading={session.loading} error={session.error} retry={() => void session.reload()}>
      {session.data && <Panel>
        <Tag>{session.data.status || 'Unknown status'}</Tag>
        <Text style={[styles.sectionTitle, { marginVertical: 11 }]}>{session.data.therapy_type || session.data.session_type || session.data.type || 'Therapy session'}</Text>
        <Labeled label="When" value={sessionCentreDate(session.data)}/>
        <Labeled label="Therapist" value={personName(session.data.therapist_id) || (typeof session.data.therapist_id === 'string' ? 'Assigned therapist' : 'Not assigned')}/>
        <Labeled label="Attendance" value={session.data.attendance || 'Not yet recorded'}/>
      </Panel>}
    </LoadState>
    {state.user?.role === 'parent' && <><SectionHeading>Published session notes</SectionHeading>
      <LoadState loading={publicNotes.loading} error={publicNotes.error} retry={()=>void publicNotes.reload()}>
        <Panel>
          {(['homework','what_worked','observations','notes'] as const).map(field=> {
            const val = publicNotes.data?.[field];
            return val && typeof val === 'string' ? <Labeled key={field} label={field.replace(/_/g,' ')} value={val}/> : null;
          })}
          {!['homework','what_worked','observations','notes'].some(k=>!!publicNotes.data?.[k]) &&
            <Text style={styles.body}>No notes are published for this session.</Text>}
        </Panel>
      </LoadState>
    </>}
    {session.data && <SessionEditPanel session={session.data} role={state.user?.role??''} onSaved={session.reload}/>}
    {session.data && <SessionActions session={session.data} role={state.user?.role??''} onSaved={session.reload}/>}
    {session.data && ['therapist','lead_therapist','center_head'].includes(state.user?.role??'') &&
      <SessionNotesEditor sessionId={id} revision={session.data.updated_at} publishedInitially={session.data.notes_published===true} onSaved={session.reload}/>}
    <SectionHeading>Parent feedback</SectionHeading>
    <LoadState loading={feedback.loading} error={feedback.error} retry={() => void feedback.reload()}>
      {existing ? <Panel>
        <Tag tone="green">Review submitted</Tag>
        <Labeled label="Rating" value={`${existing.rating || 0} / 5`}/>
        <Labeled label="Your comment" value={existing.comment || 'No comment'}/>
        {existing.therapist_reply && <Labeled label="Therapist response" value={existing.therapist_reply}/>}
      </Panel> : <Empty title="No feedback recorded"/>}
      {canSubmit && <Panel>
        <SectionHeading>{existing ? 'Edit your feedback' : 'Submit feedback'}</SectionHeading>
        <Text style={[styles.body, { marginBottom: 9 }]}>Select a rating between 1 and 5.</Text>
        {([1,2,3,4,5] as const).map(n => <Text key={n} onPress={() => setRating(n)} accessibilityRole="button"
          style={{ color: n===rating?'#1873A8':'#66798D', fontWeight: n===rating ? '800':'400', paddingVertical:4 }}>
          {n === rating ? '●' : '○'} {n} star{n !== 1 ? 's' : ''}
        </Text>)}
        <Input label="Optional comment" value={comment} onChange={setComment} multiline/>
        <InlineError message={error}/><Action label={existing?'Save edited feedback':'Submit feedback'} busy={busy} onPress={() =>
          Alert.alert('Confirm feedback', 'Share this session review with your clinical team?', [
            { text:'Cancel', style:'cancel' }, { text:'Submit',onPress:()=>void submit() }])}/>
      </Panel>}
    </LoadState>
  </Screen>;
}
