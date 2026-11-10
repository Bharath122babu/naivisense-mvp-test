import React, {useState} from 'react';
import {Alert, Pressable, Text, View, Image} from 'react-native';
import {useAuth} from '../../src/auth/AuthProvider';
import {asMessage} from '../../src/api/client';
import {workflows} from '../../src/api/workflowRuntime';
import {data} from '../../src/data/repositories';
import {api} from '../../src/api/session';
import {backendMediaUri} from '../../src/lib/media';
import {recordId} from '../../src/data/domain';
import {useRemote} from '../../src/hooks/useRemote';
import {Action, Empty, Heading, InlineError, Input, Labeled, LoadState, Panel, Screen, SectionHeading, Tag, styles} from '../../src/components/Ui';

type Review=Record<string,unknown>;
function VerificationRow({row,onReviewed}:{row:Review;onReviewed:()=>Promise<void>}) {
  const detail=(row.submission && typeof row.submission==='object' && !Array.isArray(row.submission)) ? row.submission as Review : {};
  const [remarks,setRemarks]=useState('');const [busy,setBusy]=useState(false);const [error,setError]=useState<string|null>(null);
  const [evidenceAcknowledged,setEvidenceAcknowledged]=useState(false);
  const [evidenceOpen,setEvidenceOpen]=useState(false);
  const [evidenceLoaded,setEvidenceLoaded]=useState(false);
  const logId=String(row.log_id??'');
  const title=String(detail.title??'Submitted care record');
  const hasEvidence=typeof detail.evidence_url==='string' && detail.evidence_url.length>0;
  const evidenceUri=hasEvidence?backendMediaUri(api.baseUrl,detail.evidence_url):null;
  const hasDetail=Object.keys(detail).length>0;
  async function decide(status:'approved'|'rejected'){
    setBusy(true);setError(null);
    try{await workflows.reviewVerification(logId,status,remarks);await onReviewed();
      Alert.alert('Decision saved','The clinical verification decision was recorded by the backend.');}
    catch(e){setError(asMessage(e));}finally{setBusy(false);}
  }
  return <Panel><Tag tone="amber">{String(row.log_type??'Care submission')} · pending</Tag>
    <Text style={[styles.sectionTitle,{marginVertical:9}]}>{title}</Text>
    <Labeled label="Child" value={String(row.child_name??String(row.child_id??'Unknown'))}/>
    {detail.occurrence_date?<Labeled label="Occurrence" value={String(detail.occurrence_date)}/>:null}
    {detail.status?<Labeled label="Reported status" value={String(detail.status)}/>:null}
    {detail.notes?<Labeled label="Caregiver note" value={String(detail.notes)}/>:null}
    {Array.isArray(detail.instructions)?detail.instructions.map((ins,i)=><Text key={i} style={styles.body}>• {String(ins)}</Text>):null}
    {!hasDetail?<Text style={styles.body}>No supporting submission was returned. Refresh before reviewing.</Text>:null}
    {hasEvidence?<>
      {!evidenceUri?<Text style={styles.body}>Evidence URL could not be validated. Approval is blocked. Refresh or use the original reviewed workflow.</Text>:<>
        <Action label={evidenceOpen?'Hide evidence':'Open submitted evidence'} secondary onPress={()=>{
          setEvidenceOpen(value=>!value);setEvidenceLoaded(false);setEvidenceAcknowledged(false);
        }}/>
        {evidenceOpen?<Image source={{uri:evidenceUri}} accessibilityLabel="Submitted care evidence for clinical verification"
          onLoad={()=>setEvidenceLoaded(true)} onError={()=>{setEvidenceLoaded(false);setError('Could not load evidence. Refresh the queue for a fresh access link.');}}
          resizeMode="contain" style={{width:'100%',height:240,marginVertical:10}}/>:null}
        {evidenceLoaded?<Pressable accessibilityRole="checkbox" accessibilityState={{checked:evidenceAcknowledged}}
          onPress={()=>setEvidenceAcknowledged(value=>!value)} style={{paddingVertical:12}}>
          <Text style={styles.body}>{evidenceAcknowledged?'☑':'☐'} I reviewed the displayed submission evidence</Text>
        </Pressable>:null}
      </>}
    </>:null}
    <Input label="Review remarks" value={remarks} onChange={setRemarks} multiline/>
    <InlineError message={error}/>
    <Action secondary danger label="Reject submission" busy={busy} disabled={!hasDetail||!logId||remarks.trim().length===0}
      onPress={()=>Alert.alert('Reject submitted record?',`Review: ${title}. Rejection will be recorded.`,[
        {text:'Cancel',style:'cancel'},{text:'Reject',style:'destructive',onPress:()=>void decide('rejected')},
      ])}/>
    <Action label="Approve submission" busy={busy} disabled={!hasDetail||!logId||(hasEvidence&&(!evidenceUri||!evidenceLoaded||!evidenceAcknowledged))}
      onPress={()=>Alert.alert('Approve submitted record?',`Confirm you have reviewed the clinical evidence for ${title}.`,[
        {text:'Cancel',style:'cancel'},{text:'Approve',onPress:()=>void decide('approved')},
      ])}/>
  </Panel>;
}
export default function Verification(){
  const {state}=useAuth();const permitted=['center_head','therapist','lead_therapist'].includes(state.user?.role??'');
  const pending=useRemote(()=>permitted?data.utility.verification():Promise.resolve([]),[state.user?._id,permitted]);
  const [query,setQuery]=useState('');const [kind,setKind]=useState('all');
  const filtered=(pending.data??[]).filter(item=>(kind==='all'||String(item.log_type)===kind)&&
    `${String(item.child_name??'')} ${String((item.submission as Review|undefined)?.title??'')} ${String(item.log_type??'')}`.toLowerCase().includes(query.trim().toLowerCase()));
  return <Screen><Heading title="Verification queue" eyebrow="Clinical oversight"
    description="Review the original clinical submissions before approving. Server records every decision and enforces centre permissions."/>
    {!permitted?<Empty title="Your role cannot review clinical submissions"/>:<>
      <Input label="Search by child or activity" value={query} onChange={setQuery}/>
      <View style={{flexDirection:'row',flexWrap:'wrap',gap:10,marginBottom:12}}>
        {['all','home','diet','attendance'].map(value=><Pressable key={value} onPress={()=>setKind(value)}
          accessibilityRole="radio" accessibilityState={{checked:kind===value}} style={{padding:8}}>
          <Text style={styles.body}>{kind===value?'◉':'○'} {value}</Text>
        </Pressable>)}
      </View>
      <SectionHeading count={pending.data?.length}>Awaiting verification</SectionHeading>
      <LoadState loading={pending.loading} error={pending.error} retry={()=>void pending.reload()}>
        {filtered.length?filtered.map((row,i)=><VerificationRow key={recordId(row)||String(i)} row={row} onReviewed={pending.reload}/>):
          <Empty title={query||kind!=='all'?'No matching submissions':'No pending reviews'}/>}
      </LoadState>
    </>}
  </Screen>;
}
