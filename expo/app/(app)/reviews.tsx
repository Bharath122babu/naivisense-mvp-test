import React, {useState} from 'react';
import { Alert, Text } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { workflows } from '../../src/api/workflowRuntime';
import { data } from '../../src/data/repositories';
import { prettyDate, recordId, sessionCentreDate } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { ResourceList } from '../../src/components/ResourceList';
import { Action, Empty, Heading, InlineError, Input, LoadState, Panel, RecordRow, Screen, SectionHeading, Tag, styles } from '../../src/components/Ui';

type Item = Record<string, unknown>;
const field=(item:Item, key:string) => String(item[key] ?? '');
function FamilyReview({item,reload}:{item:Item;reload:()=>Promise<void>}) {
  const [reply,setReply]=useState(field(item,'reply'));
  const [error,setError]=useState<string|null>(null);
  const [busy,setBusy]=useState(false);
  const id=recordId(item);
  async function send() {
    setBusy(true);setError(null);
    try {await workflows.replyFeedback(id,reply);await reload();Alert.alert('Saved','The family can now see the clinician response.');}
    catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  return <Panel><Tag>{field(item,'child_name') || 'Family review'}</Tag>
    <Text style={[styles.sectionTitle,{marginVertical:8}]}>{field(item,'rating')} / 5 stars</Text>
    <Text style={styles.body}>{field(item,'comment') || 'No written feedback'}</Text>
    <Input label="Clinician response" value={reply} onChange={setReply} multiline/>
    <InlineError message={error}/>
    <Action label={item.reply?'Update reply':'Reply to family'} busy={busy} disabled={!reply.trim()||reply.length>2000}
      onPress={()=>Alert.alert('Send clinician response','This will be shown to the family.',[
        {text:'Cancel',style:'cancel'},{text:'Send',onPress:()=>void send()},
      ])}/>
  </Panel>;
}
function ChangeRequest({item,reload}:{item:Item;reload:()=>Promise<void>}) {
  const [resolution,setResolution]=useState('');const [busy,setBusy]=useState(false);const [error,setError]=useState<string|null>(null);
  const id=recordId(item);
  const pending=item.status==='pending';
  async function decide(status:'accepted'|'declined') {
    setBusy(true);setError(null);
    try {await workflows.decideChange(id,status,resolution);setResolution('');await reload();Alert.alert('Decision recorded',`The request was ${status}.`);}
    catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  return <Panel><Tag tone={pending?'amber':'blue'}>{field(item,'status') || 'Unknown'}</Tag>
    <Text style={[styles.sectionTitle,{marginVertical:9}]}>{field(item,'kind')==='reschedule'?'Reschedule request':'Cancellation request'}</Text>
    <Text style={styles.body}>{field(item,'reason')}</Text>
    {item.requested_at?<Text style={styles.small}>Requested: {prettyDate(field(item,'requested_at'))}</Text>:null}
    {pending&&<>
      <Input label="Required explanation for the family" value={resolution} onChange={setResolution} multiline/>
      <InlineError message={error}/>
      <Action label="Accept request" busy={busy} disabled={!resolution.trim()} onPress={()=>Alert.alert('Accept request',
        'This decision can change or cancel the actual appointment. Continue?',[
          {text:'Back',style:'cancel'}, {text:'Accept',onPress:()=>void decide('accepted')},
        ])}/>
      <Action label="Decline request" secondary busy={busy} disabled={!resolution.trim()} onPress={()=>Alert.alert('Decline request',
        'The existing appointment will remain unchanged.',[
          {text:'Back',style:'cancel'}, {text:'Decline',onPress:()=>void decide('declined')},
        ])}/>
    </>}
  </Panel>;
}
export default function Reviews() {
  const { state }=useAuth(); const router=useRouter();const parent=state.user?.role==='parent';
  const pending=useRemote(() => parent ? data.sessions.pendingFeedback() : Promise.resolve([]), [state.user?._id]);
  const family=useRemote(() => parent?Promise.resolve([]):data.sessions.feedbackList(),[state.user?._id]);
  const changes=useRemote(() => data.sessions.changes(),[state.user?._id]);
  return <Screen><Heading title="Session reviews" eyebrow="Care experience" description="Family-reported satisfaction is distinct from clinical progress. Decisions are recorded by the backend."/>
    {parent ? <><SectionHeading>Sessions awaiting your feedback</SectionHeading>
      <LoadState loading={pending.loading} error={pending.error} retry={()=>void pending.reload()}>
        {pending.data?.length ? pending.data.map(s=><Panel key={s._id} style={{paddingVertical:3}}>
          <RecordRow title={s.therapy_type||s.session_type||'Completed session'} description={sessionCentreDate(s)}
            onPress={()=>router.push({pathname:'/(app)/session/[id]',params:{id:s._id}})}/></Panel>) : <Empty title="No feedback due"/>}
      </LoadState>
      <SectionHeading>Appointment changes</SectionHeading>
      <LoadState loading={changes.loading} error={changes.error} retry={()=>void changes.reload()}>
        {(changes.data??[]).length ? changes.data!.map(row=><Panel key={recordId(row)}>
          <Tag>{String(row.status??'Unknown')}</Tag><Text style={styles.body}>{String(row.reason??'')}</Text>
        </Panel>) : <Empty title="No appointment change requests"/>}
      </LoadState>
    </> : <>
      <SectionHeading>Parent feedback</SectionHeading>
      <LoadState loading={family.loading} error={family.error} retry={()=>void family.reload()}>
        {(family.data??[]).length ? family.data!.map(item=><FamilyReview key={recordId(item)} item={item as unknown as Item} reload={family.reload}/>) :
          <Empty title="No family feedback"/>}
      </LoadState>
      <SectionHeading>Appointment change requests</SectionHeading>
      <LoadState loading={changes.loading} error={changes.error} retry={()=>void changes.reload()}>
        {(changes.data??[]).length ? changes.data!.map(item=><ChangeRequest key={recordId(item)} item={item} reload={changes.reload}/>) :
          <Empty title="No requests to review"/>}
      </LoadState>
      <ResourceList title="Open session follow-ups" loader={data.sessions.followups} titleKeys={['resolution','status','owner_id']}/>
    </>}
  </Screen>;
}
