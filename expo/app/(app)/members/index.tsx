import React, {useState} from 'react';
import {Alert, Pressable, Text, View} from 'react-native';
import {useRouter} from 'expo-router';
import {api} from '../../../src/api/session';
import {useAuth} from '../../../src/auth/AuthProvider';
import {asMessage} from '../../../src/api/client';
import {isUsableInvite, type MemberRole} from '../../../src/api/memberEnrollment';
import {recordId} from '../../../src/data/domain';
import {useRemote} from '../../../src/hooks/useRemote';
import {Action, Empty, Heading, InlineError, Labeled, LoadState, Panel, RecordRow, Screen, SectionHeading, Tag, styles} from '../../../src/components/Ui';
import {color} from '../../../src/theme/tokens';
const ROLES:MemberRole[]=['parent','therapist','lead_therapist','dietician','clinical_psychologist'];
type Row=Record<string,unknown>;
function MemberRow({row,role,refresh}:{row:Row;role:MemberRole;refresh:()=>Promise<void>}){
  const router=useRouter();const id=recordId(row);
  const [busy,setBusy]=useState(false);const [error,setError]=useState<string|null>(null);
  const [privateInvite,setPrivateInvite]=useState<string|null>(null);
  async function remove(){if(!id||busy)return;setBusy(true);setError(null);try{
    await api.delete(`/users/${encodeURIComponent(id)}`);await refresh();
  }catch(e){setError(asMessage(e));}finally{setBusy(false);}}
  async function resend(){if(!id||busy)return;setBusy(true);setError(null);try{
    const result=await api.post<{invite_url?:unknown}>(`/users/${encodeURIComponent(id)}/resend-invite`,undefined,{idempotent:false});
    if(!isUsableInvite(result.invite_url))throw new Error('The server did not return a safe HTTPS invitation URL. Do not retry without reviewing the account.');
    setPrivateInvite(result.invite_url);
  }catch(e){setError(asMessage(e));}finally{setBusy(false);}}
  return <Panel><RecordRow title={String(row.name??'Unnamed member')} description={`${role.replace(/_/g,' ')} · ${String(row.phone??'')}`}/>
    <Action secondary compact label="Edit member" disabled={!id} onPress={()=>router.push({pathname:'/(app)/members/new',params:{id,role}})}/>
    <Action secondary compact label="Resend private invitation" disabled={!id||busy} busy={busy} onPress={()=>Alert.alert('Reset member invitation?',
      'This revokes active sessions and generates a new one-time invitation. Only resend after verifying identity.',[
        {text:'Cancel',style:'cancel'},{text:'Reset and issue',style:'destructive',onPress:()=>void resend()},
      ])}/>
    <Action danger compact label="Deactivate member" disabled={!id||busy} onPress={()=>Alert.alert('Deactivate member?',
      `This revokes access for ${String(row.name??'the member')}. Scheduled clinical sessions may be cancelled. Continue only after confirming consequences.`,[
        {text:'Cancel',style:'cancel'},{text:'Deactivate',style:'destructive',onPress:()=>void remove()},
      ])}/>
    {!!privateInvite&&<><Tag tone="amber">Sensitive, one-time invitation</Tag>
      <Text style={styles.body}>Share only via a verified private channel. Do not capture this screen in screenshots or support tickets.</Text>
      <Text selectable style={[styles.value,{marginVertical:10}]}>{privateInvite}</Text>
      <Action secondary label="Dismiss invitation from screen" onPress={()=>setPrivateInvite(null)}/>
    </>}
    <InlineError message={error}/>
  </Panel>;
}
export default function Members(){
  const router=useRouter();const {state}=useAuth();const [role,setRole]=useState<MemberRole>('parent');
  const [showDeleted,setShowDeleted]=useState(false);
  const source=useRemote<Row[]>(()=>api.get<Row[]>(showDeleted?'/users/deleted':'/users/staff',{role}),[role,showDeleted]);
  const [actionBusy,setActionBusy]=useState('');const [actionError,setActionError]=useState<string|null>(null);
  async function restore(row:Row){const id=recordId(row);if(!id)return;setActionBusy(id);setActionError(null);try{
    await api.post(`/users/${encodeURIComponent(id)}/restore`,undefined,{idempotent:false});await source.reload();
  }catch(e){setActionError(asMessage(e));}finally{setActionBusy('');}}
  if(state.user?.role!=='center_head')return <Screen><Heading title="Member management"/><Empty title="Centre head authorization required"/></Screen>;
  return <Screen><Heading title="Member management" eyebrow="Centre access"
    description="Centre-scoped parent and clinical accounts; backend enforces permissions and soft deletion."/>
    <Action label="Enroll a new member" onPress={()=>router.push({pathname:'/(app)/members/new',params:{role}})}/>
    <SectionHeading>Member role</SectionHeading><View style={{flexDirection:'row',flexWrap:'wrap',marginBottom:14}}>
      {ROLES.map(item=><Pressable key={item} accessibilityRole="radio" accessibilityState={{checked:role===item}}
        onPress={()=>{setRole(item);setActionError(null);}} style={{padding:10,margin:3,borderRadius:8,backgroundColor:item===role?color.primary:color.primaryPale}}>
        <Text style={{color:item===role?'#FFF':color.primary}}>{item.replace(/_/g,' ')}</Text>
      </Pressable>)}
    </View><Action secondary label={showDeleted?'Show active members':'Show deactivated members'} onPress={()=>setShowDeleted(v=>!v)}/>
    <LoadState loading={source.loading} error={source.error} retry={()=>void source.reload()}>
      {(source.data??[]).length?(source.data??[]).map(row=>showDeleted?<Panel key={recordId(row)}>
        <Labeled label="Deactivated member" value={String(row.name??'Member')}/><Labeled label="Contact" value={String(row.phone??'')}/>
        <Action label="Restore account" disabled={actionBusy===recordId(row)} busy={actionBusy===recordId(row)}
          onPress={()=>Alert.alert('Restore member?', 'Restoring a member re-enables account eligibility. Verify access requirements first.',[
            {text:'Cancel',style:'cancel'},{text:'Restore',onPress:()=>void restore(row)}])}/>
      </Panel>:<MemberRow key={recordId(row)} row={row} role={role} refresh={source.reload}/>) :
        <Empty title={showDeleted?'No deactivated members':'No active members for this role'}/>}
      <InlineError message={actionError}/>
    </LoadState>
  </Screen>;
}
