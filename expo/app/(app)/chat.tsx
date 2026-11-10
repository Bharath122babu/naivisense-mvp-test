import React, { useState } from 'react';
import { Alert, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { data } from '../../src/data/repositories';
import type { ChatMessage, ChatThread, Child } from '../../src/data/domain';
import { recordId, prettyDate } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { asMessage } from '../../src/api/client';
import { Action, Empty, Heading, InlineError, Input, LoadState, Panel, RecordRow, Screen, SectionHeading, Tag, styles } from '../../src/components/Ui';
import { color } from '../../src/theme/tokens';

export default function Chat() {
  const threads = useRemote(() => data.chat.threads(), []);
  const children = useRemote(() => data.children.list(), []);
  const [selected, setSelected] = useState<ChatThread | null>(null);
  const [message, setMessage] = useState(''); const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const history = useRemote<ChatMessage[]>(() => selected ? data.chat.messages(selected._id) : Promise.resolve([]), [selected?._id]);
  async function open(child: Child) {
    setError(null); setBusy(true);
    try { const thread = await data.chat.open(child._id); setSelected(thread); await threads.reload(); }
    catch(e) { setError(asMessage(e)); }
    finally { setBusy(false); }
  }
  async function send() {
    const text = message.trim(); if (!selected || !text || text.length > 10000) return;
    setBusy(true); setError(null);
    try { await data.chat.send(selected._id, text); setMessage(''); await history.reload(); }
    catch(e) { setError(asMessage(e)); }
    finally { setBusy(false); }
  }
  return <Screen><Heading eyebrow="Centre AI support" title={selected ? selected.title || 'Conversation' : 'Conversations'}
    description="AI support is informational, can be mistaken, and does not replace decisions by your clinical team."/>
    {selected ? <>
      <Action label="Back to conversations" secondary onPress={()=>{setSelected(null);setMessage('');setError(null);}}/>
      <LoadState loading={history.loading} error={history.error} retry={()=>void history.reload()}>
        {!history.data?.length && <Empty title="No messages yet" detail="Write a question about the selected child's care."/>}
        {history.data?.map((item,index) => <Panel key={recordId(item) || String(index)} style={{ backgroundColor: item.role === 'user' ? color.primaryPale : color.surface }}>
          <Tag tone={item.role==='assistant'?'blue':'green'}>{item.role==='assistant' ? 'AI response' : item.role==='user' ? 'You' : 'System'}</Tag>
          <Text style={[styles.body, { color: color.ink, marginTop: 9 }]}>{item.content}</Text>
          <Text style={styles.small}>{prettyDate(item.created_at)}</Text>
        </Panel>)}
      </LoadState>
      <Input label="Message" value={message} onChange={setMessage} multiline hint="Questions are sent to your centre's configured AI service."/>
      <InlineError message={error}/><Action label="Send message" busy={busy} disabled={!message.trim() || message.length>10000}
        onPress={()=>void send()}/>
    </> : <>
      <SectionHeading>Recent conversations</SectionHeading>
      <LoadState loading={threads.loading} error={threads.error} retry={()=>void threads.reload()}>
        {threads.data?.length ? threads.data.map(thread=><Panel key={thread._id} style={{paddingVertical:3}}>
          <RecordRow title={thread.title || thread.child_name || 'Care conversation'} description={prettyDate(thread.created_at)}
            onPress={()=>setSelected(thread)} /></Panel>) : <Empty title="No conversations yet"/>}
      </LoadState>
      <SectionHeading>Start for a child</SectionHeading>
      <LoadState loading={children.loading} error={children.error} retry={()=>void children.reload()}>
        {children.data?.map(child=><Panel key={child._id} style={{paddingVertical:3}}>
          <RecordRow title={child.name} onPress={()=>void open(child)}/></Panel>)}
      </LoadState><InlineError message={error}/>
    </>}
  </Screen>;
}
