import React, { useEffect, useState } from 'react';
import { Alert, Switch, Text, View } from 'react-native';
import { asMessage } from '../api/client';
import { workflows } from '../api/workflowRuntime';
import type { SessionNoteFields } from '../api/workflows';
import { useRemote } from '../hooks/useRemote';
import { Action, InlineError, Input, LoadState, Panel, SectionHeading, Tag, styles } from './Ui';

/** Clinical notes are never stored locally or uploaded for processing outside the existing backend. */
export function SessionNotesEditor({ sessionId, revision, publishedInitially = false, onSaved }: {
  sessionId: string; revision?: string; publishedInitially?: boolean; onSaved: () => Promise<void>;
}) {
  const draft = useRemote(() => workflows.getDraft(sessionId), [sessionId]);
  const published = useRemote(() => workflows.getNotes(sessionId), [sessionId]);
  const [initialised, setInitialised] = useState(false);
  useEffect(() => { setInitialised(false); setNotes({ publish_to_parent:false }); setScores({});
    setError(null); setSuccess(null); }, [sessionId]);
  const [notes, setNotes] = useState<SessionNoteFields>({ publish_to_parent: false });
  const [scores, setScores] = useState<Record<string,string>>({});
  const [busy,setBusy] = useState(false);
  const [error,setError] = useState<string|null>(null);
  const [success,setSuccess] = useState<string|null>(null);
  const version = draft.data?.draft_version;
  useEffect(() => {
    if (draft.loading || published.loading || !draft.data || !published.data || initialised) return;
    const loaded = draft.data.data ?? published.data.data;
    const form: SessionNoteFields = loaded ?? { publish_to_parent: false };
    setNotes({ ...form, publish_to_parent: typeof form.publish_to_parent === 'boolean' ? form.publish_to_parent : publishedInitially });
    setScores(Object.fromEntries(['attention_score','communication_score','motor_score','behavior_score'].map(k =>
      [k, form[k as keyof SessionNoteFields] === null || form[k as keyof SessionNoteFields] === undefined ? '' : String(form[k as keyof SessionNoteFields])])));
    setInitialised(true);
  }, [draft.data,published.data,draft.loading,published.loading,initialised,publishedInitially]);
  const update = (key:keyof SessionNoteFields, value: string|boolean) => setNotes(s=>({...s,[key]:value}));
  const collect = ():SessionNoteFields => {
    const changed = {...notes};
    for (const key of ['attention_score','communication_score','motor_score','behavior_score'] as const) {
      const value = scores[key]?.trim() ?? '';
      changed[key] = value === '' ? null : Number(value);
    }
    return changed;
  };
  async function saveDraft() {
    if (!version) {setError('Draft version is missing. Reload first.');return;}
    setBusy(true);setError(null);setSuccess(null);
    try {
      await workflows.saveDraft(sessionId,collect(),version);
      await draft.reload();setSuccess('Encrypted draft saved to the centre server.');
    } catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  async function publish() {
    if (!revision || !version) {setError('Session or draft revision is missing. Reload the appointment.');return;}
    setBusy(true);setError(null);setSuccess(null);
    try {
      if (published.data?.data) await workflows.editNotes(sessionId,collect(),revision,version);
      else await workflows.submitNotes(sessionId,collect(),revision,version);
      await Promise.all([draft.reload(),published.reload(),onSaved()]);
      setSuccess(notes.publish_to_parent ? 'Notes saved and made available to the family.' : 'Notes saved for clinical staff only.');
    } catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  return <>
    <SectionHeading>Clinical session documentation</SectionHeading>
    <LoadState loading={draft.loading || published.loading} error={draft.error ?? published.error} retry={()=>{void Promise.all([draft.reload(),published.reload()]);}}>
      <Panel>
        <Tag tone="amber">Professional clinical record</Tag>
        <Text style={[styles.body,{marginVertical:10}]}>Drafts are encrypted on the server and visible only to their author. Publishing is a separate action and may mark a session completed.</Text>
        {published.data?.data ? <Tag tone="green">Clinical notes already submitted</Tag> : <Tag>Not yet submitted</Tag>}
        <Input label="General observations" value={notes.observations ?? ''} onChange={v=>update('observations',v)} multiline/>
        <Input label="Activities (one per line)" value={(notes.activities??[]).join('\n')} onChange={v=>setNotes(s=>({...s,activities:v.split('\n').map(x=>x.trim()).filter(Boolean)}))} multiline/>
        <Input label="What worked" value={notes.what_worked ?? ''} onChange={v=>update('what_worked',v)} multiline/>
        <Input label="What did not work" value={notes.what_didnt_work ?? ''} onChange={v=>update('what_didnt_work',v)} multiline/>
        <Input label="Homework / family guidance" value={notes.homework ?? ''} onChange={v=>update('homework',v)} multiline/>
        <Input label="Progress details" value={notes.progress_log ?? ''} onChange={v=>update('progress_log',v)} multiline/>
        <Input label="Clinical notes" value={notes.notes ?? ''} onChange={v=>update('notes',v)} multiline/>
        <Input label="Mood" value={notes.mood ?? ''} onChange={v=>update('mood',v)}/>
        {(['attention_score','communication_score','motor_score','behavior_score'] as const).map(key=>
          <Input key={key} label={`${key.replace(/_/g,' ')} (0–10)`} value={scores[key] ?? ''} onChange={v=>setScores(s=>({...s,[key]:v}))}
            keyboardType="number-pad" hint="Optional. Whole number from 0 to 10."/>
        )}
        <View style={{flexDirection:'row',alignItems:'center',justifyContent:'space-between',marginBottom:15}}>
          <View style={{flex:1,paddingRight:14}}><Text style={styles.rowTitle}>Follow-up required</Text>
            <Text style={styles.small}>Ask the clinical team to review next steps.</Text></View>
          <Switch accessibilityLabel="Follow-up required" value={notes.follow_up_required===true} onValueChange={(v:boolean)=>update('follow_up_required',v)}/>
        </View>
        <View style={{flexDirection:'row',alignItems:'center',justifyContent:'space-between',marginBottom:18}}>
          <View style={{flex:1,paddingRight:14}}><Text style={styles.rowTitle}>Publish notes to family</Text>
            <Text style={styles.small}>Off keeps documentation available only to authorized clinicians.</Text></View>
          <Switch accessibilityLabel="Publish clinical notes to parent" value={notes.publish_to_parent===true} onValueChange={(v:boolean)=>update('publish_to_parent',v)}/>
        </View>
        <InlineError message={error}/>
        {success ? <Text accessibilityRole="alert" style={{color:'#146b51',marginBottom:10}}>{success}</Text> : null}
        <Action label="Save private draft" secondary busy={busy} disabled={!initialised} onPress={()=>void saveDraft()}/>
        <Action label={published.data?.data ? 'Update clinical notes' : 'Submit clinical notes'} busy={busy} disabled={!initialised || !revision}
          onPress={()=>Alert.alert('Confirm clinical submission', notes.publish_to_parent
            ? 'Submit these clinical notes and share the published fields with the family?'
            : 'Submit these clinical notes privately? This may complete the session.', [
            {text:'Keep editing',style:'cancel'}, {text:'Submit notes',onPress:()=>void publish()},
          ])}/>
      </Panel>
    </LoadState>
  </>;
}
