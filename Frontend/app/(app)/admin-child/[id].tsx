import React, { useMemo, useState } from 'react';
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
  type AssessmentRecord,
  type Child,
  type DietPlan,
  type HomePlan,
  type Session,
} from '../../../src/data/domain';
import {
  Button,
  Card,
  EmptyState,
  Labeled,
  LoadState,
  PageHeader,
  RecordRow,
  Screen,
  SectionHeader,
  Tag,
} from '../../../src/components/Ui';
import {
  buildAssessmentTrajectory,
  DomainBarChart,
  DomainDetailSheet,
  formatAssessmentTypeLabel,
  InteractiveTrendChart,
} from '../../../src/components/analytics';
import {
  isValidObjectId,
  summarizeAssessmentComparison,
  type AssessmentDomainComparisonRow,
} from '../../../src/components/child/helpers';
import { useSafeBack } from '../../../src/navigation/back';
import { borders, colors, radius, space, typography, typographyStyles } from '../../../src/theme/tokens';

const TABS = ['Overview', 'Progress', 'Plans', 'History & Alerts'] as const;
type OversightTab = (typeof TABS)[number];

async function maybe<T>(call: () => Promise<T>): Promise<T | null> {
  return call().catch((e) => {
    if (e instanceof ApiError && e.status === 404) return null;
    throw e;
  });
}

/**
 * Facility Head Comprehensive Clinical Oversight Report (`/(app)/admin-child/[id]`).
 * Strictly scoped to `center_head`; migrated to Step 02/07 clinical tokens and interactive charts.
 */
