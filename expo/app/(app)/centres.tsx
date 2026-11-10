import React, {useState} from 'react';
import {Alert, Text} from 'react-native';
import {useAuth} from '../../src/auth/AuthProvider';
import {asMessage} from '../../src/api/client';
import {workflows} from '../../src/api/workflowRuntime';
import type {CentreStatusAction} from '../../src/api/workflows';
import {data} from '../../src/data/repositories';
import {recordId} from '../../src/data/domain';
import {useRemote} from '../../src/hooks/useRemote';
import {Action, Empty, Heading, InlineError, Input, Labeled, LoadState, Panel, Screen, SectionHeading, Tag, styles} from '../../src/components/Ui';

type Row=Record<string,unknown>;
function CentreCard({row,reload}:{row:Row;reload:()=>Promise<void>}){
  const [reason,setReason]=useState('');const [error,setError]=useState<string|null>(null);const [busy,setBusy]=useState(false);
  const status=String(row.status??'');
  const actions:CentreStatusAction[]=status==='pending'?['approve','reject']:status==='active'?['suspend']:status==='suspended'?['reactivate']:[];
  async function transition(action:CentreStatusAction){
    setBusy(true);setError(null);
    try{await workflows.transitionCentre(recordId(row),action,reason);setReason('');await reload();Alert.alert('Updated',`Centre ${action} request completed.`);}
    catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  return <Panel><Tag tone={status==='active'?'green':status==='suspended'?'red':'amber'}>{status||'Unknown'}</Tag>
    <Text style={[styles.sectionTitle,{marginVertical:12}]}>{String(row.center_name??'Centre')}</Text>
    <Labeled label="Centre head" value={String(row.head_name??'')}/>
    <Labeled label="City" value={String(row.city??'')}/>
    <Labeled label="Registration" value={String(row.registration_number??'')}/>
    <Labeled label="Contact" value={String(row.email??'')}/>
    {row.status_reason?<Labeled label="Existing status reason" value={String(row.status_reason)}/>:null}
    {actions.some(a=>a==='reject'||a==='suspend')&&<Input label="Required reason for rejection or suspension (5–1000 chars)"
      value={reason} onChange={setReason} multiline/>}
    <InlineError message={error}/>
    {actions.map(action=><Action key={action} label={`${action.charAt(0).toUpperCase()+action.slice(1)} centre`}
      danger={action==='reject'||action==='suspend'} busy={busy}
      disabled={(action==='reject'||action==='suspend')&&reason.trim().length<5}
      onPress={()=>Alert.alert(`Confirm ${action}`,action==='suspend'
        ? 'Suspending this centre revokes active refresh sessions for affected accounts. Continue?'
        :`Apply ${action} to ${String(row.center_name??'this centre')}?`,[
        {text:'Cancel',style:'cancel'},{text:'Confirm',style:action==='suspend'||action==='reject'?'destructive':'default',onPress:()=>void transition(action)},
      ])}/>)}
  </Panel>;
}
export default function Centres(){
  const {state}=useAuth();
  const list=useRemote(()=>state.user?.role==='platform_admin'?data.centre.approvals():Promise.resolve([]),[state.user?._id]);
  return <Screen><Heading title="Platform centres" eyebrow="Administration" description="Approvals and suspensions are performed by the platform backend. Suspending a centre terminates refresh sessions."/>
    {state.user?.role!=='platform_admin'?<Empty title="Administrator access required"/>:<>
      <SectionHeading>Centre registry</SectionHeading>
      <LoadState loading={list.loading} error={list.error} retry={()=>void list.reload()}>
        {(list.data??[]).length?(list.data??[]).map(row=><CentreCard key={recordId(row)} row={row} reload={list.reload}/>) :
          <Empty title="No centre records"/>}
      </LoadState>
    </>}
  </Screen>;
}
