import React, { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import {
  borders,
  colors,
  radius,
  space,
  typography,
  typographyStyles,
} from '../theme/tokens';
import {
  Button,
  Card,
  EmptyState,
  LoadState,
  NoticeBanner,
  ProgressIndicator,
  SectionHeader,
  Tag,
} from './Ui';
import type {
  AssessmentRecord,
  Child,
  ChildSnapshot,
  ClinicalReview,
  GoalItem,
  Role,
  Session,
} from '../data/domain';
import { recordId, sessionCentreDate } from '../data/domain';
import { data } from '../data/repositories';
import { parseProgressReport } from '../api/progressReports';
import { useRemote } from '../hooks/useRemote';
import { ApiError } from '../api/client';
import {
  extractSessionScorePoints,
  getProgressPeriodRange,
  getRiskVisual,
  summarizeAssessmentComparison,
  type AssessmentDomainComparisonRow,
  type ProgressPeriodKey,
} from './child/helpers';
import {
  aggregateMonthlyProgress,
  buildAssessmentTrajectory,
  buildClinicalTimeline,
  CLINICAL_SCALE_GUIDE,
  ClinicalTimelineCard,
  DomainBarChart,
  DomainDetailSheet,
  formatAssessmentTypeLabel,
  InteractiveTrendChart,
  isTimestampWithinPeriod,
  ProgressRing,
} from './analytics';

function optional404<T>(fn: () => Promise<T>): Promise<T | null> {
  return fn().catch((err: unknown) => {
    if (err instanceof ApiError && err.status === 404) return null;
    throw err;
  });
}

const PERIOD_OPTIONS: readonly { key: ProgressPeriodKey; label: string }[] = [
  { key: '7d', label: '7D' },
  { key: '30d', label: '30D' },
  { key: '90d', label: '90D' },
  { key: '180d', label: '6M' },
  { key: 'all', label: 'All' },
];

type SessionMetricKey = 'overall' | 'attention' | 'communication' | 'motor' | 'behavior';

const SESSION_METRICS: readonly {
  key: SessionMetricKey;
  label: string;
  title: string;
  stroke: string;
}[] = [
  { key: 'overall', label: 'Composite', title: 'Session Composite Average', stroke: colors.primary },
  { key: 'attention', label: 'Attention', title: 'Attention & Focus Rating', stroke: colors.accent },
  { key: 'communication', label: 'Comm.', title: 'Speech & Communication Rating', stroke: colors.info },
  { key: 'motor', label: 'Motor', title: 'Gross & Fine Motor Rating', stroke: colors.warning },
  { key: 'behavior', label: 'Behavior', title: 'Behavioral Regulation Rating', stroke: colors.clinicalCategory },
];

export function ChildProgressTab({
  child,
  role,
  snapshot,
  goals: suppliedGoals,
}: {
  child: Child;
  role?: Role | string;
  snapshot?: ChildSnapshot | null;
  goals?: GoalItem[] | null;
}) {
  const router = useRouter();
  const childId = recordId(child);
  const [period, setPeriod] = useState<ProgressPeriodKey>('30d');
  const [selectedMetric, setSelectedMetric] = useState<SessionMetricKey>('overall');
  const [cadenceView, setCadenceView] = useState<'weekly' | 'monthly'>('weekly');
  const [showAllDomains, setShowAllDomains] = useState(false);
  const [inspectedDomain, setInspectedDomain] = useState<AssessmentDomainComparisonRow | null>(null);

  const range = useMemo(() => getProgressPeriodRange(period), [period]);

  const sessions = useRemote<Session[]>(() => data.sessions.list(childId), [childId]);
  const progressReport = useRemote<Record<string, unknown>>(
    () => data.reports.progress(childId, range.from, range.to),
    [childId, range.from, range.to]
  );
  const assessments = useRemote<AssessmentRecord[]>(
    () => data.care.assessment(childId),
    [childId]
  );
  const parentProgress = useRemote<Record<string, unknown> | null>(
    () => (role === 'parent' ? optional404(() => data.care.progress(childId)) : Promise.resolve(null)),
    [childId, role]
  );
  const goalsQuery = useRemote<GoalItem[]>(
    () => (suppliedGoals ? Promise.resolve(suppliedGoals) : data.care.goals(childId)),
    [childId, suppliedGoals]
  );
  const reviews = useRemote<ClinicalReview[]>(
    () => optional404(() => data.reviews.list(childId)).then((rows) => rows ?? []),
    [childId]
  );

  const parsedReport = useMemo(() => {
    if (!progressReport.data) return null;
    try {
      return parseProgressReport(progressReport.data, childId);
    } catch {
      return null;
    }
  }, [progressReport.data, childId]);

  const allScorePoints = useMemo(
    () => extractSessionScorePoints(sessions.data, role),
    [sessions.data, role]
  );

  const scorePoints = useMemo(() => {
    if (period === 'all') return allScorePoints;
    const sessionLookup = new Map<string, Session>();
    for (const s of sessions.data ?? []) {
      sessionLookup.set(recordId(s), s);
    }
    return allScorePoints.filter((pt) => {
      const src = sessionLookup.get(pt.sessionId);
      const rawDate = src?.scheduled_at_utc || src?.scheduled_at || src?.date || pt.date;
      return isTimestampWithinPeriod(rawDate, period);
    });
  }, [allScorePoints, sessions.data, period]);

  const latestPoint = allScorePoints.length ? allScorePoints[allScorePoints.length - 1] ?? null : null;
  const latestSession = useMemo(() => {
    if (!latestPoint) return null;
    return (sessions.data ?? []).find((s) => recordId(s) === latestPoint.sessionId) ?? null;
  }, [sessions.data, latestPoint]);

  const assessmentSummary = useMemo(
    () => summarizeAssessmentComparison(assessments.data, parentProgress.data),
    [assessments.data, parentProgress.data]
  );
  const assessmentTrajectory = useMemo(
    () => buildAssessmentTrajectory(assessments.data, 'all'),
    [assessments.data]
  );
  const measuredDomains = useMemo(
    () => assessmentSummary.domainRows.filter((d) => d.latestPct !== null || d.previousPct !== null),
    [assessmentSummary.domainRows]
  );

  const goalsList = suppliedGoals ?? goalsQuery.data ?? [];
  const visibleGoals = useMemo(
    () =>
      role === 'parent'
        ? goalsList.filter((g) => g.status !== 'proposed' && g.status !== 'archived')
        : goalsList,
    [goalsList, role]
  );
  const activeGoals = visibleGoals.filter((g) => g.status === 'active' || g.status === 'accepted').length;
  const completedGoals = visibleGoals.filter((g) => g.status === 'completed').length;
  const goalCompletionPct =
    visibleGoals.length > 0 ? Math.round((completedGoals / visibleGoals.length) * 100) : null;

  const sessionCompletionPct =
    parsedReport && parsedReport.totalSessions > 0
      ? Math.round((parsedReport.completedSessions / parsedReport.totalSessions) * 100)
      : null;

  const monthlyBuckets = useMemo(
    () => (parsedReport ? aggregateMonthlyProgress(parsedReport.weeks, assessments.data) : []),
    [parsedReport, assessments.data]
  );

  const timelineEntries = useMemo(
    () =>
      buildClinicalTimeline({
        role,
        period,
        sessions: sessions.data,
        assessments: assessments.data,
        goals: visibleGoals,
        reviews: reviews.data,
      }),
    [role, period, sessions.data, assessments.data, visibleGoals, reviews.data]
  );

  const activeMetricConfig =
    SESSION_METRICS.find((m) => m.key === selectedMetric) ?? SESSION_METRICS[0]!;

  const chartPoints = useMemo(() => {
    const out: {
      id: string;
      shortLabel: string;
      fullLabel: string;
      value: number;
      meta?: string;
    }[] = [];
    for (const pt of scorePoints) {
      const val = pt[selectedMetric];
      if (val === null) continue;
      out.push({
        id: pt.sessionId,
        shortLabel: pt.shortDate,
        fullLabel: pt.date,
        value: val,
        meta: pt.mood ? `Mood: ${pt.mood}` : 'Completed therapy session',
      });
    }
    return out;
  }, [scorePoints, selectedMetric]);

  const isLoading =
    (sessions.loading && !sessions.data) ||
    (progressReport.loading && !progressReport.data) ||
    (assessments.loading && !assessments.data);

  const hasAnyProgress =
    allScorePoints.length > 0 ||
    Boolean(assessmentSummary.latest) ||
    Boolean(snapshot && snapshot.metrics.completed_sessions > 0) ||
    (parsedReport ? parsedReport.totalLogged > 0 || parsedReport.completedSessions > 0 : false) ||
    timelineEntries.length > 0;

  return (
    <View style={tabStyles.container}>
      {/* Period Selector */}
      <View style={tabStyles.periodRow}>
        <Text style={tabStyles.periodTitle}>Reporting Window: {range.label}</Text>
        <View style={tabStyles.periodPills}>
          {PERIOD_OPTIONS.map((opt) => {
            const selected = opt.key === period;
            return (
              <Pressable
                key={opt.key}
                accessibilityRole="button"
                accessibilityState={{ selected }}
                onPress={() => setPeriod(opt.key)}
                style={[tabStyles.periodPill, selected && tabStyles.periodPillActive]}
              >
                <Text style={[tabStyles.periodText, selected && tabStyles.periodTextActive]}>
                  {opt.label}
                </Text>
              </Pressable>
            );
          })}
        </View>
      </View>

      <LoadState
        loading={isLoading}
        error={sessions.error || progressReport.error || assessments.error}
        retry={() =>
          void Promise.allSettled([
            sessions.reload(),
            progressReport.reload(),
            assessments.reload(),
            reviews.reload(),
          ])
        }
      >
        {!hasAnyProgress ? (
          <View style={{ gap: space.md }}>
            <EmptyState
              title="No clinical progress recorded yet"
              detail="Developmental trajectories, domain scores, and verified home adherence will appear here once sessions or assessments are logged."
              icon="activity"
            />
            <Button
              label="Open Clinical Progress Report"
              variant="secondary"
              leadingIcon="file-text"
              onPress={() => router.push({ pathname: '/(app)/report/[id]', params: { id: childId } })}
            />
          </View>
        ) : (
          <>
            {/* 1. Engagement, Attendance & Goal Completion Rings */}
            <SectionHeader title="Adherence & Milestone Engagement" />
            <Card variant="clinical" style={tabStyles.sectionCard}>
              <View style={tabStyles.ringsRow}>
                <ProgressRing
                  percentage={parsedReport ? parsedReport.compliancePct : null}
                  label="Verified Activity"
                  caption={
                    parsedReport
                      ? `${parsedReport.approvedLogged}/${parsedReport.totalLogged} approved`
                      : 'Window logs'
                  }
                  tone={
                    parsedReport && parsedReport.compliancePct >= 75
                      ? 'teal'
                      : parsedReport && parsedReport.compliancePct >= 45
                        ? 'blue'
                        : 'amber'
                  }
                />
                <ProgressRing
                  percentage={sessionCompletionPct}
                  label="Period Sessions"
                  caption={
                    parsedReport
                      ? `${parsedReport.completedSessions}/${parsedReport.totalSessions} completed`
                      : 'No sessions'
                  }
                  tone="blue"
                />
                <ProgressRing
                  percentage={goalCompletionPct}
                  label="Goals Achieved"
                  caption={
                    visibleGoals.length > 0
                      ? `${completedGoals}/${visibleGoals.length} · ${activeGoals} active`
                      : 'No active goals'
                  }
                  tone="purple"
                />
              </View>

              {snapshot ? (
                <View style={tabStyles.cumulativeBox}>
                  <Text style={tabStyles.cumulativeLabel}>
                    Cumulative Care Record Adherence
                  </Text>
                  <View style={tabStyles.barsStack}>
                    <ProgressIndicator
                      label="Home Plan Adherence (All-Time)"
                      value={snapshot.metrics.home_plan_pct}
                      tone="teal"
                    />
                    <ProgressIndicator
                      label="Diet Plan Adherence (All-Time)"
                      value={snapshot.metrics.diet_plan_pct}
                      tone="primary"
                    />
                    <ProgressIndicator
                      label="Cumulative Session Attendance"
                      value={snapshot.metrics.attendance_pct}
                      tone="success"
                    />
                  </View>
                </View>
              ) : null}
            </Card>

            {/* 2. Latest Session Ratings (0-10 Scale) */}
            {latestPoint && latestSession ? (
              <>
                <SectionHeader title="Latest Therapy Session (0–10 Scale)" />
                <Card variant="standard" style={tabStyles.sectionCard}>
                  <View style={tabStyles.latestHeader}>
                    <View style={{ flex: 1 }}>
                      <Text style={tabStyles.latestDate}>{sessionCentreDate(latestSession)}</Text>
                      <Text style={tabStyles.latestSubtitle}>
                        {(latestSession.therapy_type || latestSession.type || 'Therapy Session').replace(
                          /_/g,
                          ' '
                        )}
                      </Text>
                    </View>
                    {latestPoint.mood ? (
                      <Tag tone="teal" size="compact">
                        Mood: {latestPoint.mood}
                      </Tag>
                    ) : null}
                  </View>

                  <View style={tabStyles.scoreGrid}>
                    <ScoreTile label="Overall" val={latestPoint.overall} color={colors.primary} />
                    <ScoreTile label="Attention" val={latestPoint.attention} color={colors.accent} />
                    <ScoreTile label="Comm." val={latestPoint.communication} color={colors.info} />
                    <ScoreTile label="Motor" val={latestPoint.motor} color={colors.warning} />
                    <ScoreTile label="Behavior" val={latestPoint.behavior} color={colors.clinicalCategory} />
                  </View>

                  {role !== 'parent' &&
                  typeof latestSession.notes?.progress_log === 'string' &&
                  latestSession.notes.progress_log.trim() ? (
                    <View style={tabStyles.privateLogBox}>
                      <Text style={tabStyles.privateLogTitle}>Clinician Progress Observation</Text>
                      <Text style={tabStyles.privateLogText}>{latestSession.notes.progress_log}</Text>
                    </View>
                  ) : null}
                </Card>
              </>
            ) : null}

            {/* 3. Interactive Session Trajectory (0-10) */}
            {allScorePoints.length > 0 ? (
              <>
                <SectionHeader title="Session Rating Trajectory" count={scorePoints.length} />
                <View style={tabStyles.chipSelectorRow}>
                  {SESSION_METRICS.map((m) => {
                    const selected = m.key === selectedMetric;
                    return (
                      <Pressable
                        key={m.key}
                        accessibilityRole="button"
                        accessibilityState={{ selected }}
                        onPress={() => setSelectedMetric(m.key)}
                        style={[tabStyles.metricPill, selected && tabStyles.metricPillActive]}
                      >
                        <Text
                          style={[
                            tabStyles.metricPillText,
                            selected && tabStyles.metricPillTextActive,
                          ]}
                        >
                          {m.label}
                        </Text>
                      </Pressable>
                    );
                  })}
                </View>

                <InteractiveTrendChart
                  title={activeMetricConfig.title}
                  subtitle={`${range.label} · Tap any session chip to inspect date & rating`}
                  points={chartPoints}
                  minValue={0}
                  maxValue={10}
                  decimals={1}
                  unit=" / 10"
                  strokeColor={activeMetricConfig.stroke}
                  scaleNote={CLINICAL_SCALE_GUIDE.sessionDetail}
                  emptyTitle={`No Multi-Session ${activeMetricConfig.label} Trend in ${range.label}`}
                  emptyDetail="Switch reporting window or record a second rated session to chart directionality."
                />
              </>
            ) : null}

            {/* 4. Weekly & Monthly Rollup */}
            {parsedReport && parsedReport.weeks.length > 0 ? (
              <>
                <View style={tabStyles.cadenceHeaderRow}>
                  <SectionHeader
                    title={cadenceView === 'weekly' ? 'Weekly Summary' : 'Monthly Summary'}
                    count={cadenceView === 'weekly' ? parsedReport.weeks.length : monthlyBuckets.length}
                  />
                  <View style={tabStyles.cadencePills}>
                    {(['weekly', 'monthly'] as const).map((mode) => {
                      const active = cadenceView === mode;
                      return (
                        <Pressable
                          key={mode}
                          accessibilityRole="button"
                          accessibilityState={{ selected: active }}
                          onPress={() => setCadenceView(mode)}
                          style={[tabStyles.periodPill, active && tabStyles.periodPillActive]}
                        >
                          <Text style={[tabStyles.periodText, active && tabStyles.periodTextActive]}>
                            {mode === 'weekly' ? 'Weekly' : 'Monthly'}
                          </Text>
                        </Pressable>
                      );
                    })}
                  </View>
                </View>

                {cadenceView === 'weekly' ? (
                  parsedReport.weeks.slice(-6).reverse().map((w) => (
                    <Card key={`${w.year}-${w.week}`} variant="standard" style={tabStyles.rollupCard}>
                      <View style={tabStyles.rollupHeader}>
                        <Text style={tabStyles.rollupTitle}>{w.label}</Text>
                        <Tag tone={w.completed > 0 ? 'green' : 'neutral'} size="compact">
                          {w.completed} / {w.total} sessions
                        </Tag>
                      </View>
                      <View style={tabStyles.rollupStatsRow}>
                        <Text style={tabStyles.rollupStat}>
                          Avg: {w.avgOverall !== null ? `${w.avgOverall.toFixed(1)}/10` : '—'}
                        </Text>
                        <Text style={tabStyles.rollupStat}>
                          Att: {w.avgAttention !== null ? w.avgAttention.toFixed(1) : '—'}
                        </Text>
                        <Text style={tabStyles.rollupStat}>
                          Com: {w.avgCommunication !== null ? w.avgCommunication.toFixed(1) : '—'}
                        </Text>
                        <Text style={tabStyles.rollupStat}>
                          Mot: {w.avgMotor !== null ? w.avgMotor.toFixed(1) : '—'}
                        </Text>
                        <Text style={tabStyles.rollupStat}>
                          Beh: {w.avgBehavior !== null ? w.avgBehavior.toFixed(1) : '—'}
                        </Text>
                      </View>
                    </Card>
                  ))
                ) : (
                  monthlyBuckets.slice().reverse().map((m) => (
                    <Card key={m.monthKey} variant="standard" style={tabStyles.rollupCard}>
                      <View style={tabStyles.rollupHeader}>
                        <Text style={tabStyles.rollupTitle}>{m.monthLabel}</Text>
                        <View style={{ flexDirection: 'row', gap: 6, flexWrap: 'wrap' }}>
                          <Tag tone="blue" size="compact">
                            {m.completedSessions}/{m.totalSessions} sessions
                          </Tag>
                          {m.assessmentCount > 0 ? (
                            <Tag tone="teal" size="compact">
                              {m.latestAssessmentScorePct !== null
                                ? `Eval ${m.latestAssessmentScorePct}%`
                                : `${m.assessmentCount} eval`}
                            </Tag>
                          ) : null}
                        </View>
                      </View>
                      <View style={tabStyles.rollupStatsRow}>
                        <Text style={tabStyles.rollupStat}>
                          Attendance: {m.attendancePct !== null ? `${m.attendancePct}%` : '—'}
                        </Text>
                        <Text style={tabStyles.rollupStat}>
                          Session Mean: {m.avgOverall !== null ? `${m.avgOverall.toFixed(1)} / 10` : '—'}
                        </Text>
                      </View>
                    </Card>
                  ))
                )}
              </>
            ) : null}

            {/* 5. 15-Domain Clinical Assessment Comparison & Trend */}
            {assessmentSummary.latest ? (
              <>
                <SectionHeader
                  title="Clinical Assessment Domain Breakdown"
                  count={measuredDomains.length}
                />

                {assessmentTrajectory.points.length >= 2 ? (
                  <InteractiveTrendChart
                    title="Assessment Composite Progression (0–100%)"
                    subtitle="Normalized item composite across completed evaluations"
                    points={assessmentTrajectory.points.map((pt, idx) => ({
                      id: pt.assessmentId || `ass-pt-${idx}`,
                      shortLabel: pt.shortDate,
                      fullLabel: `${pt.shortDate} · ${pt.typeLabel}`,
                      value: pt.scorePct,
                      meta: `${pt.measuredCount}/15 domains evaluated`,
                    }))}
                    minValue={0}
                    maxValue={100}
                    unit="%"
                    strokeColor={colors.accent}
                    scaleNote={CLINICAL_SCALE_GUIDE.proxyDqNote}
                  />
                ) : null}

                <Card variant="standard" style={tabStyles.sectionCard}>
                  <View style={tabStyles.assessmentHeader}>
                    <View style={{ flex: 1 }}>
                      <Text style={tabStyles.assessmentTitle}>
                        {formatAssessmentTypeLabel(assessmentSummary.latest.type)}
                      </Text>
                      <Text style={tabStyles.assessmentDate}>
                        Recorded{' '}
                        {String(
                          assessmentSummary.latest.date || assessmentSummary.latest.created_at || ''
                        ).slice(0, 10)}
                        {assessmentSummary.latestScore !== null
                          ? ` · Composite ${assessmentSummary.latestScore}%`
                          : ''}
                      </Text>
                    </View>
                    <Tag tone={getRiskVisual(assessmentSummary.latest.risk_level).tone} size="compact">
                      {getRiskVisual(assessmentSummary.latest.risk_level).label}
                    </Tag>
                  </View>

                  {assessmentSummary.previous ? (
                    <View style={{ marginBottom: space.md }}>
                      <NoticeBanner
                        tone="info"
                        title="Previous Evaluation Marker"
                        message={
                          assessmentSummary.overallDelta !== null
                            ? `Composite shifted ${assessmentSummary.overallDelta >= 0 ? '+' : ''}${assessmentSummary.overallDelta}% compared to ${String(assessmentSummary.previous.date || assessmentSummary.previous.created_at || '').slice(0, 10)}. Dark bar tick marks prior domain percentage.`
                            : `Comparing measured domains against ${String(assessmentSummary.previous.date || assessmentSummary.previous.created_at || '').slice(0, 10)}.`
                        }
                      />
                    </View>
                  ) : null}

                  {measuredDomains.length > 0 ? (
                    <>
                      <Text style={tabStyles.domainTapHint}>
                        Tap any domain bar to view scoring rules and domain progression.
                      </Text>
                      <DomainBarChart
                        rows={assessmentSummary.domainRows}
                        showUnmeasured={showAllDomains}
                        onSelectDomain={(row) => setInspectedDomain(row)}
                      />

                      {measuredDomains.length < assessmentSummary.domainRows.length ? (
                        <Pressable
                          accessibilityRole="button"
                          onPress={() => setShowAllDomains((prev) => !prev)}
                          style={tabStyles.unmeasuredToggle}
                        >
                          <Text style={tabStyles.unmeasuredToggleText}>
                            {showAllDomains
                              ? 'Hide unmeasured domains'
                              : `Show all ${assessmentSummary.domainRows.length} cataloged domains (${assessmentSummary.domainRows.length - measuredDomains.length} unmeasured)`}
                          </Text>
                        </Pressable>
                      ) : null}
                    </>
                  ) : (
                    <Text style={tabStyles.unmeasuredNote}>
                      Domain breakdown scores are not populated on this assessment record yet.
                    </Text>
                  )}

                  {recordId(assessmentSummary.latest) ? (
                    <View style={{ marginTop: space.md }}>
                      <Button
                        label="Open Full Assessment Analytics"
                        variant="secondary"
                        size="small"
                        leadingIcon="file-text"
                        fullWidth={false}
                        onPress={() =>
                          router.push({
                            pathname: '/(app)/assessment/[id]',
                            params: { id: recordId(assessmentSummary.latest!) },
                          })
                        }
                      />
                    </View>
                  ) : null}
                </Card>
              </>
            ) : null}

            {/* 6. Chronological Clinical & Care Timeline */}
            <SectionHeader title="Clinical & Care Timeline" count={timelineEntries.length} />
            <ClinicalTimelineCard
              entries={timelineEntries}
              onOpenRoute={(target) => {
                if (target.pathname === '/(app)/session/[id]') {
                  router.push({ pathname: '/(app)/session/[id]', params: { id: target.id } });
                } else {
                  router.push({ pathname: '/(app)/assessment/[id]', params: { id: target.id } });
                }
              }}
            />

            {/* 7. Full Clinical Progress Report */}
            <View style={{ marginTop: space.xs }}>
              <Button
                label="Open Full Clinical Progress Report"
                variant="secondary"
                leadingIcon="file-text"
                onPress={() =>
                  router.push({ pathname: '/(app)/report/[id]', params: { id: childId } })
                }
              />
            </View>
          </>
        )}
      </LoadState>

      <DomainDetailSheet
        visible={Boolean(inspectedDomain)}
        onClose={() => setInspectedDomain(null)}
        domainRow={inspectedDomain}
        record={assessmentSummary.latest}
        assessments={assessments.data}
        role={role}
      />
    </View>
  );
}

function ScoreTile({
  label,
  val,
  color: tileColor,
}: {
  label: string;
  val: number | null;
  color: string;
}) {
  return (
    <View style={tabStyles.scoreTile}>
      <Text style={tabStyles.scoreTileLabel}>{label}</Text>
      <Text style={[tabStyles.scoreTileVal, { color: val === null ? colors.textMuted : tileColor }]}>
        {val === null ? '—' : val.toFixed(1)}
      </Text>
      <Text style={tabStyles.scoreTileMax}>/ 10</Text>
    </View>
  );
}

const tabStyles = StyleSheet.create({
  container: {
    paddingBottom: space.xl,
  },
  periodRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    flexWrap: 'wrap',
    gap: space.sm,
    marginBottom: space.md,
  },
  periodTitle: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
  },
  periodPills: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 6,
  },
  periodPill: {
    paddingHorizontal: space.sm,
    paddingVertical: 6,
    borderRadius: radius.full,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surface,
    minHeight: 32,
    justifyContent: 'center',
  },
  periodPillActive: {
    backgroundColor: colors.primary,
    borderColor: colors.primary,
  },
  periodText: {
    fontFamily: typography.fontFamily.semibold,
    fontSize: typography.size.small,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
  },
  periodTextActive: {
    color: colors.primaryForeground,
  },
  sectionCard: {
    marginBottom: space.md,
  },
  ringsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'space-between',
    gap: space.md,
  },
  cumulativeBox: {
    marginTop: space.md,
    paddingTop: space.md,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
    gap: space.sm,
  },
  cumulativeLabel: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
  },
  barsStack: {
    gap: space.md,
  },
  latestHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
    marginBottom: space.md,
  },
  latestDate: {
    ...typographyStyles.cardTitle,
  },
  latestSubtitle: {
    ...typographyStyles.caption,
    marginTop: 2,
    textTransform: 'capitalize',
  },
  scoreGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  scoreTile: {
    flex: 1,
    minWidth: 56,
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    paddingVertical: space.sm,
    paddingHorizontal: space.xs,
    alignItems: 'center',
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  scoreTileLabel: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.medium,
    marginBottom: 2,
  },
  scoreTileVal: {
    ...typographyStyles.numericData,
    fontSize: typography.size.titleSm,
  },
  scoreTileMax: {
    fontSize: typography.size.tiny,
    color: colors.textMuted,
  },
  privateLogBox: {
    marginTop: space.md,
    padding: space.sm,
    backgroundColor: colors.primaryPale,
    borderRadius: radius.sm,
    borderLeftWidth: 3,
    borderLeftColor: colors.primary,
  },
  privateLogTitle: {
    ...typographyStyles.label,
    fontSize: typography.size.tiny,
    color: colors.primary,
    marginBottom: 2,
  },
  privateLogText: {
    ...typographyStyles.body,
  },
  chipSelectorRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 6,
    marginBottom: space.sm,
  },
  metricPill: {
    paddingHorizontal: space.sm,
    paddingVertical: 6,
    borderRadius: radius.full,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surface,
    minHeight: 32,
    justifyContent: 'center',
  },
  metricPillActive: {
    backgroundColor: colors.accent,
    borderColor: colors.accent,
  },
  metricPillText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
  },
  metricPillTextActive: {
    color: colors.accentForeground,
  },
  cadenceHeaderRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  cadencePills: {
    flexDirection: 'row',
    gap: 6,
    marginBottom: space.xs,
  },
  rollupCard: {
    marginBottom: space.xs,
    gap: 6,
  },
  rollupHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  rollupTitle: {
    ...typographyStyles.cardTitle,
  },
  rollupStatsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  rollupStat: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  assessmentHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
    marginBottom: space.md,
  },
  assessmentTitle: {
    ...typographyStyles.cardTitle,
  },
  assessmentDate: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  domainTapHint: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    marginBottom: space.sm,
  },
  unmeasuredToggle: {
    marginTop: space.sm,
    paddingVertical: space.xxs,
    alignSelf: 'flex-start',
  },
  unmeasuredToggleText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.accent,
  },
  unmeasuredNote: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    marginTop: space.xs,
  },
});