export default function CentreChildClinicalReport() {
  const router = useRouter();
  const goBack = useSafeBack();
  const params = useLocalSearchParams<{ id?: string | string[] }>();
  const raw = Array.isArray(params.id) ? params.id[0] : params.id;
  const id = typeof raw === 'string' && isValidObjectId(raw) ? raw.trim() : '';

  const { state } = useAuth();
  const role = state.user?.role;
  const allowed = role === 'center_head';

  const [tab, setTab] = useState<OversightTab>('Overview');
  const [selectedDomain, setSelectedDomain] = useState<AssessmentDomainComparisonRow | null>(null);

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
  const assessments = useRemote<AssessmentRecord[]>(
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

  const trajectory = useMemo(
    () => buildAssessmentTrajectory(assessments.data, 'all'),
    [assessments.data]
  );
  const assessmentSummary = useMemo(
    () => summarizeAssessmentComparison(assessments.data),
    [assessments.data]
  );

  if (!allowed) {
    return (
      <Screen>
        <PageHeader title="Clinical Oversight" subtitle="Centre Head Required" onBack={goBack} />
        <EmptyState
          icon="shield"
          title="Centre Head Access Required"
          detail="Facility oversight clinical summaries are restricted to centre administrators."
        />
      </Screen>
    );
  }

  if (!id) {
    return (
      <Screen>
        <PageHeader title="Clinical Oversight" subtitle="Invalid Record" onBack={goBack} />
        <EmptyState
          icon="alert-circle"
          title="Patient Record Missing"
          detail="No valid child identifier provided."
        />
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
      <PageHeader
        title={child.data?.name || 'Child Clinical Summary'}
        subtitle="Facility Administrative Oversight"
        onBack={goBack}
      />

      <LoadState loading={child.loading} error={child.error} retry={() => void child.reload()}>
        {child.data ? (
          <Card variant="clinical" style={localStyles.patientCard}>
            <View style={localStyles.patientHeader}>
              <View style={{ flex: 1, minWidth: 0 }}>
                <Text style={localStyles.patientName}>{child.data.name}</Text>
                <Text style={localStyles.patientSub}>
                  Age: {childAge(child.data) === null ? 'Not recorded' : `${childAge(child.data)} years`} · Record ID: {child.data._id.slice(-6)}
                </Text>
              </View>
              <Tag
                tone={
                  child.data.severity === 'severe'
                    ? 'red'
                    : child.data.severity === 'moderate'
                      ? 'amber'
                      : 'teal'
                }
                size="compact"
              >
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
          </Card>
        ) : null}
      </LoadState>

      {/* Oversight Section Tabs */}
      <View style={localStyles.tabStrip}>
        {TABS.map((value) => {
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

      {tab === 'Overview' ? (
        <View style={localStyles.tabStack}>
          <SectionHeader title="Facility Care Snapshot" />
          <LoadState
            loading={sessions.loading || alerts.loading || assessments.loading}
            error={sessions.error || alerts.error || assessments.error || summaryError}
            retry={refresh}
          >
            {summary ? (
              <Card variant="standard" style={localStyles.snapshotCard}>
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
                    <Text
                      style={[
                        localStyles.statVal,
                        summary.alertCount > 0 && { color: colors.error },
                      ]}
                    >
                      {summary.alertCount}
                    </Text>
                    <Text style={localStyles.statLabel}>Alerts</Text>
                  </View>
                </View>
              </Card>
            ) : null}
          </LoadState>

          <Button
            label="Open Clinical AI Decision Support"
            variant="primary"
            onPress={() => router.push({ pathname: '/(app)/workspace', params: { childId: id } })}
          />
          <Button
            label="Open Clinical Progress Report"
            variant="secondary"
            leadingIcon="activity"
            onPress={() => router.push({ pathname: '/(app)/report/[id]', params: { id } })}
          />
        </View>
      ) : null}

      {tab === 'Progress' ? (
        <View style={localStyles.tabStack}>
          <SectionHeader title="Developmental Assessments" count={assessments.data?.length} />
          <LoadState
            loading={assessments.loading}
            error={assessments.error}
            retry={() => void assessments.reload()}
          >
            {trajectory.points.length >= 2 ? (
              <InteractiveTrendChart
                title="Composite Score Trajectory (0–100%)"
                subtitle="Evaluated developmental trend across completed records"
                points={trajectory.points.map((pt, idx) => ({
                  id: pt.assessmentId || `adm-${idx}`,
                  shortLabel: pt.shortDate,
                  fullLabel: `${pt.shortDate} · ${pt.typeLabel}`,
                  value: pt.scorePct,
                  meta: `${pt.measuredCount}/15 domains evaluated`,
                }))}
                minValue={0}
                maxValue={100}
                unit="%"
                strokeColor={colors.primary}
              />
            ) : null}

            {assessmentSummary.latest ? (
              <Card variant="standard">
                <DomainBarChart
                  rows={assessmentSummary.domainRows}
                  onSelectDomain={(row) => setSelectedDomain(row)}
                />
              </Card>
            ) : null}

            {assessments.data?.length ? (
              <View style={localStyles.listGap}>
                {assessments.data.map((a, i) => {
                  const aid = recordId(a);
                  return (
                    <Card key={aid || i} variant="standard">
                      <RecordRow
                        title={formatAssessmentTypeLabel(a.type)}
                        description={`${String(a.date ?? a.created_at ?? '').slice(0, 10)}${typeof a.overall_score_pct === 'number' ? ` · ${Math.round(a.overall_score_pct)}%` : ''}`}
                        right={aid ? 'View' : undefined}
                        onPress={
                          aid
                            ? () =>
                                router.push({
                                  pathname: '/(app)/assessment/[id]',
                                  params: { id: aid },
                                })
                            : undefined
                        }
                      />
                    </Card>
                  );
                })}
              </View>
            ) : (
              <EmptyState
                icon="file-text"
                title="No Assessments Recorded"
                detail="No standardized developmental evaluations have been conducted yet."
              />
            )}
          </LoadState>
        </View>
      ) : null}

      {tab === 'Plans' ? (
        <View style={localStyles.tabStack}>
          <SectionHeader title="Active Care Plans" />
          <LoadState loading={home.loading} error={home.error} retry={() => void home.reload()}>
            {home.data ? (
              <Card variant="standard" style={localStyles.planCard}>
                <View style={localStyles.planHeader}>
                  <Tag tone="teal" size="compact">
                    Active Home Plan
                  </Tag>
                  <Text style={localStyles.planTaskCount}>
                    {home.data.tasks?.length ?? 0} daily activities
                  </Text>
                </View>
                <Text style={localStyles.planTitle}>{home.data.title}</Text>
              </Card>
            ) : (
              <EmptyState icon="home" title="No Active Home Plan" />
            )}
          </LoadState>

          <LoadState loading={diet.loading} error={diet.error} retry={() => void diet.reload()}>
            {diet.data ? (
              <Card variant="standard" style={localStyles.planCard}>
                <View style={localStyles.planHeader}>
                  <Tag tone="blue" size="compact">
                    Active Diet Chart
                  </Tag>
                  <Text style={localStyles.planTaskCount}>
                    {diet.data.meals?.length ?? 0} planned meals
                  </Text>
                </View>
                <Text style={localStyles.planTitle}>{diet.data.title ?? 'Pediatric Diet Plan'}</Text>
              </Card>
            ) : (
              <EmptyState icon="diet" title="No Active Diet Chart" />
            )}
          </LoadState>
        </View>
      ) : null}

      {tab === 'History & Alerts' ? (
        <View style={localStyles.tabStack}>
          <SectionHeader title="Session History" count={sessions.data?.length} />
          <LoadState loading={sessions.loading} error={sessions.error} retry={() => void sessions.reload()}>
            {sessions.data?.length ? (
              <View style={localStyles.listGap}>
                {sessions.data.map((item) => (
                  <Card key={item._id} variant="standard">
                    <RecordRow
                      title={item.therapy_type ?? item.session_type ?? 'Therapy session'}
                      description={`${item.status ?? 'Status unknown'} · ${sessionCentreDate(item)}`}
                      right="Details"
                      onPress={() =>
                        router.push({ pathname: '/(app)/session/[id]', params: { id: item._id } })
                      }
                    />
                  </Card>
                ))}
              </View>
            ) : (
              <EmptyState icon="calendar" title="No Sessions Found" />
            )}
          </LoadState>

          <SectionHeader title="Clinical Alerts" count={alerts.data?.length} />
          <LoadState loading={alerts.loading} error={alerts.error} retry={() => void alerts.reload()}>
            {alerts.data?.length ? (
              <View style={localStyles.listGap}>
                {alerts.data.map((a, i) => (
                  <Card key={recordId(a) || i} variant="standard">
                    <RecordRow
                      title={String(a.type ?? a.title ?? 'Clinical Alert')}
                      description={String(a.status ?? a.severity ?? 'Active alert')}
                    />
                  </Card>
                ))}
              </View>
            ) : (
              <EmptyState
                icon="check-circle"
                title="No Active Alerts"
                detail="No clinical safety alerts registered."
              />
            )}
          </LoadState>
        </View>
      ) : null}

      <View style={localStyles.refreshWrap}>
        <Button label="Refresh All Records" variant="outline" onPress={refresh} />
      </View>

      <DomainDetailSheet
        visible={Boolean(selectedDomain)}
        onClose={() => setSelectedDomain(null)}
        domainRow={selectedDomain}
        record={assessmentSummary.latest}
        assessments={assessments.data}
        role={role}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  patientCard: {
    gap: space.sm,
    marginBottom: space.md,
  },
  patientHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  patientName: {
    ...typographyStyles.pageTitle,
    color: colors.primary,
  },
  patientSub: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    marginTop: 2,
  },
  metaGrid: {
    paddingTop: space.xs,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
  tabStrip: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 6,
    marginBottom: space.md,
  },
  tabItem: {
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surface,
    borderRadius: radius.md,
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
    minHeight: 38,
    justifyContent: 'center',
    alignItems: 'center',
  },
  tabItemSelected: {
    borderColor: colors.primary,
    backgroundColor: colors.primaryPale,
  },
  tabText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
  },
  tabTextSelected: {
    color: colors.primary,
    fontWeight: typography.weight.bold,
  },
  tabStack: {
    gap: space.md,
  },
  snapshotCard: {
    paddingVertical: space.md,
  },
  statsGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'space-between',
    gap: space.sm,
  },
  statCell: {
    alignItems: 'center',
    flex: 1,
    minWidth: 64,
  },
  statVal: {
    ...typographyStyles.numericData,
    fontSize: typography.size.titleMd,
    color: colors.primary,
  },
  statLabel: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textMuted,
    marginTop: 2,
  },
  listGap: {
    gap: space.xs,
  },
  planCard: {
    gap: space.xs,
  },
  planHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.xs,
  },
  planTaskCount: {
    ...typographyStyles.caption,
    color: colors.textMuted,
  },
  planTitle: {
    ...typographyStyles.cardTitle,
    marginTop: 2,
  },
  refreshWrap: {
    marginTop: space.md,
    marginBottom: space.xl,
  },
});
