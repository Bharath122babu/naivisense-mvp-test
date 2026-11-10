import React, { useState } from 'react';
import { Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api } from '../../../src/api/session';
import { parseProgressReport, progressDateRange } from '../../../src/api/progressReports';
import { useRemote } from '../../../src/hooks/useRemote';
import { Action, Empty, Heading, Labeled, LoadState, Panel, Screen, SectionHeading, styles } from '../../../src/components/Ui';
import { color } from '../../../src/theme/tokens';

export default function ChildProgressReport() {
  const router = useRouter();
  const { state } = useAuth();
  const { id } = useLocalSearchParams<{id:string}>();
  const childId = typeof id === 'string' && /^[a-f0-9]{24}$/i.test(id) ? id : '';
  const [range] = useState(() => progressDateRange(new Date()));
  const report = useRemote(async () => {
    if (!childId) throw new Error('Select a valid child record.');
    const response = await api.get<unknown>('/reports/progress', {childId, from: range.from, to: range.to});
    return parseProgressReport(response, childId);
  }, [childId, range.from, range.to]);
  const allowed = ['parent','therapist','lead_therapist','center_head','dietician','clinical_psychologist']
    .includes(state.user?.role ?? '');
  if (!allowed) return <Screen><Heading title="Progress report"/><Empty title="Not available for this account"/></Screen>;
  return <Screen>
    <Heading eyebrow="Clinical progress" title="30-day progress report"
      description={`Report period ${range.from} to ${range.to}. Only server-authorised child records are accessible.`}/>
    <Action label="Back to child" secondary onPress={() => router.push({pathname:'/(app)/child/[id]',params:{id:childId}})}
      disabled={!childId}/>
    <LoadState loading={report.loading} error={report.error} retry={()=>void report.reload()}>
      {report.data ? <>
        <SectionHeading>Session summary</SectionHeading>
        <Panel>
          <Labeled label="Completed sessions" value={`${report.data.completedSessions} / ${report.data.totalSessions}`}/>
          <Labeled label="Recorded home and meal logs" value={String(report.data.totalLogged)}/>
          <Labeled label="Approved logs" value={String(report.data.approvedLogged)}/>
        </Panel>
        <SectionHeading>Verified completion ratio</SectionHeading>
        <Panel>
          <Text style={styles.sectionTitle}>{Math.round(report.data.compliancePct)}%</Text>
          <View accessibilityRole="progressbar" accessibilityValue={{
            min:0, max:100, now:report.data.compliancePct
          }} style={{backgroundColor:color.divider,height:12,borderRadius:6,overflow:'hidden',marginVertical:10}}>
            <View style={{width:`${report.data.compliancePct}%`,height:'100%',backgroundColor:color.primary}}/>
          </View>
          <Text style={styles.small}>Approved recorded logs divided by all recorded logs. This is not a treatment-success score.</Text>
        </Panel>
        <SectionHeading>Weekly clinical trend</SectionHeading>
        {report.data.weeks.length ? report.data.weeks.map(w=><Panel key={`${w.year}-${w.week}`}>
          <Text style={styles.sectionTitle}>{w.label}</Text>
          <Text style={styles.body}>{w.completed} / {w.total} sessions completed</Text>
          <Labeled label="Average of available clinical domains (0–10)"
            value={w.avgOverall===null?'No domain scores recorded':w.avgOverall.toFixed(1)}/>
          <Text style={styles.small}>Attention: {w.avgAttention?.toFixed(1) ?? '—'} · Communication: {w.avgCommunication?.toFixed(1) ?? '—'}</Text>
          <Text style={styles.small}>Motor: {w.avgMotor?.toFixed(1) ?? '—'} · Behavior: {w.avgBehavior?.toFixed(1) ?? '—'}</Text>
        </Panel>):<Empty title="No sessions recorded in this reporting period"/>}
      </> : <Empty title="No progress data returned"/>}
    </LoadState>
  </Screen>;
}
