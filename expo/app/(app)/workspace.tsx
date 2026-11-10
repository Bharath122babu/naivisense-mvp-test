import React, { useEffect, useRef, useState } from 'react';
import { Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { data } from '../../src/data/repositories';
import type { ChatMessage, Child } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { Action, Empty, Heading, InlineError, Input, LoadState, Panel, RecordRow, Screen, SectionHeading, Tag, styles } from '../../src/components/Ui';
import { color } from '../../src/theme/tokens';

type Turn = Pick<ChatMessage, 'role'|'content'>;
export default function Workspace() {
  const { state } = useAuth(); const router = useRouter();
  const params = useLocalSearchParams<{childId?:string}>();
  const initialChildId = typeof params.childId==='string' && /^[a-f\d]{24}$/i.test(params.childId) ? params.childId : '';
  const role = state.user?.role;
  const allowed = ['center_head','therapist','lead_therapist','dietician','clinical_psychologist'].includes(role ?? '');
  const children = useRemote(() => allowed ? data.children.list() : Promise.resolve([]), [state.user?._id, allowed]);
  const aiStatus = useRemote(() => allowed ? data.chat.status() : Promise.resolve({} as Record<string, unknown>), [state.user?._id, allowed]);
  const [selected, setSelected] = useState<Child|null>(null);
  const [message, setMessage] = useState(''); const [turns, setTurns] = useState<Turn[]>([]);
  const [busy, setBusy] = useState(false); const [error, setError] = useState<string|null>(null);
  const generation=useRef(0); const selectedId=useRef('');
  function chooseChild(child:Child) {
    generation.current++; selectedId.current=child._id;
    setSelected(child);setTurns([]);setMessage('');setError(null);setBusy(false);
  }
  useEffect(()=>{
    if(!initialChildId || !children.data) return;
    const child=children.data.find(item=>item._id===initialChildId);
    if(child && selectedId.current!==child._id) chooseChild(child);
  // Reconcile a deep-linked child only when the authenticated directory reloads.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  },[initialChildId,children.data]);
  useEffect(()=>()=>{generation.current++;selectedId.current='';},[]);
  async function ask() {
    if (!allowed || busy || !selected || !message.trim() || message.length > 10000) return;
    const actorChild=selected._id;const prompt=message.trim();
    const current=++generation.current;
    setBusy(true); setError(null);
    try {
      const reply = await data.chat.clinical(actorChild, prompt, turns as ChatMessage[]);
      // A response from another child or an old request must never render in the active conversation.
      if (generation.current!==current || selectedId.current!==actorChild) return;
      setTurns(prev => [...prev, {role:'user' as const,content:prompt}, {role:'assistant' as const,content:reply.content}].slice(-12));
      setMessage('');
    } catch(e) { if (generation.current===current) setError(asMessage(e)); }
    finally { if(generation.current===current) setBusy(false); }
  }
  if(!allowed)return <Screen><Heading title="Clinical workspace"/><Empty title="Clinical staff authorization required"/></Screen>;
  return <Screen><Heading title={role==='dietician'?'Dietician workspace':role==='clinical_psychologist'?'Psychology workspace':'Clinical workspace'}
    eyebrow="Centre-authorised tools" description="AI suggestions are drafts for professional review, never an approved care decision."/>
    <SectionHeading>AI service</SectionHeading>
    <LoadState loading={aiStatus.loading} error={aiStatus.error} retry={()=>void aiStatus.reload()}>
      <Panel><Text style={styles.body}>Service: {String(aiStatus.data?.provider || 'Not configured')}</Text>
        <Text style={styles.small}>The backend controls consent, provider access, and model policy.</Text></Panel>
    </LoadState>
    <SectionHeading>Choose one child</SectionHeading>
    <LoadState loading={children.loading} error={children.error} retry={()=>void children.reload()}>
      {children.data?.length ? children.data.map(child=><Panel key={child._id} style={{paddingVertical:4}}>
        <RecordRow title={child.name} right={selected?._id===child._id?'Selected':undefined} onPress={()=>{
          chooseChild(child);
        }}/></Panel>) : <Empty title="No authorised children"/>}
    </LoadState>
    {selected && <>
      <Panel style={{backgroundColor:color.primaryPale}}><Tag>Selected child</Tag><Text style={styles.sectionTitle}>{selected.name}</Text>
        <Action label="Open clinical record" secondary onPress={()=>router.push({pathname:'/(app)/child/[id]',params:{id:selected._id}})}/></Panel>
      <SectionHeading>Clinical assistant</SectionHeading>
      {turns.length ? turns.map((turn,index)=><Panel key={index} style={{ backgroundColor:turn.role==='user'?color.primaryPale:color.surface }}>
        <Tag>{turn.role==='assistant'?'AI response':'Clinician'}</Tag>
        <Text style={[styles.body,{marginTop:9}]}>{turn.content}</Text>
      </Panel>) : <Empty title="No conversation yet" detail="History is not persisted by this backend clinical-chat endpoint."/>}
      <Input label="Clinical question" value={message} onChange={setMessage} multiline/>
      <InlineError message={error}/>
      <Action label="Ask clinical assistant" busy={busy} disabled={!message.trim() || message.length>10000} onPress={()=>void ask()}/>
    </>}
    <SectionHeading>Related clinical operations</SectionHeading>
    <Action label="Child records and care plans" secondary onPress={()=>router.push('/(app)/children')}/>
    {role==='center_head'&&<Action label="Manage reference library" secondary onPress={()=>router.push('/(app)/reference-jobs')}/>}
    {role !== 'dietician' && role !== 'clinical_psychologist' && <Action label="Session reviews" secondary onPress={()=>router.push('/(app)/reviews')}/>}
  </Screen>;
}
