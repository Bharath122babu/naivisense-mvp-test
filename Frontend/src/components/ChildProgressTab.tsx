import React, { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import Svg, { Circle, Line, Path, Text as SvgText } from 'react-native-svg';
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
  type ProgressPeriodKey,
  type SessionScorePoint,
} from './child/helpers';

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
  { key: 'all', label: 'All' },
];

interface TrendProps {
  points: SessionScorePoint[];
  metric: 'overall' | 'attention' | 'communication' | 'motor' | 'behavior';
  title: string;
  strokeColor: string;
  unit?: string;
}

function SparklineChart({ points, metric, title, strokeColor, unit = '/ 10' }: TrendProps) {
  const validPoints = points.filter((p) => p[metric] !== null);
  if (validPoints.length < 2) {
    return (
      <Card variant="information" padding="compact" style={chartStyles.insufficientCard}>
        <Text style={chartStyles.insufficientText}>
          At least 2 recorded sessions needed to plot {title.toLowerCase()} trend.
        </Text>
      </Card>
    );
  }

  const width = 320;
  const height = 120;
  const paddingX = 28;
  const paddingTop = 20;
  const paddingBottom = 26;
  const chartW = width - paddingX * 2;
  const chartH = height - paddingTop - paddingBottom;
  const minVal = 0;
  const maxVal = 10;

  const coords = validPoints.map((p, i) => {
    const val = p[metric] ?? 0;
    const x = paddingX + (i / (validPoints.length - 1)) * chartW;
    const y = paddingTop + chartH - ((val - minVal) / (maxVal - minVal)) * chartH;
    return { x, y, val, label: p.shortDate };
  });

  let pathD = `M ${coords[0]!.x} ${coords[0]!.y}`;
  for (let i = 1; i < coords.length; i++) {
    const prev = coords[i - 1]!;
    const curr = coords[i]!;
    const midX = (prev.x + curr.x) / 2;
    pathD += ` C ${midX} ${prev.y}, ${midX} ${curr.y}, ${curr.x} ${curr.y}`;
  }

  const firstVal = coords[0]!.val;
  const lastVal = coords[coords.length - 1]!.val;
  const delta = lastVal - firstVal;

  return (
    <Card variant="standard" style={chartStyles.chartCard}>
      <View style={chartStyles.chartHeaderRow}>
        <View style={{ flex: 1 }}>
          <Text style={chartStyles.chartTitle}>{title}</Text>
          <Text style={chartStyles.chartSubtitle}>
            Current: {lastVal.toFixed(1)} {unit} ({validPoints.length} sessions)
          </Text>
        </View>
        <Tag tone={delta >= 0 ? 'green' : 'amber'} size="compact">
          {delta >= 0 ? `+${delta.toFixed(1)} pts` : `${delta.toFixed(1)} pts`}
        </Tag>
      </View>

      <Svg width="100%" height={height} viewBox={`0 0 ${width} ${height}`}>
        {[0, 5, 10].map((gridVal) => {
          const y = paddingTop + chartH - ((gridVal - minVal) / (maxVal - minVal)) * chartH;
          return (
            <Line
              key={gridVal}
              x1={paddingX}
              y1={y}
              x2={width - paddingX}
              y2={y}
              stroke={colors.divider}
              strokeWidth={1}
              strokeDasharray="3 3"
            />
          );
        })}

        <Path d={pathD} fill="none" stroke={strokeColor} strokeWidth={2.5} />

        {coords.map((c, idx) => (
          <React.Fragment key={idx}>
            <Circle
              cx={c.x}
              cy={c.y}
              r={4.5}
              fill={colors.surface}
              stroke={strokeColor}
              strokeWidth={2.5}
            />
            <SvgText
              x={c.x}
              y={height - 6}
              fontSize={typography.size.tiny}
              fill={colors.textMuted}
              textAnchor="middle"
              fontWeight={typography.weight.medium}
            >
              {c.label}
            </SvgText>
          </React.Fragment>
        ))}
      </Svg>
    </Card>
  );
}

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

  const parsedReport = useMemo(() => {
    if (!progressReport.data) return null;
    try {
      return parseProgressReport(progressReport.data, childId);
    } catch {
      return null;
    }
  }, [progressReport.data, childId]);

  const scorePoints = useMemo(
    () => extractSessionScorePoints(sessions.data, role),
    [sessions.data, role]
  );

  const latestPoint = scorePoints.length ? scorePoints[scorePoints.length - 1] ?? null : null;
  const latestSession = useMemo(() => {
    if (!latestPoint) return null;
    return (sessions.data ?? []).find((s) => recordId(s) === latestPoint.sessionId) ?? null;
  }, [sessions.data, latestPoint]);

  const assessmentSummary = useMemo(
    () => summarizeAssessmentComparison(assessments.data, parentProgress.data),
    [assessments.data, parentProgress.data]
  );
  const measuredDomains = useMemo(
    () => assessmentSummary.domainRows.filter((d) => d.latestPct !== null || d.previousPct !== null),
    [assessmentSummary.domainRows]
  );

  const goalsList = suppliedGoals ?? goalsQuery.data ?? [];
  const activeGoals = goalsList.filter((g) => g.status === 'active' || g.status === 'accepted').length;
  const completedGoals = goalsList.filter((g) => g.status === 'completed').length;

  const isLoading =
    (sessions.loading && !sessions.data) ||
    (progressReport.loading && !progressReport.data) ||
    (assessments.loading && !assessments.data);

  const hasAnyProgress =
    scorePoints.length > 0 ||
    Boolean(assessmentSummary.latest) ||
    Boolean(snapshot && snapshot.metrics.completed_sessions > 0) ||
    (parsedReport ? parsedReport.totalLogged > 0 || parsedReport.completedSessions > 0 : false);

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
              label="Open 30-Day Milestone Report"
              variant="secondary"
              leadingIcon="file-text"
              onPress={() => router.push({ pathname: '/(app)/report/[id]', params: { id: childId } })}
            />
          </View>
        ) : (
          <>
            {/* 1. Care Snapshot & Period Adherence */}
            <SectionHeader title="Adherence & Attendance Overview" />
            <Card variant="clinical" style={tabStyles.sectionCard}>
              {snapshot ? (
                <View style={tabStyles.barsStack}>
                  <ProgressIndicator
                    label="Home Plan Adherence (Overall)"
                    value={snapshot.metrics.home_plan_pct}
                    tone="teal"
                  />
                  <ProgressIndicator
                    label="Diet Plan Adherence (Overall)"
                    value={snapshot.metrics.diet_plan_pct}
                    tone="primary"
                  />
                  <ProgressIndicator
                    label="Session Attendance"
                    value={snapshot.metrics.attendance_pct}
                    tone="success"
                  />
                </View>
              ) : null}

              {parsedReport ? (
                <View style={[tabStyles.periodStatsBox, snapshot ? { marginTop: space.md } : undefined]}>
                  <View style={tabStyles.periodHeaderRow}>
                    <View style={{ flex: 1 }}>
                      <Text style={tabStyles.periodStatTitle}>
                        Verified Logs ({range.label})
                      </Text>
                      <Text style={tabStyles.periodStatSub}>
                        {parsedReport.approvedLogged} approved of {parsedReport.totalLogged} recorded ·{' '}
                        {parsedReport.completedSessions} of {parsedReport.totalSessions} sessions completed
                      </Text>
                    </View>
                    <Tag tone="teal" size="compact">
                      {Math.round(parsedReport.compliancePct)}%
                    </Tag>
                  </View>
                  <ProgressIndicator
                    value={parsedReport.compliancePct}
                    showPercentage={false}
                    tone={parsedReport.compliancePct >= 75 ? 'teal' : 'primary'}
                  />
                </View>
              ) : null}

              {goalsList.length > 0 ? (
                <View style={tabStyles.goalsStrip}>
                  <Text style={tabStyles.goalsSummaryText}>
                    Goals: {activeGoals} active · {completedGoals} completed ({goalsList.length} total)
                  </Text>
                </View>
              ) : null}
            </Card>

            {/* 2. Latest Session Performance */}
            {latestPoint && latestSession ? (
              <>
                <SectionHeader title="Latest Session Ratings" />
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
                    <ScoreTile label="Attention" val={latestPoint.attention} color={colors.primary} />
                    <ScoreTile label="Comm." val={latestPoint.communication} color={colors.accent} />
                    <ScoreTile label="Motor" val={latestPoint.motor} color={colors.warning} />
                    <ScoreTile label="Behavior" val={latestPoint.behavior} color={colors.info} />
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

            {/* 3. Multi-Session Trend Sparklines */}
            {scorePoints.length >= 2 ? (
              <>
                <SectionHeader title="Session Rating Trajectory" count={scorePoints.length} />
                <SparklineChart
                  points={scorePoints}
                  metric="overall"
                  title="Composite Domain Average"
                  strokeColor={colors.primary}
                />
                <SparklineChart
                  points={scorePoints}
                  metric="attention"
                  title="Attention & Focus"
                  strokeColor={colors.accent}
                />
                <SparklineChart
                  points={scorePoints}
                  metric="communication"
                  title="Speech & Communication"
                  strokeColor={colors.info}
                />
                <SparklineChart
                  points={scorePoints}
                  metric="motor"
                  title="Gross & Fine Motor"
                  strokeColor={colors.warning}
                />
                <SparklineChart
                  points={scorePoints}
                  metric="behavior"
                  title="Behavioral Regulation"
                  strokeColor={colors.clinicalCategory}
                />
              </>
            ) : scorePoints.length === 1 ? (
              <View style={{ marginBottom: space.md }}>
                <NoticeBanner
                  tone="info"
                  title="Baseline Trend Started"
                  message="One session rating is recorded. Trend charts populate automatically once a second session with ratings is completed."
                />
              </View>
            ) : null}

            {/* 4. 15-Domain Clinical Assessment Comparison */}
            {assessmentSummary.latest ? (
              <>
                <SectionHeader
                  title="Clinical Assessment Domain Breakdown"
                  count={measuredDomains.length}
                />
                <Card variant="standard" style={tabStyles.sectionCard}>
                  <View style={tabStyles.assessmentHeader}>
                    <View style={{ flex: 1 }}>
                      <Text style={tabStyles.assessmentTitle}>
                        {String(assessmentSummary.latest.type || 'Clinical Assessment').replace(
                          /_/g,
                          ' '
                        )}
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
                        title="Previous Assessment Comparison"
                        message={
                          assessmentSummary.overallDelta !== null
                            ? `Composite shifted ${assessmentSummary.overallDelta >= 0 ? '+' : ''}${assessmentSummary.overallDelta}% compared to ${String(assessmentSummary.previous.date || assessmentSummary.previous.created_at || '').slice(0, 10)}.`
                            : `Comparing measured domains against ${String(assessmentSummary.previous.date || assessmentSummary.previous.created_at || '').slice(0, 10)}.`
                        }
                      />
                    </View>
                  ) : null}

                  {measuredDomains.length > 0 ? (
                    <View style={tabStyles.domainsList}>
                      {measuredDomains.map((row) => (
                        <View key={row.key} style={tabStyles.domainRow}>
                          <View style={tabStyles.domainLabelRow}>
                            <Text style={tabStyles.domainName}>{row.title}</Text>
                            <View style={tabStyles.domainScoreCluster}>
                              <Text style={tabStyles.domainVal}>
                                {row.latestPct !== null ? `${row.latestPct}%` : '—'}
                              </Text>
                              {row.delta !== null ? (
                                <Tag tone={row.delta >= 0 ? 'green' : 'amber'} size="compact">
                                  {row.delta >= 0 ? `+${row.delta}%` : `${row.delta}%`}
                                </Tag>
                              ) : null}
                            </View>
                          </View>
                          {row.latestPct !== null ? (
                            <ProgressIndicator
                              value={row.latestPct}
                              showPercentage={false}
                              tone={row.latestPct >= 70 ? 'teal' : row.latestPct >= 45 ? 'primary' : 'warning'}
                            />
                          ) : null}
                        </View>
                      ))}
                      {measuredDomains.length < assessmentSummary.domainRows.length ? (
                        <Text style={tabStyles.unmeasuredNote}>
                          Showing {measuredDomains.length} measured domains out of{' '}
                          {assessmentSummary.domainRows.length} cataloged clinical domains. Unmeasured
                          domains are omitted.
                        </Text>
                      ) : null}
                    </View>
                  ) : (
                    <Text style={tabStyles.unmeasuredNote}>
                      Domain breakdown scores are not populated on this assessment record yet.
                    </Text>
                  )}

                  {recordId(assessmentSummary.latest) ? (
                    <View style={{ marginTop: space.md }}>
                      <Button
                        label="View Full Assessment Details"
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

            {/* 5. Full Report Link */}
            <View style={{ marginTop: space.xs }}>
              <Button
                label="Open Full 30-Day Milestone Report"
                variant="secondary"
                leadingIcon="activity"
                onPress={() =>
                  router.push({ pathname: '/(app)/report/[id]', params: { id: childId } })
                }
              />
            </View>
          </>
        )}
      </LoadState>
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
    gap: space.xs,
  },
  periodPill: {
    paddingHorizontal: space.md,
    paddingVertical: 6,
    borderRadius: radius.full,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surface,
    minHeight: 34,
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
  barsStack: {
    gap: space.md,
  },
  periodStatsBox: {
    paddingTop: space.md,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
    gap: space.xs,
  },
  periodHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  periodStatTitle: {
    ...typographyStyles.cardTitle,
  },
  periodStatSub: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  goalsStrip: {
    marginTop: space.md,
    paddingTop: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
  goalsSummaryText: {
    ...typographyStyles.caption,
    color: colors.primary,
    fontWeight: typography.weight.medium,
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
    fontSize: 10,
    color: colors.primary,
    marginBottom: 2,
  },
  privateLogText: {
    ...typographyStyles.body,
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
    textTransform: 'capitalize',
  },
  assessmentDate: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  domainsList: {
    gap: space.md,
  },
  domainRow: {
    gap: 6,
  },
  domainLabelRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.sm,
  },
  domainName: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textPrimary,
    flex: 1,
  },
  domainScoreCluster: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  domainVal: {
    ...typographyStyles.clinicalData,
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
  },
  unmeasuredNote: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    marginTop: space.xs,
  },
});

const chartStyles = StyleSheet.create({
  chartCard: {
    marginBottom: space.md,
  },
  chartHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
    marginBottom: space.xs,
  },
  chartTitle: {
    ...typographyStyles.cardTitle,
  },
  chartSubtitle: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    marginTop: 1,
  },
  insufficientCard: {
    marginBottom: space.sm,
  },
  insufficientText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
});
