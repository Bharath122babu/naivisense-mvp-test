import React from 'react';
import { useRouter } from 'expo-router';
import { RefreshControl, Text, View } from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { data } from '../../src/data/repositories';
import type { Child, Session } from '../../src/data/domain';
import { firstName, recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { Action, Empty, Heading, LoadState, Panel, RecordRow, Screen, SectionHeading, Tag, styles } from '../../src/components/Ui';
import { ChildCard, SessionCard } from '../../src/components/DomainCard';
import { color } from '../../src/theme/tokens';
const roleNames: Record<string, string> = {
  parent: 'Parent workspace', therapist: 'Therapist workspace', lead_therapist: 'Lead therapist workspace',
  center_head: 'Centre overview', dietician: 'Dietician workspace',
  clinical_psychologist: 'Clinical psychologist workspace', platform_admin: 'Platform administration',
};
export default function Home() {
  const { state } = useAuth(); const router = useRouter();
  const user = state.user!; const id = recordId(user);
  const isAdmin = user.role === 'platform_admin';
  const children = useRemote<Child[]>(() => isAdmin ? Promise.resolve([]) : data.children.list(), [id]);
  const upcoming = useRemote<Session[]>(() => isAdmin ? Promise.resolve([]) : data.sessions.upcoming(), [id]);
  const centres = useRemote<Record<string, unknown>[]>(() => isAdmin ? data.centre.approvals() : Promise.resolve([]), [id]);
  const refresh = async () => { await Promise.allSettled([children.reload(), upcoming.reload(), centres.reload()]); };
  return <Screen refreshControl={<RefreshControl refreshing={children.loading || upcoming.loading || centres.loading}
    onRefresh={() => void refresh()} tintColor={color.primary}/>}>
    <Heading eyebrow={roleNames[user.role] ?? 'Care workspace'} title={`Hello, ${firstName(user.name)}`}
      description={isAdmin ? 'Review centre operations and platform requests.' : 'Your latest care information from your centre.'}/>
    <Panel style={{ backgroundColor: color.primaryDeep }}>
      <Text style={{ color: '#D4E5F8', letterSpacing: 1.0, fontSize: 11, fontWeight: '700' }}>NAIVISENSE</Text>
      <Text style={{ color: '#FFF', fontSize: 20, fontWeight: '800', marginTop: 7 }}>Care that stays connected</Text>
      <Text style={{ color: '#DFEAFA', lineHeight: 20, marginTop: 8 }}>Clinical information is permission-scoped by the centre. Only verified server records are displayed.</Text>
    </Panel>
    {isAdmin ? <>
      <SectionHeading>Centres</SectionHeading><LoadState loading={centres.loading} error={centres.error} retry={() => void centres.reload()}>
        {centres.data?.length ? centres.data.slice(0, 8).map((centre, i) => <Panel key={String(centre._id || i)}>
          <RecordRow title={String(centre.center_name || centre.name || 'Centre')} description={String(centre.status || 'Status unknown')}
            onPress={() => router.push('/(app)/centres')}/></Panel>) : <Empty title="No centres available"/>}
      </LoadState><Action label="Manage centres" onPress={() => router.push('/(app)/centres')}/>
    </> : <>
      <View style={{ flexDirection: 'row', gap: 12, marginBottom: 16 }}>
        <Panel style={{ flex: 1 }}><Text style={styles.label}>Children</Text>
          <Text style={{ color: color.ink, fontSize: 29, fontWeight: '800' }}>{children.loading ? '…' : children.data?.length ?? '—'}</Text></Panel>
        <Panel style={{ flex: 1 }}><Text style={styles.label}>Upcoming sessions</Text>
          <Text style={{ color: color.ink, fontSize: 29, fontWeight: '800' }}>{upcoming.loading ? '…' : upcoming.data?.length ?? '—'}</Text></Panel>
      </View>
      <SectionHeading count={children.data?.length}>Children</SectionHeading>
      <LoadState loading={children.loading} error={children.error} retry={() => void children.reload()}>
        {children.data?.length ? children.data.slice(0, 4).map(child => <ChildCard key={child._id} child={child}
          onPress={() => router.push({ pathname: '/(app)/child/[id]', params: { id: child._id } })}/>) :
          <Empty title="No child records" detail="A centre administrator must enroll children before they appear here."/>}
      </LoadState><Action label="View all children" secondary onPress={() => router.push('/(app)/children')}/>
      <SectionHeading count={upcoming.data?.length}>Upcoming sessions</SectionHeading>
      <LoadState loading={upcoming.loading} error={upcoming.error} retry={() => void upcoming.reload()}>
        {upcoming.data?.length ? upcoming.data.slice(0, 4).map(session => <SessionCard key={session._id} session={session}
          onPress={() => router.push({ pathname: '/(app)/session/[id]', params: { id: session._id } })}/>) :
          <Empty title="No upcoming sessions" detail="Scheduled sessions will appear here."/>}
      </LoadState><Action label="View sessions" secondary onPress={() => router.push('/(app)/sessions')}/>
    </>}
    <SectionHeading>Quick access</SectionHeading>
    {user.role === 'center_head' ? <>
      <Panel><RecordRow title="AI Workspace" description="Clinical AI conversations require a selected child and approved context." onPress={() => router.push('/(app)/workspace')}/></Panel>
      <Panel><RecordRow title="Reviews and feedback" onPress={() => router.push('/(app)/reviews')}/></Panel>
      <Panel><RecordRow title="People and enrolments" onPress={() => router.push('/(app)/team')}/></Panel>
    </> : null}
    <Panel><RecordRow title="Notifications" description="Your personal centre notifications" onPress={() => router.push('/(app)/notifications')}/></Panel>
  </Screen>;
}
