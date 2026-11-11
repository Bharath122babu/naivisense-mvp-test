import React, { useState } from 'react';
import { Alert, Text, View } from 'react-native';
import { asMessage } from '../api/client';
import { workflows } from '../api/workflowRuntime';
import { Action, InlineError, Input, Panel, SectionHeading, Tag, styles } from './Ui';
import type { Session } from '../data/domain';

export function SessionActions({session,role,onSaved}: {session:Session;role:string;onSaved:()=>Promise<void>}) {
  const [reason,setReason]=useState('');
  const [newTime,setNewTime]=useState('');
  const [kind,setKind]=useState<'cancel'|'reschedule'>('reschedule');
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState<string|null>(null);
  const [success,setSuccess]=useState<string|null>(null);
  const parent=role==='parent';
  const staff=['therapist','lead_therapist','center_head'].includes(role);
  const canChange=parent && session.status==='scheduled';
  const canOutcome=staff && ['scheduled','completed','no_show'].includes(session.status??'');
  if (!canChange && !canOutcome) return null;
  const save = async (action:'parent'|'completed'|'no_show')=>{
    setBusy(true);setError(null);setSuccess(null);
    try {
      if (action==='parent') await workflows.requestChange(session._id,kind,reason,newTime);
      else await workflows.outcome(session._id,action,reason,session.updated_at??'');
      setReason('');setNewTime('');setSuccess(action==='parent'?'Request sent for centre review.':'Session outcome recorded.');
      await onSaved();
    } catch(e){setError(asMessage(e));}finally{setBusy(false);}
  };
  return <>
    {canChange&&<><SectionHeading>Request appointment change</SectionHeading>
      <Panel><Text style={styles.body}>Requests do not automatically change the appointment. The centre must accept or decline them.</Text>
        <View style={{flexDirection:'row',gap:8,marginVertical:12}}>
          <View style={{flex:1}}><Action label="Reschedule" compact secondary={kind!=='reschedule'} onPress={()=>setKind('reschedule')}/></View>
          <View style={{flex:1}}><Action label="Cancel" compact secondary={kind!=='cancel'} onPress={()=>setKind('cancel')}/></View>
        </View>
        {kind==='reschedule'&&<Input label="Requested new date/time in your centre's local time" value={newTime} onChange={setNewTime}
          placeholder="2026-11-12T15:00" hint="YYYY-MM-DDTHH:MM; validated by the centre's timezone rules."/>}
        <Input label="Reason" value={reason} onChange={setReason} multiline/>
        <InlineError message={error}/>{success&&<Tag tone="green">{success}</Tag>}
        <Action label={`Request ${kind}`} busy={busy} disabled={!reason.trim()||(kind==='reschedule'&&!newTime.trim())}
          onPress={()=>Alert.alert('Confirm request','Send this request to the centre for review?',[
            {text:'Back',style:'cancel'},{text:'Send request',onPress:()=>void save('parent')},
          ])}/>
      </Panel></>}
    {canOutcome&&<><SectionHeading>Session outcome</SectionHeading><Panel>
      <Text style={styles.body}>Only authorized staff can record a completed or missed session. The server checks whether the appointment has ended and requires the current revision.</Text>
      <Input label="Outcome reason (required)" value={reason} onChange={setReason} multiline/>
      <InlineError message={error}/>{success&&<Tag tone="green">{success}</Tag>}
      <Action label="Mark as completed" busy={busy} disabled={!reason.trim() || !session.updated_at}
        onPress={()=>Alert.alert('Confirm outcome','This will record the session as completed and may generate follow-up bookings.',[
          {text:'Cancel',style:'cancel'},{text:'Complete',onPress:()=>void save('completed')},
        ])}/>
      <Action label="Mark as no-show" danger busy={busy} disabled={!reason.trim()||!session.updated_at}
        onPress={()=>Alert.alert('Confirm absence','Record a no-show and update attendance?',[
          {text:'Cancel',style:'cancel'},{text:'Record no-show',style:'destructive',onPress:()=>void save('no_show')},
        ])}/>
    </Panel></>}
  </>;
}
