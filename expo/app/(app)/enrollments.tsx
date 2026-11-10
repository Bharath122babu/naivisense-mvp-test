import React, {useState} from 'react';
import {Alert, Pressable, Text, View} from 'react-native';
import {useRouter} from 'expo-router';
import {useAuth} from '../../src/auth/AuthProvider';
import {api} from '../../src/api/session';
import {asMessage} from '../../src/api/client';
import {asEnrollmentEntries, filterEnrollmentEntries, MANAGED_KINDS, type EnrollmentEntry, type EnrollmentKind} from '../../src/api/enrollmentDirectory';
import {useRemote} from '../../src/hooks/useRemote';
import {Action, Empty, Heading, InlineError, Input, LoadState, Panel, RecordRow, Screen, SectionHeading, styles} from '../../src/components/Ui';
import {color} from '../../src/theme/tokens';

const choices: readonly (EnrollmentKind|'all')[] = ['all',...MANAGED_KINDS];
async function loadDirectory(deleted:boolean): Promise<EnrollmentEntry[]> {
  // All six queries are centre-scoped by FastAPI; a failed part fails the entire directory rather than hiding people.
  const parts = await Promise.all(MANAGED_KINDS.map(async kind => {
    const url = kind === 'child' ? (deleted?'/children/deleted':'/children') : (deleted?'/users/deleted':'/users/staff');
    const rows = await api.get<unknown>(url, kind === 'child' ? undefined : {role:kind});
    return asEnrollmentEntries(kind, rows, deleted);
  }));
  return parts.flat();
}
export default function EnrollmentManagement() {
  const router=useRouter(); const {state}=useAuth();
  const [showDeleted,setShowDeleted]=useState(false);const [kind,setKind]=useState<EnrollmentKind|'all'>('all');
  const [query,setQuery]=useState('');const [busyId,setBusyId]=useState('');const [actionError,setActionError]=useState<string|null>(null);
  const authorized=state.user?.role==='center_head';
  const directory=useRemote<EnrollmentEntry[]>(()=>authorized?loadDirectory(showDeleted):Promise.resolve([]),[showDeleted,authorized]);
  const visible=filterEnrollmentEntries(directory.data??[],kind,query);
  async function changeStatus(item:EnrollmentEntry){
    if(busyId)return;setBusyId(item.id);setActionError(null);
    try {
      if(showDeleted) {
        if(item.kind==='child') await api.post(`/children/${item.id}/restore`,undefined,{idempotent:false});
        else await api.post(`/users/${item.id}/restore`,undefined,{idempotent:false});
      } else {
        if(item.kind==='child') await api.delete(`/children/${item.id}`);
        else await api.delete(`/users/${item.id}`);
      }
      await directory.reload();
    } catch(e){setActionError(asMessage(e));} finally{setBusyId('');}
  }
  function confirmChange(item:EnrollmentEntry){
    Alert.alert(showDeleted?'Restore record?':'Deactivate record?',
      showDeleted?`Restore ${item.name}? Confirm the person or child remains eligible for centre access.`:
        `Deactivate ${item.name}? This can affect linked sessions and access to clinical records.`,[
      {text:'Cancel',style:'cancel'},
      {text:showDeleted?'Restore':'Deactivate',style:showDeleted?'default':'destructive',onPress:()=>void changeStatus(item)},
    ]);
  }
  function edit(item:EnrollmentEntry){
    if(item.kind==='child') router.push({pathname:'/(app)/child/new',params:{id:item.id}});
    else router.push({pathname:'/(app)/members/new',params:{id:item.id,role:item.kind}});
  }
  if(!authorized)return <Screen><Heading title="Enrolments and settings"/><Empty title="Centre head authorization required"/></Screen>;
  return <Screen><Heading title="Manage enrolments" eyebrow="Centre settings" description="View, search, edit, deactivate or restore authorised centre records. Changes take effect on the server."/>
    <Panel><Action label="Enrol child" onPress={()=>router.push('/(app)/child/new')}/>
      <Action secondary label="Enrol parent or clinical staff" onPress={()=>router.push('/(app)/members/new')}/>
      <Action secondary label="Review centre join requests" onPress={()=>router.push('/(app)/join-requests')}/>
    </Panel>
    <Input label="Search names and contact details" value={query} onChange={setQuery}/>
    <Action secondary label={showDeleted?'Show active enrolments':'Show recently deactivated'} onPress={()=>{setShowDeleted(v=>!v);setActionError(null);}}/>
    <View style={{flexDirection:'row',flexWrap:'wrap',marginVertical:12}}>{choices.map(choice=><Pressable key={choice}
      accessibilityRole="radio" accessibilityState={{checked:kind===choice}} onPress={()=>setKind(choice)}
      style={{margin:3,padding:9,borderRadius:8,backgroundColor:kind===choice?color.primary:color.primaryPale}}>
      <Text style={{color:kind===choice?'#FFF':color.primary}}>{choice.replace(/_/g,' ')}</Text></Pressable>)}</View>
    <SectionHeading count={visible.length}>{showDeleted?'Recently deactivated':'Active enrolments'}</SectionHeading>
    <InlineError message={actionError}/>
    <LoadState loading={directory.loading} error={directory.error} retry={()=>void directory.reload()}>
      {visible.length ? visible.map(item=><Panel key={`${item.kind}:${item.id}`}>
        <RecordRow title={item.name} description={`${item.kind.replace(/_/g,' ')} · ${item.detail}`}/>
        {!showDeleted&&<Action secondary compact label="Edit record" onPress={()=>edit(item)}/>}
        <Action danger={!showDeleted} compact busy={busyId===item.id} disabled={!!busyId}
          label={showDeleted?'Restore record':'Deactivate record'} onPress={()=>confirmChange(item)}/>
      </Panel>):<Empty title={query?'No matching records':'No records in this category'} detail="Change the filters or try reloading."/>}
    </LoadState>
    <Text style={styles.small}>Invitation links and profile files are managed in Member management. Deactivation is not permanent deletion.</Text>
  </Screen>;
}
