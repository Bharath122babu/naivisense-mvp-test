import React, {useEffect, useState} from 'react';
import {Alert, Pressable, Text} from 'react-native';
import {useAuth} from '../../src/auth/AuthProvider';
import {asMessage} from '../../src/api/client';
import {workflows} from '../../src/api/workflowRuntime';
import type {PaymentKind, PaymentStatus} from '../../src/api/workflows';
import {ALLOWED_MANUAL_TRANSITIONS} from '../../src/api/workflows';
import {data} from '../../src/data/repositories';
import type {Child, User} from '../../src/data/domain';
import {prettyDate, recordId} from '../../src/data/domain';
import {useRemote} from '../../src/hooks/useRemote';
import {Action, Empty, Heading, InlineError, Input, Labeled, LoadState, Panel, Screen, SectionHeading, Tag, styles} from '../../src/components/Ui';

type Payment=Record<string,unknown>;
const kinds: {id:PaymentKind;label:string}[]=[
  {id:'session_fee',label:'Session fee'}, {id:'assessment_fee',label:'Assessment fee'},
  {id:'subscription',label:'Subscription'},{id:'other',label:'Other'}];
const states:PaymentStatus[]=['pending','paid','failed','refunded'];
const idOf=(obj:unknown)=>recordId(obj);
function PaymentRow({payment,canManage,onChanged}:{payment:Payment;canManage:boolean;onChanged:()=>Promise<void>}) {
  const [busy,setBusy]=useState(false);const [error,setError]=useState<string|null>(null);
  const state=String(payment.status??'');
  const status=states.find(s=>s===state);
  const amount=typeof payment.amount_paise==='number' ? `${payment.currency||'INR'} ${(payment.amount_paise/100).toFixed(2)}` : 'Unspecified amount';
  async function transition(next:PaymentStatus){
    setBusy(true);setError(null);
    try{await workflows.reconcilePayment(idOf(payment),status!,next);await onChanged();
      Alert.alert('Status recorded','The server saved the manual ledger reconciliation.');}
    catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  return <Panel><Tag tone={state==='paid'?'green':state==='pending'?'amber':'blue'}>{status||'Unknown'}</Tag>
    <Text style={[styles.sectionTitle,{marginTop:10}]}>{amount}</Text>
    <Labeled label="Billing type" value={String(payment.type??'Other')}/>
    <Labeled label="Recorded" value={prettyDate(String(payment.created_at??''))}/>
    {payment.notes?<Text style={styles.body}>{String(payment.notes)}</Text>:null}
    {canManage && status && ALLOWED_MANUAL_TRANSITIONS[status].map(next=><Action key={next} secondary busy={busy}
      label={`Record ${next}`} onPress={()=>Alert.alert(`Manually record ${next}`,
        next==='paid'?'This is NOT a payment gateway charge. Confirm funds were received outside NaiviSense before marking paid.':
        next==='refunded'?'This does NOT transfer funds. Only record a refund that has actually been completed.':
        'This changes the ledger only. Continue after checking the external transaction.',[
        {text:'Cancel',style:'cancel'}, {text:'Confirm manual record',onPress:()=>void transition(next)},
      ])}/>)}
    <InlineError message={error}/>
  </Panel>;
}
function RecordPending({parents,children,onSaved}:{parents:User[];children:Child[];onSaved:()=>Promise<void>}){
  const [parentId,setParentId]=useState('');const [childId,setChildId]=useState('');
  const [amount,setAmount]=useState('');const [kind,setKind]=useState<PaymentKind>('session_fee');
  const [notes,setNotes]=useState('');const [busy,setBusy]=useState(false);const [error,setError]=useState<string|null>(null);
  const options=children.filter(child=>typeof child.parent_id==='string' ? child.parent_id===parentId : idOf(child.parent_id)===parentId);
  useEffect(()=>{if (!options.some(child=>idOf(child)===childId))setChildId('');},[parentId,children,childId]);
  async function submit(){
    if (!parents.some(parent=>idOf(parent)===parentId)) {setError('Select a parent from your centre.');return;}
    if (childId && !options.some(child=>idOf(child)===childId)) {setError('The child does not belong to the selected parent.');return;}
    setBusy(true);setError(null);
    try{await workflows.createPendingPayment({parentId,childId:childId||undefined,amountRupees:amount,kind,notes});
      await onSaved();setAmount('');setNotes('');setChildId('');
      Alert.alert('Pending record created','A pending billing record was created. No funds were collected by this action.');}
    catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  return <Panel><SectionHeading>Record a pending payment</SectionHeading>
    <Text style={styles.body}>This creates a billing record only. It does not charge a card, collect funds, or prove a payment.</Text>
    <Text style={[styles.fieldLabel,{marginTop:14}]}>Parent (required)</Text>
    {parents.map(parent=><Pressable key={idOf(parent)} accessibilityRole="radio" accessibilityState={{checked:parentId===idOf(parent)}}
      onPress={()=>{setParentId(idOf(parent));setChildId('');}} style={{paddingVertical:7}}>
      <Text style={styles.body}>{parentId===idOf(parent)?'◉':'○'} {parent.name}</Text>
    </Pressable>)}
    <Text style={[styles.fieldLabel,{marginTop:12}]}>Child (optional)</Text>
    <Pressable onPress={()=>setChildId('')} accessibilityRole="radio" accessibilityState={{checked:!childId}}>
      <Text style={[styles.body,{paddingVertical:7}]}>{!childId?'◉':'○'} Not linked to a child</Text></Pressable>
    {options.map(child=><Pressable key={idOf(child)} accessibilityRole="radio" accessibilityState={{checked:childId===idOf(child)}}
      onPress={()=>setChildId(idOf(child))} style={{paddingVertical:7}}>
      <Text style={styles.body}>{childId===idOf(child)?'◉':'○'} {child.name}</Text></Pressable>)}
    <Text style={[styles.fieldLabel,{marginTop:12}]}>Billing category</Text>
    {kinds.map(option=><Pressable key={option.id} accessibilityRole="radio" accessibilityState={{checked:kind===option.id}}
      onPress={()=>setKind(option.id)} style={{paddingVertical:7}}><Text style={styles.body}>
        {kind===option.id?'◉':'○'} {option.label}</Text></Pressable>)}
    <Input label="Amount (INR, exact decimal)" value={amount} onChange={setAmount} keyboardType="decimal-pad" placeholder="e.g. 850.50"/>
    <Input label="Notes (optional)" value={notes} onChange={setNotes} multiline/>
    <InlineError message={error}/>
    <Action label="Create pending billing record" busy={busy} disabled={!parentId||!amount.trim()} onPress={()=>Alert.alert('Confirm pending record',
      'Create a pending record for the selected family? This will not mark anything paid.',[
        {text:'Back',style:'cancel'}, {text:'Create record',onPress:()=>void submit()},
      ])}/>
  </Panel>;
}
export default function Payments(){
  const {state}=useAuth(); const canManage=state.user?.role==='center_head';
  const rows=useRemote(()=>data.utility.payments(),[state.user?._id]);
  const parents=useRemote(()=>canManage?data.users.staff('parent'):Promise.resolve([]),[state.user?._id,canManage]);
  const children=useRemote(()=>canManage?data.children.list():Promise.resolve([]),[state.user?._id,canManage]);
  return <Screen><Heading title="Payments" eyebrow="Billing ledger" description="Pending, paid and refunded are server-recorded states; this screen does not run a payment gateway."/>
    {canManage&&<><SectionHeading>New pending billing record</SectionHeading>
      <LoadState loading={parents.loading||children.loading} error={parents.error||children.error}
        retry={()=>{void Promise.all([parents.reload(),children.reload()]);}}>
        <RecordPending parents={parents.data??[]} children={children.data??[]} onSaved={rows.reload}/>
      </LoadState></>}
    <SectionHeading>Billing records</SectionHeading>
    <LoadState loading={rows.loading} error={rows.error} retry={()=>void rows.reload()}>
      {(rows.data??[]).length ? rows.data!.map((payment,index)=><PaymentRow key={idOf(payment)||String(index)}
        payment={payment} canManage={canManage} onChanged={rows.reload}/>) : <Empty title="No billing records"/>}
    </LoadState>
  </Screen>;
}
