import React, { useMemo, useState } from 'react';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { SessionCard } from '../../src/components/DomainCard';
import { Action, Empty, Heading, Input, LoadState, Screen, SectionHeading } from '../../src/components/Ui';
import { data } from '../../src/data/repositories';
import { recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
export default function Sessions() {
  const router = useRouter(); const { state } = useAuth();
  const list = useRemote(() => data.sessions.list(), [recordId(state.user)]);
  const [search, setSearch] = useState('');
  const visible = useMemo(() => (list.data ?? []).filter(item =>
    [item.status, item.session_type, item.therapy_type, item.type].some(x => x?.toLowerCase().includes(search.toLowerCase()))), [list.data, search]);
  return <Screen><Heading title="Sessions" eyebrow="Appointment history" description="Upcoming and past clinical sessions for your authorised records."/>
    {['therapist','center_head'].includes(state.user?.role ?? '') && <Action label="Schedule a new session" onPress={()=>router.push('/(app)/session/new')}/>}
    <Input label="Search session type or status" value={search} onChange={setSearch}/>
    <SectionHeading count={visible.length}>Session records</SectionHeading>
    <LoadState loading={list.loading} error={list.error} retry={() => void list.reload()}>
      {visible.length ? visible.map(item => <SessionCard key={item._id} session={item}
        onPress={() => router.push({ pathname: '/(app)/session/[id]', params: { id: item._id } })}/>) :
        <Empty title="No sessions found"/>}
    </LoadState>
  </Screen>;
}
