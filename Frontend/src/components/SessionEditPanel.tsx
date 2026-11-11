import React, {useEffect, useState} from 'react';
import {Alert, Text} from 'react-native';
import {asMessage} from '../api/client';
import {workflows} from '../api/workflowRuntime';
import type {Session} from '../data/domain';
import {Action, InlineError, Input, Panel, SectionHeading, styles} from './Ui';

/** Schedule edits retain server optimistic concurrency and centre-local time checks. */
export function SessionEditPanel({session, role, onSaved}: {session:Session;role:string;onSaved:()=>Promise<void>}){
  const canEdit=(role==='therapist'||role==='center_head')&&session.status==='scheduled';
  const [local,setLocal]=useState((session.center_scheduled_at??'').slice(0,16));
  const [duration,setDuration]=useState(String(session.duration_min??45));
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState<string|null>(null);
  useEffect(() => {
    setLocal((session.center_scheduled_at??'').slice(0,16));
    setDuration(String(session.duration_min??45));
    setError(null);
  }, [session._id, session.updated_at, session.center_scheduled_at, session.duration_min]);
  if (!canEdit) return null;
  async function update(){
    setBusy(true);setError(null);
    try{await workflows.updateSession(session._id,session.updated_at??'',local,Number(duration));
      await onSaved();Alert.alert('Updated','The backend recorded the new appointment schedule.');}
    catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  async function cancel(){
    setBusy(true);setError(null);
    try{await workflows.cancelSession(session._id,session.updated_at??'');await onSaved();
      Alert.alert('Cancelled','The session was cancelled and the centre will notify relevant users.');}
    catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  return <><SectionHeading>Edit scheduled appointment</SectionHeading><Panel>
    <Text style={styles.body}>Uses the centre timezone; the server checks clinician availability and prevents stale or conflicting updates.</Text>
    <Input label="Centre-local date and time" value={local} onChange={setLocal} placeholder="YYYY-MM-DDTHH:MM"/>
    <Input label="Duration in minutes" value={duration} onChange={setDuration} keyboardType="number-pad"/>
    <InlineError message={error}/>
    <Action label="Save rescheduled session" busy={busy} disabled={!session.updated_at} onPress={()=>Alert.alert('Confirm schedule',
      'Update this appointment? Conflicts and availability are validated by the centre.',[
        {text:'Back',style:'cancel'},{text:'Update',onPress:()=>void update()},
      ])}/>
    <Action label="Cancel appointment" danger busy={busy} disabled={!session.updated_at} onPress={()=>Alert.alert('Confirm cancellation',
      'Cancel this scheduled appointment? This cannot be undone from this screen.',[
        {text:'Back',style:'cancel'},{text:'Cancel appointment',style:'destructive',onPress:()=>void cancel()},
      ])}/>
  </Panel></>;
}
