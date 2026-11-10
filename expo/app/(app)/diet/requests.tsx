import React,{useState} from 'react';
import {Alert,Text} from 'react-native';
import {useLocalSearchParams,useRouter} from 'expo-router';
import {useAuth} from '../../../src/auth/AuthProvider';
import {api} from '../../../src/api/session';
import {asMessage} from '../../../src/api/client';
import {createDietRequestPayload,transitionDietRequest} from '../../../src/api/dietRequests';
import {data} from '../../../src/data/repositories';
import {recordId} from '../../../src/data/domain';
import {useRemote} from '../../../src/hooks/useRemote';
import {Action,Empty,Heading,InlineError,Input,LoadState,Panel,RecordRow,Screen,SectionHeading,Tag,styles} from '../../../src/components/Ui';

interface DietRequestRow { _id:string;child_id:string;reason:string;status:string;notes?:string;assigned_dietician_id?:string|null }
export default function DietQueue(){
  const {childId}=useLocalSearchParams<{childId?:string}>();
  const {state}=useAuth();const router=useRouter();
  const role=state.user?.role;
  const canCreate=role==='therapist'||role==='center_head';
  const canReview=role==='dietician';
  const canView=canCreate||canReview||role==='lead_therapist';
  const [reason,setReason]=useState(''),[notes,setNotes]=useState('');
  const [formChild]=useState(typeof childId==='string'?childId:'');
  const [busy,setBusy]=useState(''),[error,setError]=useState<string|null>(null);
  const [created,setCreated]=useState(false);
  const requests=useRemote(()=>canView?data.utility.dietRequests():Promise.resolve([]),[state.user?._id,role]);
  if(!canView)return <Screen><Heading title="Diet requests" description="You do not have permission to access this queue."/></Screen>;
  async function create(){
    if(busy||created)return;
    let payload:ReturnType<typeof createDietRequestPayload>;
    try{payload=createDietRequestPayload({childId:formChild,reason,notes});}catch(e){setError(asMessage(e));return;}
    setBusy('create');setError(null);
    try{
      await api.post('/diet-requests',payload);
      setCreated(true);setReason('');setNotes('');await requests.reload();
    }catch(e){setError(asMessage(e));}finally{setBusy('');}
  }
  async function advance(item:DietRequestRow,next:'accepted'|'in_progress'){
    if(busy)return;
    let action:ReturnType<typeof transitionDietRequest>;
    try{action=transitionDietRequest(item._id,item.status,next);}catch(e){setError(asMessage(e));return;}
    setBusy(item._id);setError(null);
    try{await api.patch(action.path,action.body);await requests.reload();}
    catch(e){setError(asMessage(e));}finally{setBusy('');}
  }
  return <Screen><Heading eyebrow="Clinical coordination" title="Diet requests" description="The server determines which requests are assigned to you. Completion follows a saved diet plan, not a local checkbox."/>
    {canCreate&&formChild&&<Panel><SectionHeading>Request a diet plan for this child</SectionHeading>
      <Input label="Clinical reason" value={reason} onChange={setReason} multiline/>
      <Input label="Additional notes" value={notes} onChange={setNotes} multiline/>
      {!created?<Action label="Send diet request" busy={busy==='create'} disabled={!reason.trim()||!!busy}
        onPress={()=>Alert.alert('Submit request?', 'Send this request to the centre dietician queue?',[
          {text:'Back',style:'cancel'},{text:'Send',onPress:()=>void create()},
        ])}/>:<Tag tone="green">Request submitted</Tag>}
    </Panel>}
    <InlineError message={error}/>
    <SectionHeading>Centre diet request queue</SectionHeading>
    <LoadState loading={requests.loading} error={requests.error} retry={()=>void requests.reload()}>
      {requests.data?.length?requests.data.map(item=>{
        const row=item as unknown as DietRequestRow;
        const key=recordId(row);const status=String(row.status||'unknown');
        const mayAdvance=canReview && ['requested','accepted'].includes(status);
        const next=status==='requested'?'accepted':'in_progress';
        return <Panel key={key||String(row.child_id)}><RecordRow title={String(row.reason||'Diet plan requested')} description={`Status: ${status} · Child ${row.child_id}`} right={status}/>
          {row.notes&&<Text style={styles.small}>{row.notes}</Text>}
          {mayAdvance&&<Action busy={busy===key} disabled={!!busy} label={status==='requested'?'Accept request':'Start diet plan work'}
            secondary onPress={()=>void advance(row,next)}/>}
          {canReview&&status!=='completed'&&<Action label="Create diet plan for request" disabled={!/^[a-f\d]{24}$/.test(row.child_id)}
            onPress={()=>router.push({pathname:'/(app)/diet/new',params:{childId:row.child_id,requestId:key}})}/>}
        </Panel>;
      }):<Empty title="No available diet requests"/>}
    </LoadState>
    <Action label="Refresh queue" secondary onPress={()=>void requests.reload()}/>
  </Screen>;
}
