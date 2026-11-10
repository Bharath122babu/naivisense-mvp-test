import React, {useState} from 'react';
import {Alert, Switch, Text, View} from 'react-native';
import {useAuth} from '../../src/auth/AuthProvider';
import {asMessage} from '../../src/api/client';
import {workflows} from '../../src/api/workflowRuntime';
import {data} from '../../src/data/repositories';
import {recordId} from '../../src/data/domain';
import {useRemote} from '../../src/hooks/useRemote';
import {Action, Empty, Heading, InlineError, Labeled, LoadState, Panel, Screen, SectionHeading, Tag, styles} from '../../src/components/Ui';
import {Pressable} from 'react-native';

type JoinRow=Record<string,unknown>;
type AssignedRole='parent'|'therapist'|'lead_therapist'|'dietician'|'clinical_psychologist';
const clinicalRoles:AssignedRole[]=['therapist','lead_therapist','dietician','clinical_psychologist'];
function RequestCard({row,reload}:{row:JoinRow;reload:()=>Promise<void>}){
  const requested=String(row.requested_role??'parent');
  const [role,setRole]=useState<AssignedRole>(requested==='parent'?'parent':'therapist');
  const [verified,setVerified]=useState(false);
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState<string|null>(null);
  const [issuedInvite,setIssuedInvite]=useState<string|null>(null);
  const [complete,setComplete]=useState(false);
  async function decide(decision:'approve'|'reject'){
    setBusy(true);setError(null);
    try{
      const result=await workflows.decideMembership(recordId(row),decision,decision==='approve'&&verified,
        decision==='approve'?role:undefined);
      if (result.invite_url) setIssuedInvite(result.invite_url);
      else {setComplete(true);await reload();}
      Alert.alert('Decision recorded',decision==='approve'?'The centre has approved this applicant. Handle the private invitation securely.':'The application was rejected.');
    }catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  return <Panel>
    <Tag tone="amber">Identity verification required</Tag>
    <Text style={[styles.sectionTitle,{marginVertical:9}]}>{String(row.name??'Applicant')}</Text>
    <Labeled label="Requested account type" value={requested}/>
    <Labeled label="Phone" value={String(row.phone??'')}/>
    {row.email?<Labeled label="Email" value={String(row.email)}/>:null}
    {issuedInvite ? <><Tag tone="green">Approved · private invitation</Tag>
      <Text style={styles.body}>This is a one-time account invitation. Disclose only to the verified recipient using an approved private channel. It is not saved on this device.</Text>
      <Text selectable style={[styles.value,{marginTop:10,marginBottom:14}]}>{issuedInvite}</Text>
      <Action label="Finished handling invitation" secondary onPress={()=>{setIssuedInvite(null);setComplete(true);void reload();}}/>
    </> : !complete && <>
      <SectionHeading>Assign authorized role</SectionHeading>
      {(requested==='parent'?['parent'] as AssignedRole[]:clinicalRoles).map(entry=><Pressable key={entry}
        accessibilityRole="radio" accessibilityState={{checked:role===entry}} onPress={()=>setRole(entry)}
        style={{paddingVertical:9}}><Text style={styles.body}>{role===entry?'◉':'○'} {entry.replace(/_/g,' ')}</Text></Pressable>)}
      <View style={{flexDirection:'row',alignItems:'center',marginVertical:18}}>
        <View style={{flex:1,paddingRight:12}}><Text style={styles.rowTitle}>I verified the applicant's identity</Text>
          <Text style={styles.small}>Confirm identity and contact details outside the app first. Never approve merely from an unverified phone number.</Text></View>
        <Switch accessibilityLabel="Applicant identity verified" value={verified} onValueChange={setVerified}/>
      </View>
      <InlineError message={error}/>
      <Action label="Approve and create private invitation" busy={busy} disabled={!verified}
        onPress={()=>Alert.alert('Verify before approval',`I confirm the applicant's identity has been independently verified and the ${role.replace(/_/g,' ')} role is appropriate.`,[
          {text:'Back',style:'cancel'},{text:'Approve',onPress:()=>void decide('approve')},
        ])}/>
      <Action label="Reject application" danger busy={busy} onPress={()=>Alert.alert('Reject application',
        'Reject this request? The applicant will see a rejection status when checking their receipt.',[
          {text:'Cancel',style:'cancel'},{text:'Reject',style:'destructive',onPress:()=>void decide('reject')},
        ])}/>
    </>}
  </Panel>;
}
export default function JoinRequests(){
  const {state}=useAuth();
  const list=useRemote(()=>state.user?.role==='center_head'?data.centre.requests():Promise.resolve([]),[state.user?._id]);
  return <Screen><Heading title="Centre join requests" eyebrow="Membership" description="Approval requires a separate identity check. The server creates the invitation only after centre authorization."/>
    {state.user?.role!=='center_head'?<Empty title="You do not have access to this queue"/>:<>
      <SectionHeading>Pending applications</SectionHeading>
      <LoadState loading={list.loading} error={list.error} retry={()=>void list.reload()}>
        {(list.data??[]).length?(list.data??[]).map(row=><RequestCard key={recordId(row)} row={row} reload={list.reload}/>) :
          <Empty title="No pending applications"/>}
      </LoadState>
    </>}
  </Screen>;
}
