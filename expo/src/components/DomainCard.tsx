import React from 'react';
import { Text, View } from 'react-native';
import { Panel, Labeled, RecordRow, Tag, styles } from './Ui';
import type { Child, Session, HomePlan } from '../data/domain';
import { childAge, sessionCentreDate } from '../data/domain';
import { color } from '../theme/tokens';
export function ChildCard({ child, onPress }: { child: Child; onPress(): void }) {
  const age = childAge(child);
  const diagnosis = Array.isArray(child.diagnosis) ? child.diagnosis.join(', ') : child.diagnosis;
  return <Panel style={{ paddingVertical: 3 }}><RecordRow title={child.name} onPress={onPress}
    description={`${age === null ? 'Age not recorded' : `${age} years`} · ${diagnosis || 'Care record'}`}
    right={child.severity ? child.severity.toLowerCase() : undefined}/></Panel>;
}
export function SessionCard({ session, onPress }: { session: Session; onPress(): void }) {
  const name = session.session_type || session.therapy_type || session.type || 'Therapy session';
  const date = sessionCentreDate(session);
  return <Panel style={{ paddingVertical: 4 }}><RecordRow title={name.replace(/_/g, ' ')} onPress={onPress}
    description={date} right={session.status || 'Scheduled'}/></Panel>;
}
export function ActivePlan({ plan }: { plan: HomePlan }) {
  return <Panel><Tag tone={plan.is_current ? 'green' : 'blue'}>{plan.is_current ? 'Current care plan' : 'Care plan'}</Tag>
    <Text style={[styles.sectionTitle, { marginTop: 12 }]}>{plan.title}</Text>
    {!!plan.description && <Text style={[styles.body, { marginTop: 6 }]}>{plan.description}</Text>}
    <View style={{ flexDirection: 'row', marginTop: 13, gap: 17 }}>
      <View style={{ flex: 1 }}><Labeled label="Start" value={plan.start_date?.slice(0, 10)}/></View>
      <View style={{ flex: 1 }}><Labeled label="End" value={plan.end_date?.slice(0, 10)}/></View>
    </View>
  </Panel>;
}
export function RecordPreview({ record }: { record: Record<string, unknown> }) {
  const displayKeys = Object.entries(record).filter(([key, value]) => !key.startsWith('_') &&
    !['center_id', 'password', 'token', 'refreshToken', 'accessToken', 'history', 'data'].includes(key) &&
    value !== null && value !== undefined && (typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean')).slice(0, 8);
  if (!displayKeys.length) return <Text style={styles.body}>No summary fields.</Text>;
  return <View>{displayKeys.map(([key, value]) => <Labeled key={key} label={key.replace(/_/g, ' ')} value={String(value)}/>)}</View>;
}
