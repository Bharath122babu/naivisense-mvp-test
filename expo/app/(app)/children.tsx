import React, { useMemo, useState } from 'react';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { ChildCard } from '../../src/components/DomainCard';
import { Action, Empty, Heading, Input, LoadState, Screen, SectionHeading } from '../../src/components/Ui';
import { data } from '../../src/data/repositories';
import { recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
export default function Children() {
  const router = useRouter(); const { state } = useAuth();
  const list = useRemote(() => data.children.list(), [recordId(state.user)]);
  const [search, setSearch] = useState('');
  const visible = useMemo(() => (list.data ?? []).filter(item =>
    item.name.toLocaleLowerCase().includes(search.trim().toLocaleLowerCase())), [list.data, search]);
  return <Screen><Heading title="Children" eyebrow="Care directory" description="Only child records permitted by your centre are shown."/>
    {state.user?.role==='center_head'&&<Action label="Enroll child" onPress={()=>router.push('/(app)/child/new')}/>}
    <Input label="Search by name" value={search} onChange={setSearch} placeholder="Find a child"/>
    <SectionHeading count={visible.length}>Directory</SectionHeading>
    <LoadState loading={list.loading} error={list.error} retry={() => void list.reload()}>
      {visible.length ? visible.map(child => <ChildCard key={child._id} child={child}
        onPress={() => router.push({ pathname: '/(app)/child/[id]', params: { id: child._id } })}/>) :
        <Empty title={search ? 'No matching children' : 'No children found'}
          detail={search ? 'Try another name.' : 'Ask your centre administrator about enrolment.'}/>}
    </LoadState>
  </Screen>;
}
