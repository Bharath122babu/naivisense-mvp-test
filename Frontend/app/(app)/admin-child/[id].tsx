import React, { useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { ApiError } from '../../../src/api/client';
import { data } from '../../../src/data/repositories';
import { summarizeChildRecords } from '../../../src/api/childReport';
import { useRemote } from '../../../src/hooks/useRemote';
import {
  childAge,
  recordId,
  sessionCentreDate,
  type Child,
  type Session,
  type HomePlan,
  type DietPlan,
} from '../../../src/data/domain';
import {
  Action,
  AppHeader,
  Empty,
  Heading,
  Labeled,
  LoadState,
  NoticeBanner,
  Panel,
  RecordRow,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../../src/components/Ui';
import { color, radius, typography } from '../../../src/theme/tokens';
import { Icon } from '../../../src/components/Icons';
import { useSafeBack } from '../../../src/navigation/back';

const tabs = ['Overview', 'Progress', 'Plans', 'History & Alerts'] as const;
type Tab = typeof tabs[number];

async function maybe<T>(call: () => Promise<T>): Promise<T | null> {
  return call().catch((e) => {
    if (e instanceof ApiError && e.status === 404) return null;
    throw e;
  });
}

export default function CentreChildClinicalReport() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { id: raw } = useLocalSearchParams<{ id: string }>();
  const { state } = useAuth();
  const id = typeof raw === 'string' && /^[a-f\d]{24}$/i.test(raw) ? raw : '';
  const allowed = state.user?.role === 'center_head';
  const [tab, setTab] = useState<Tab>('Overview');

  const child = useRemote<Child | null>(
    () => (allowed && id ? data.children.one(id) : Promise.resolve(null)),
    [id, allowed]
  );
  const sessions = useRemote<Session[]>(
    () => (allowed && id ? data.sessions.list(id) : Promise.resolve([])),
    [id, allowed]
  );
  const alerts = useRemote<Record<string, unknown>[]>(
    () => (allowed && id ? data.care.alerts(id) : Promise.resolve([])),
    [id, allowed]
  );
  const assessments = useRemote<Record<string, unknown>[]>(
    () => (allowed && id ? data.care.assessment(id) : Promise.resolve([])),
    [id, allowed]
  );
  const home = useRemote<HomePlan | null>(
    () => (allowed && id ? maybe(() => data.care.homePlan(id)) : Promise.resolve(null)),
    [id, allowed]
  );
  const diet = useRemote<DietPlan | null>(
    () => (allowed && id ? maybe(() => data.care.dietPlan(id)) : Promise.resolve(null)),
    [id, allowed]
  );

  if (!allowed) {
    return (
      <Screen>
        <AppHeader title="Clinical Report" onBack={goBack} />
        <Heading title="Access Restricted" />
        <Empty
          title="Centre Head Access Required"
          detail="Administrative clinical overviews are restricted to facility heads."
        />
      </Screen>
    );
  }

  if (!id) {
    return (
      <Screen>
        <AppHeader title="Clinical Report" onBack={goBack} />
        <Heading title="Invalid Patient ID" />
        <Empty title="Patient Record Missing" detail="No valid child identifier provided." />
      </Screen>
    );
  }

  let summary: ReturnType<typeof summarizeChildRecords> | null = null;
  let summaryError: string | null = null;
  try {
    if (sessions.data && alerts.data && assessments.data) {
      summary = summarizeChildRecords(sessions.data, alerts.data, assessments.data);
    }
  } catch {
    summaryError =
      'The server returned invalid clinical report records. Reload instead of relying on partial counts.';
  }

  const refresh = () =>
    void Promise.all([
      child.reload(),
      sessions.reload(),
      alerts.reload(),
      assessments.reload(),
      home.reload(),
      diet.reload(),
    ]);

  return (
    <Screen>
      <AppHeader
        title={child.data?.name || 'Child Clinical Summary'}
        subtitle="Facility Administrative Oversight"
        onBack={goBack}
      />

      <Heading
        eyebrow="Clinical Management"
        title="Comprehensive Patient Record"
        description="Consolidated facility report summarizing developmental progress, care plans, alerts and session history."
      />

      <LoadState loading={child.loading} error={child.error} retry={() => void child.reload()}>
        {child.data ? (
          <Panel style={localStyles.patientCard}>
            <View style={localStyles.patientHeader}>
              <View>
                <Text style={localStyles.patientName}>{child.data.name}</Text>
                <Text style={localStyles.patientSub}>
                  Age: {childAge(child.data) === null ? 'Not recorded' : `${childAge(child.data)} years`} · ID: {child.data._id.slice(-6)}
                </Text>
              </View>
              <Tag tone={child.data.severity === 'severe' ? 'red' : child.data.severity === 'moderate' ? 'amber' : 'teal'}>
                {child.data.severity ? child.data.severity.toUpperCase() : 'STANDARD'}
              </Tag>
            </View>

            <View style={localStyles.metaGrid}>
              <Labeled
                label="Diagnosis & Baseline"
                value={
                  Array.isArray(child.data.diagnosis)
                    ? child.data.diagnosis.join(', ')
                    : child.data.diagnosis ?? 'Not recorded'
                }
              />
            </View>
          </Panel>
        ) : null}
      </LoadState>

      {/* Tabs */}
      <View style={localStyles.tabStrip}>
        {tabs.map((value) => {
          const isSelected = tab === value;
          return (
            <Pressable
              key={value}
              accessibilityRole="tab"
              accessibilityState={{ selected: isSelected }}
              onPress={() => setTab(value)}
              style={[localStyles.tabItem, isSelected && localStyles.tabItemSelected]}
            >
              <Text style={[localStyles.tabText, isSelected && localStyles.tabTextSelected]}>
                {value}
              </Text>
            </Pressable>
          );
        })}
      </View>

      {tab === 'Overview' && (
        <>
          <SectionHeading>Care Snapshot</SectionHeading>
          <LoadState
            loading={sessions.loading || alerts.loading || assessments.loading}
            error={sessions.error || alerts.error || assessments.error || summaryError}
            retry={refresh}
          >
            {summary ? (
              <Panel style={localStyles.snapshotCard}>
                <View style={localStyles.statsGrid}>
                  <View style={localStyles.statCell}>
                    <Text style={localStyles.statVal}>{summary.completedSessions}</Text>
                    <Text style={localStyles.statLabel}>Completed</Text>
                  </View>
                  <View style={localStyles.statCell}>
                    <Text style={localStyles.statVal}>{summary.upcomingSessions}</Text>
                    <Text style={localStyles.statLabel}>Upcoming</Text>
                  </View>
                  <View style={localStyles.statCell}>
                    <Text style={localStyles.statVal}>{summary.assessmentCount}</Text>
                    <Text style={localStyles.statLabel}>Assessments</Text>
                  </View>
                  <View style={localStyles.statCell}>
                    <Text style={[localStyles.statVal, summary.alertCount > 0 && { color: color.danger }]}>
                      {summary.alertCount}
                    </Text>
                    <Text style={localStyles.statLabel}>Active Alerts</Text>
                  </View>
                </View>
              </Panel>
            ) : null}
          </LoadState>

          <Action
            label="Open Clinical AI Decision Support"
            onPress={() => router.push({ pathname: '/(app)/workspace', params: { childId: id } })}
          />
          <Action
            label="Inspect 30-Day Progress Trends"
            secondary
            onPress={() => router.push({ pathname: '/(app)/report/[id]', params: { id } })}
          />
        </>
      )}

      {tab === 'Progress' && (
        <>
          <SectionHeading count={assessments.data?.length}>Developmental Assessments</SectionHeading>
          <LoadState
            loading={assessments.loading}
            error={assessments.error}
            retry={() => void assessments.reload()}
          >
            {assessments.data?.length ? (
              <View style={{ gap: 8 }}>
                {assessments.data.map((a, i) => (
                  <Panel key={recordId(a) || i} style={{ padding: 12 }}>
                    <RecordRow
                      title={String(a.title ?? a.assessment_type ?? a.type ?? 'Developmental Assessment')}
                      description={String(a.created_at ?? a.date ?? 'Recorded evaluation')}
                      right={recordId(a) ? 'View Results' : undefined}
                      onPress={
                        recordId(a)
                          ? () =>
                              router.push({
                                pathname: '/(app)/assessment/[id]',
                                params: { id: recordId(a) },
                              })
                          : undefined
                      }
                    />
                  </Panel>
                ))}
              </View>
            ) : (
              <Empty
                title="No Assessments Recorded"
                detail="No standardized developmental evaluations have been conducted yet."
              />
            )}
          </LoadState>
        </>
      )}

      {tab === 'Plans' && (
        <>
          <SectionHeading>Active Care Plans</SectionHeading>
          <LoadState loading={home.loading} error={home.error} retry={() => void home.reload()}>
            {home.data ? (
              <Panel style={localStyles.planCard}>
                <View style={localStyles.planHeader}>
                  <Tag tone="teal">Active Home Plan</Tag>
                  <Text style={localStyles.planTaskCount}>
                    {home.data.tasks?.length ?? 0} daily activities
                  </Text>
                </View>
                <Text style={localStyles.planTitle}>{home.data.title}</Text>
              </Panel>
            ) : (
              <Empty title="No Active Home Plan" />
            )}
          </LoadState>

          <LoadState loading={diet.loading} error={diet.error} retry={() => void diet.reload()}>
            {diet.data ? (
              <Panel style={localStyles.planCard}>
                <View style={localStyles.planHeader}>
                  <Tag tone="blue">Active Diet Chart</Tag>
                  <Text style={localStyles.planTaskCount}>
                    {diet.data.meals?.length ?? 0} planned meals
                  </Text>
                </View>
                <Text style={localStyles.planTitle}>{diet.data.title ?? 'Pediatric Diet Plan'}</Text>
              </Panel>
            ) : (
              <Empty title="No Active Diet Chart" />
            )}
          </LoadState>
        </>
      )}

      {tab === 'History & Alerts' && (
        <>
          <SectionHeading count={sessions.data?.length}>Session History</SectionHeading>
          <LoadState loading={sessions.loading} error={sessions.error} retry={() => void sessions.reload()}>
            {sessions.data?.length ? (
              <View style={{ gap: 8 }}>
                {sessions.data.map((item) => (
                  <Panel key={item._id} style={{ padding: 12 }}>
                    <RecordRow
                      title={item.therapy_type ?? item.session_type ?? 'Therapy session'}
                      description={`${item.status ?? 'Status unknown'} · ${sessionCentreDate(item)}`}
                      right="Details"
                      onPress={() =>
                        router.push({ pathname: '/(app)/session/[id]', params: { id: item._id } })
                      }
                    />
                  </Panel>
                ))}
              </View>
            ) : (
              <Empty title="No Sessions Found" />
            )}
          </LoadState>

          <SectionHeading count={alerts.data?.length}>Clinical Alerts & Concerns</SectionHeading>
          <LoadState loading={alerts.loading} error={alerts.error} retry={() => void alerts.reload()}>
            {alerts.data?.length ? (
              <View style={{ gap: 8 }}>
                {alerts.data.map((a, i) => (
                  <Panel key={recordId(a) || i} style={{ padding: 12 }}>
                    <RecordRow
                      title={String(a.type ?? a.title ?? 'Clinical Alert')}
                      description={String(a.status ?? a.severity ?? 'Active alert')}
                    />
                  </Panel>
                ))}
              </View>
            ) : (
              <Empty title="No Active Alerts" detail="No clinical safety alerts registered." />
            )}
          </LoadState>
        </>
      )}

      <Action label="Refresh All Records" secondary onPress={refresh} />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  patientCard: {
    padding: 16,
    gap: 10,
    marginBottom: 8,
  },
  patientHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
  },
  patientName: {
    fontFamily: typography.font,
    fontSize: 18,
    fontWeight: '800',
    color: color.ink,
  },
  patientSub: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
    marginTop: 2,
  },
  metaGrid: {
    paddingTop: 8,
    borderTopWidth: 1,
    borderTopColor: color.divider,
  },
  tabStrip: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 6,
    marginVertical: 10,
  },
  tabItem: {
    borderWidth: 1,
    borderColor: color.divider,
    backgroundColor: color.surface,
    borderRadius: radius.md,
    paddingHorizontal: 12,
    paddingVertical: 8,
    minHeight: 40,
    justifyContent: 'center',
    alignItems: 'center',
  },
  tabItemSelected: {
    borderColor: color.primary,
    backgroundColor: color.primaryPale,
  },
  tabText: {
    fontFamily: typography.font,
    fontSize: 12,
    fontWeight: '600',
    color: color.inkSecondary,
  },
  tabTextSelected: {
    color: color.primary,
    fontWeight: '700',
  },
  snapshotCard: {
    padding: 16,
    marginBottom: 10,
  },
  statsGrid: {
    flexDirection: 'row',
    justifyContent: 'space-between',
  },
  statCell: {
    alignItems: 'center',
    flex: 1,
  },
  statVal: {
    fontFamily: typography.font,
    fontSize: 22,
    fontWeight: '800',
    color: color.primary,
  },
  statLabel: {
    fontFamily: typography.font,
    fontSize: 11,
    color: color.inkMuted,
    marginTop: 2,
  },
  planCard: {
    padding: 14,
    gap: 6,
    marginBottom: 8,
  },
  planHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  planTaskCount: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
  },
  planTitle: {
    fontFamily: typography.font,
    fontSize: 15,
    fontWeight: '700',
    color: color.ink,
    marginTop: 2,
  },
});
