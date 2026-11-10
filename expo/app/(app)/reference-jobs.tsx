import React, { useEffect, useState } from 'react';
import { Alert, Text, View } from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { api } from '../../src/api/session';
import { asMessage } from '../../src/api/client';
import { buildReferenceJob, parseReferenceJob, parseReferencePage, referenceRetryPath,
  type ReferenceAudience, type ReferenceJob, type ReferencePage } from '../../src/api/referenceJobs';
import { useRemote } from '../../src/hooks/useRemote';
import { Action, Empty, Heading, InlineError, Input, LoadState, Panel, RecordRow, Screen, SectionHeading, Tag, styles } from '../../src/components/Ui';

async function fetchPage(offset:number):Promise<ReferencePage>{
  const res=await api.request<unknown>('GET','/rag/jobs',{query:{limit:25,offset}});
  return parseReferencePage(res.data,res.headers.get('x-next-offset'),offset);
}
export default function ReferenceJobs(){
  const { state }=useAuth();
  const [title,setTitle]=useState(''); const [content,setContent]=useState('');
  const [audience,setAudience]=useState<ReferenceAudience>('clinical');
  const [busy,setBusy]=useState(false);const [paging,setPaging]=useState(false);
  const [error,setError]=useState<string|null>(null);const [jobs,setJobs]=useState<ReferenceJob[]>([]);
  const [cursor,setCursor]=useState<number|null>(null);
  const initial=useRemote(()=>state.user?.role==='center_head'?fetchPage(0):Promise.resolve({jobs:[],nextOffset:null}),[state.user?._id,state.user?.role]);
  // Ensure a refresh never mixes old and new page data.
  useEffect(()=>{
    setJobs(initial.data?.jobs??[]);
    setCursor(initial.data?.nextOffset??null);
  },[initial.data]);
  if(state.user?.role!=='center_head') return <Screen><Heading title="AI reference guidance"/><Empty title="Centre-head access required"/></Screen>;
  async function enqueue(){
    if(busy)return;
    setError(null);
    let payload:ReturnType<typeof buildReferenceJob>;
    try{payload=buildReferenceJob(title,content,audience);}
    catch(e){setError(asMessage(e));return;}
    setBusy(true);
    try{
      const reply=await api.post<unknown>('/rag/jobs',payload,{idempotent:false});
      parseReferenceJob(reply);
      setTitle('');setContent('');
      await initial.reload();
      Alert.alert('Request queued','Reference processing was submitted. Check the job status before using this material.');
    }catch(e){setError(asMessage(e));}
    finally{setBusy(false);}
  }
  async function retry(job:ReferenceJob){
    if(busy||job.status!=='failed')return;
    setBusy(true);setError(null);
    try{parseReferenceJob(await api.post<unknown>(referenceRetryPath(job.id),undefined,{idempotent:false}));
      await initial.reload();}
    catch(e){setError(asMessage(e));}
    finally{setBusy(false);}
  }
  async function more(){
    if(cursor===null||paging||busy)return;
    setPaging(true);setError(null);
    try{
      const next=await fetchPage(cursor);
      setJobs(prev=>{const ids=new Set(prev.map(j=>j.id));return [...prev,...next.jobs.filter(j=>!ids.has(j.id))];});
      setCursor(next.nextOffset);
    }catch(e){setError(asMessage(e));}
    finally{setPaging(false);}
  }
  return <Screen>
    <Heading eyebrow="Centre reference knowledge" title="AI reference guidance" description="Submit reviewed reference text for processing. Parent guidance is a separate, explicit audience. Ingestion does not approve or change a child’s care plan."/>
    <SectionHeading>New reference</SectionHeading>
    <Input label="Reference title" value={title} onChange={setTitle} hint="Maximum 255 characters"/>
    <Input label="Reviewed reference content" value={content} onChange={setContent} multiline hint="10–90,000 characters; server limits ingestion to 64 chunks"/>
    <Panel><Text style={styles.fieldLabel}>Audience</Text>
      <Action label={audience==='clinical'?'✓ Clinical team only':'Clinical team only'}
        secondary={audience!=='clinical'} disabled={busy} onPress={()=>setAudience('clinical')}/>
      <Action label={audience==='parent'?'✓ Approved caregiver guidance':'Approved caregiver guidance'}
        secondary={audience!=='parent'} disabled={busy} onPress={()=>setAudience('parent')}/>
    </Panel>
    <InlineError message={error}/>
    <Action label="Queue reference processing" busy={busy} disabled={title.trim().length<1||content.trim().length<10||title.length>255||content.length>90000}
      onPress={()=>Alert.alert('Submit reviewed reference?', audience==='parent'
        ?'You selected caregiver-facing guidance. Confirm the material has been approved for parents.'
        :'This will queue a clinical-only reference for the centre AI.',
        [{text:'Cancel',style:'cancel'},{text:'Queue',onPress:()=>void enqueue()}])}/>
    <SectionHeading>Processing status</SectionHeading>
    <Action label="Refresh job list" secondary disabled={busy||paging} onPress={()=>void initial.reload()}/>
    <LoadState loading={initial.loading} error={initial.error} retry={()=>void initial.reload()}>
      {jobs.length ? jobs.map(job=><Panel key={job.id}>
        <RecordRow title={job.title} right={job.status} description={`${job.attempts} attempts${job.errorCode?` · ${job.errorCode}`:''}`}/>
        <Tag tone={job.status==='done'?'green':job.status==='failed'?'red':'amber'}>{job.status}</Tag>
        {job.status==='failed'&&<Action label="Retry failed job" secondary disabled={busy||paging}
          onPress={()=>Alert.alert('Retry reference processing?', 'Only failed jobs can be restarted.',[
            {text:'Cancel',style:'cancel'},{text:'Retry',onPress:()=>void retry(job)}
          ])}/>}
      </Panel>):<Empty title="No reference jobs yet"/>}
      {cursor!==null&&<Action label="Load more jobs" secondary busy={paging} disabled={busy}
        onPress={()=>void more()}/>}
    </LoadState>
  </Screen>;
}
