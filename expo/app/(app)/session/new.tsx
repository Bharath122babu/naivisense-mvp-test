import React, { useMemo, useState } from 'react';
import { Alert, Pressable, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api } from '../../../src/api/session';
import { asMessage } from '../../../src/api/client';
import type { Child, Session } from '../../../src/data/domain';
import { data } from '../../../src/data/repositories';
import { recordId, prettyDate } from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
import { Action, Heading, InlineError, Input, LoadState, Panel, RecordRow, Screen, SectionHeading, Tag, styles } from '../../../src/components/Ui';
import { color } from '../../../src/theme/tokens';

const therapies = ['speech','ot','behavior','special_ed','physical','social_skills','sensory_integration','aba'] as const;
const choices = (roles: readonly string[], selected: string, onPick: (value: string) => void) =>
  <View style={{ flexDirection:'row', flexWrap:'wrap', marginBottom:14 }}>
    {roles.map(role=><Pressable key={role} onPress={()=>onPick(role)} accessibilityRole="button"
      accessibilityState={{selected:selected===role}} style={{borderRadius:9,margin:3,padding:10,backgroundColor:selected===role?color.primary:color.primaryPale}}>
      <Text style={{color:selected===role?'#FFF':color.primary,fontWeight:'700'}}>{role.replace(/_/g,' ')}</Text>
    </Pressable>)}
  </View>;

export default function NewSession() {
  const { state } = useAuth();const router = useRouter();
  const [childId,setChildId] = useState(''); const [type,setType] = useState<string>('speech');
  const [mode,setMode] = useState<'offline'|'online'>('offline'); const [local,setLocal] = useState('');
  const [duration,setDuration] = useState('45'); const [location,setLocation] = useState('');
  const [therapistId,setTherapistId] = useState(''); const [busy,setBusy] = useState(false);
  const [error,setError] = useState<string|null>(null);
  const centreHead = state.user?.role==='center_head';
  const children=useRemote(() => data.children.list(), [state.user?._id]);
  const clinicians=useRemote(() => centreHead?data.users.therapists():Promise.resolve([]), [state.user?._id]);
  const context=useRemote(() => api.get<{timezone:string;center_now:string}>('/sessions/calendar-context'), [state.user?._id]);
  const filtered=useMemo(()=> (clinicians.data??[]).filter(staff =>
    (Array.isArray(staff.children)?staff.children:[]).some((x:unknown)=>{
      if (!x || typeof x!=='object') return false;
      const row=x as Record<string,unknown>;
      return recordId(row)===childId && row.therapy_type===type;
    })),[clinicians.data,childId,type]);
  const canWrite=state.user?.role==='center_head'||state.user?.role==='therapist';
  const stamp=/^\d{4}-\d\d-\d\dT\d\d:\d\d$/.test(local);
  async function create() {
    if (!canWrite) {setError('Only a centre head or therapist may schedule sessions.');return;}
    if (!childId||!stamp||!Number.isInteger(Number(duration))||Number(duration)<15||Number(duration)>240||
      (centreHead&&!therapistId)||(!centreHead&&!state.user?._id)) {
      setError('Select a child, assigned therapist, valid centre-local date/time and duration between 15–240 minutes.');return;
    }
    if (mode==='offline'&&location.length>2000){setError('Location exceeds 2,000 characters.');return;}
    setBusy(true);setError(null);
    try {
      const payload={child_id:childId,therapist_id:centreHead?therapistId:recordId(state.user),type,mode,
        duration_min:Number(duration),scheduled_local:local,...(mode==='offline'&&location.trim()?{offline_location:location.trim()}:{})};
      const created=await api.post<Session>('/sessions',payload);
      router.replace({pathname:'/(app)/session/[id]',params:{id:created._id}});
    } catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  return <Screen><Heading title="Schedule session" eyebrow="Centre appointment" description="Bookings are checked against care assignments, availability, time-zone rules and conflicts by the backend."/>
    {!canWrite&&<Panel><Text style={styles.body}>This role cannot schedule sessions.</Text></Panel>}
    {canWrite&&<>
      <SectionHeading>1. Choose child</SectionHeading>
      <LoadState loading={children.loading} error={children.error} retry={()=>void children.reload()}>
        {(children.data??[]).map(child=><Panel key={child._id} style={{paddingVertical:3}}>
          <RecordRow title={child.name} right={childId===child._id?'Selected':undefined} onPress={()=>{setChildId(child._id);setTherapistId('');}}/>
        </Panel>)}
      </LoadState>
      <SectionHeading>2. Therapy type</SectionHeading>{choices(therapies,type,(value)=>{setType(value);setTherapistId('');})}
      {centreHead&&<>
        <SectionHeading>3. Assigned therapist</SectionHeading>
        <LoadState loading={clinicians.loading} error={clinicians.error} retry={()=>void clinicians.reload()}>
          {filtered.map(person=><Panel key={recordId(person)} style={{paddingVertical:3}}>
            <RecordRow title={String(person.name||'Assigned therapist')} right={therapistId===recordId(person)?'Selected':undefined}
              onPress={()=>setTherapistId(recordId(person))}/></Panel>)}
          {!filtered.length&&<Text style={styles.body}>Choose a child and therapy type with a currently assigned clinician.</Text>}
        </LoadState>
      </>}
      <SectionHeading>{centreHead?'4':'3'}. Appointment time</SectionHeading>
      <LoadState loading={context.loading} error={context.error} retry={()=>void context.reload()}>
        <Panel><Tag>Centre time zone</Tag><Text style={styles.sectionTitle}>{context.data?.timezone || 'Unknown'}</Text>
          <Text style={styles.small}>Server centre time: {context.data?.center_now || 'Unknown'}</Text></Panel>
      </LoadState>
      <Input label="Centre-local date and time" value={local} onChange={setLocal} placeholder="2026-11-10T14:30"
        hint="Format YYYY-MM-DDTHH:MM. The backend checks daylight-saving ambiguity and overlapping sessions."/>
      <Input label="Duration (minutes)" value={duration} onChange={setDuration} keyboardType="number-pad"/>
      <SectionHeading>{centreHead?'5':'4'}. Delivery mode</SectionHeading>{choices(['offline','online'],mode,v=>setMode(v as 'offline'|'online'))}
      {mode==='offline'&&<Input label="Location / room" value={location} onChange={setLocation} hint="Optional; maximum 2,000 characters."/>}
      {mode==='online'&&<Panel><Text style={styles.body}>Online bookings are created by NaiviSense. Google Meet availability and event sync are processed separately by the backend.</Text></Panel>}
      <InlineError message={error}/>
      <Action label="Create booking" busy={busy} disabled={!context.data||!childId||!stamp||(centreHead&&!therapistId)}
        onPress={()=>Alert.alert('Confirm appointment',`Book ${type.replace(/_/g,' ')} for ${local} (${context.data?.timezone})?`,[
          {text:'Cancel',style:'cancel'},{text:'Book',onPress:()=>void create()}])}/>
    </>}
  </Screen>;
}
