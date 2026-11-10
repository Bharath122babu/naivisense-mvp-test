import React, { useState } from 'react';
import { Text } from 'react-native';
import { asMessage } from '../../src/api/client';
import { data } from '../../src/data/repositories';
import { prettyDate } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { Action, Empty, Heading, InlineError, LoadState, Panel, Screen, SectionHeading, Tag, styles } from '../../src/components/Ui';
export default function Notifications() {
  const list = useRemote(() => data.utility.notifications(), []);
  const [busy, setBusy] = useState(''); const [error, setError] = useState<string|null>(null);
  async function markRead(id: string) {
    setBusy(id); setError(null);
    try { await data.utility.markNotificationRead(id); await list.reload(); }
    catch(e) { setError(asMessage(e)); }
    finally { setBusy(''); }
  }
  return <Screen><Heading title="Notifications" description="Updates sent to your account by your centre."/>
    <SectionHeading count={list.data?.length}>Recent activity</SectionHeading>
    <LoadState loading={list.loading} error={list.error} retry={()=>void list.reload()}>
      {list.data?.length ? list.data.map(item => <Panel key={item._id}>
        <Tag tone={item.is_read || !!item.read_at ? 'green' : 'amber'}>{item.is_read || item.read_at ? 'Read' : 'Unread'}</Tag>
        <Text style={[styles.sectionTitle, { marginTop:10 }]}>{item.title || 'Centre update'}</Text>
        <Text style={styles.body}>{item.body || item.message || ''}</Text>
        <Text style={styles.small}>{prettyDate(item.created_at)}</Text>
        {!(item.is_read || item.read_at) && <Action label="Mark as read" compact secondary busy={busy===item._id} onPress={()=>void markRead(item._id)}/>}
      </Panel>) : <Empty title="No notifications"/>}
    </LoadState><InlineError message={error}/>
  </Screen>;
}
