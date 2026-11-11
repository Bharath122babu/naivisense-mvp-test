import React from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import Svg, { Circle, Line, Path, Rect, Text as SvgText } from 'react-native-svg';
import { color, round, shadow, space, typography } from '../theme/tokens';
import { Icon } from './Icons';
import { Action, Empty, Labeled, LoadState, NoticeBanner, Panel, SectionHeading, Tag } from './Ui';
import type { Child, Session } from '../data/domain';
import { data } from '../data/repositories';
import { useRemote } from '../hooks/useRemote';
import { sessionCentreDate } from '../data/domain';

interface ScorePoint {
  date: string;
  shortDate: string;
  attention: number | null;
  communication: number | null;
  motor: number | null;
  behavior: number | null;
  overall: number | null;
  mood?: string;
}

interface TrendProps {
  points: ScorePoint[];
  metric: 'overall' | 'attention' | 'communication' | 'motor' | 'behavior';
  title: string;
  strokeColor: string;
  unit?: string;
}

/** Pure SVG line trend chart with dots, value tooltips, and labels */
function SparklineChart({ points, metric, title, strokeColor, unit = '/ 10' }: TrendProps) {
  const validPoints = points.filter((p) => p[metric] !== null);
  if (validPoints.length < 2) {
    return (
      <View style={chartStyles.insufficientBox}>
        <Text style={chartStyles.insufficientText}>
          At least 2 recorded sessions needed to plot {title.toLowerCase()} trend.
        </Text>
      </View>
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
    <View style={chartStyles.chartCard}>
      <View style={chartStyles.chartHeaderRow}>
        <View>
          <Text style={chartStyles.chartTitle}>{title}</Text>
          <Text style={chartStyles.chartSubtitle}>
            Current: {lastVal.toFixed(1)} {unit}
          </Text>
        </View>
        <Tag tone={delta >= 0 ? 'green' : 'amber'} size="compact">
          {delta >= 0 ? `+${delta.toFixed(1)} pts` : `${delta.toFixed(1)} pts`}
        </Tag>
      </View>

      <Svg width="100%" height={height} viewBox={`0 0 ${width} ${height}`}>
        {/* Horizontal gridlines at 0, 5, 10 */}
        {[0, 5, 10].map((gridVal) => {
          const y = paddingTop + chartH - ((gridVal - minVal) / (maxVal - minVal)) * chartH;
          return (
            <Line
              key={gridVal}
              x1={paddingX}
              y1={y}
              x2={width - paddingX}
              y2={y}
              stroke={color.divider}
              strokeWidth={1}
              strokeDasharray="3 3"
            />
          );
        })}

        {/* Trend line */}
        <Path d={pathD} fill="none" stroke={strokeColor} strokeWidth={2.5} />

        {/* Points & data labels */}
        {coords.map((c, idx) => (
          <React.Fragment key={idx}>
            <Circle cx={c.x} cy={c.y} r={4.5} fill={color.surface} stroke={strokeColor} strokeWidth={2.5} />
            <SvgText
              x={c.x}
              y={height - 6}
              fontSize={10}
              fill={color.inkMuted}
              textAnchor="middle"
              fontWeight="500"
            >
              {c.label}
            </SvgText>
          </React.Fragment>
        ))}
      </Svg>
    </View>
  );
}

export function ChildProgressTab({ child, role }: { child: Child; role?: string }) {
  const router = useRouter();
  const childId = child._id;

  const sessions = useRemote<Session[]>(() => data.sessions.list(childId), [childId]);
  const progressReport = useRemote<Record<string, unknown>>(
    () => data.reports.progress(childId),
    [childId]
  );
  const assessments = useRemote<Record<string, unknown>[]>(
    () => data.care.assessment(childId),
    [childId]
  );

  const completed = (sessions.data ?? [])
    .filter((s) => s.status === 'completed' && s.notes)
    .sort((a, b) => new Date(a.scheduled_at || 0).getTime() - new Date(b.scheduled_at || 0).getTime());

  // Extract score points across completed sessions
  const scorePoints: ScorePoint[] = completed.map((s) => {
    const n = (s.notes ?? {}) as Record<string, unknown>;
    const att = typeof n.attention_score === 'number' ? n.attention_score : null;
    const comm = typeof n.communication_score === 'number' ? n.communication_score : null;
    const mot = typeof n.motor_score === 'number' ? n.motor_score : null;
    const beh = typeof n.behavior_score === 'number' ? n.behavior_score : null;

    const scores = [att, comm, mot, beh].filter((v): v is number => v !== null);
    const overall = scores.length ? scores.reduce((a, b) => a + b, 0) / scores.length : null;

    const dateObj = new Date(s.scheduled_at || Date.now());
    const shortDate = `${dateObj.getMonth() + 1}/${dateObj.getDate()}`;

    return {
      date: sessionCentreDate(s),
      shortDate,
      attention: att,
      communication: comm,
      motor: mot,
      behavior: beh,
      overall: overall !== null ? Math.round(overall * 10) / 10 : null,
      mood: typeof n.mood === 'string' ? n.mood : undefined,
    };
  });

  const latestSession = completed.length ? completed[completed.length - 1] : null;
  const latestNotes = (latestSession?.notes ?? {}) as Record<string, unknown>;
  const latestPoint = scorePoints.length ? scorePoints[scorePoints.length - 1] : null;

  // Assessments comparison (latest vs previous)
  const completedAssessments = (assessments.data ?? []).filter(
    (a) => a.is_complete === true || a.status === 'completed'
  );
  const latestAssessment = completedAssessments.length ? completedAssessments[0] : null;
  const prevAssessment = completedAssessments.length > 1 ? completedAssessments[1] : null;

  const compliance = (progressReport.data?.compliance ?? {}) as {
    percentage?: number;
    total_logged?: number;
    approved?: number;
  };
  const compliancePct = Math.round(compliance.percentage ?? 0);

  const isLoading = sessions.loading || progressReport.loading || assessments.loading;

  if (!isLoading && !completed.length && !completedAssessments.length) {
    return (
      <View style={tabStyles.container}>
        <Empty
          title="No clinical progress data yet"
          detail="Developmental trajectory and domain analytics will appear after the child completes their first clinical assessment or therapy sessions."
          icon="activity"
        />
        <View style={{ marginTop: space.lg }}>
          <Action
            label="View 30-Day Progress Report"
            secondary
            icon="file-text"
            onPress={() => router.push({ pathname: '/(app)/report/[id]', params: { id: childId } })}
          />
        </View>
      </View>
    );
  }

  return (
    <View style={tabStyles.container}>
      {/* 1. Last Session Clinical Ratings */}
      {latestPoint && latestSession ? (
        <>
          <SectionHeading>Last Session Performance</SectionHeading>
          <Panel>
            <View style={tabStyles.latestHeader}>
              <View>
                <Text style={tabStyles.latestDate}>{sessionCentreDate(latestSession)}</Text>
                <Text style={tabStyles.latestSubtitle}>
                  {latestSession.therapy_type || latestSession.type || 'Therapy Session'}
                </Text>
              </View>
              {latestPoint.mood ? (
                <Tag tone="teal" size="compact">
                  Mood: {latestPoint.mood}
                </Tag>
              ) : null}
            </View>

            <View style={tabStyles.scoreGrid}>
              <ScoreTile label="Overall Avg" val={latestPoint.overall} max={10} color={color.primary} />
              <ScoreTile label="Attention" val={latestPoint.attention} max={10} color={color.primary} />
              <ScoreTile label="Communication" val={latestPoint.communication} max={10} color={color.teal} />
              <ScoreTile label="Motor Skills" val={latestPoint.motor} max={10} color={color.warning} />
              <ScoreTile label="Behavior" val={latestPoint.behavior} max={10} color={color.info} />
            </View>

            {role !== 'parent' && typeof latestNotes.progress_log === 'string' && latestNotes.progress_log.trim() ? (
              <View style={tabStyles.privateLogBox}>
                <Text style={tabStyles.privateLogTitle}>Clinical Progress Observation</Text>
                <Text style={tabStyles.privateLogText}>{latestNotes.progress_log}</Text>
              </View>
            ) : null}
          </Panel>
        </>
      ) : null}

      {/* 2. Clinical Progress Trend Charts */}
      {scorePoints.length >= 2 ? (
        <>
          <SectionHeading count={scorePoints.length}>Developmental Domain Trends</SectionHeading>
          <SparklineChart
            points={scorePoints}
            metric="overall"
            title="Composite Milestone Trajectory"
            strokeColor={color.primary}
          />
          <SparklineChart
            points={scorePoints}
            metric="attention"
            title="Attention & Focus"
            strokeColor={color.teal}
          />
          <SparklineChart
            points={scorePoints}
            metric="communication"
            title="Speech & Communication"
            strokeColor={color.info}
          />
          <SparklineChart
            points={scorePoints}
            metric="motor"
            title="Gross & Fine Motor Skills"
            strokeColor={color.warning}
          />
          <SparklineChart
            points={scorePoints}
            metric="behavior"
            title="Emotional & Behavioral Regulation"
            strokeColor="#8B5CF6"
          />
        </>
      ) : null}

      {/* 3. Clinical Assessment Milestone Comparison */}
      {latestAssessment ? (
        <>
          <SectionHeading>Clinical Assessment Milestones</SectionHeading>
          <Panel>
            <View style={tabStyles.assessmentHeader}>
              <View>
                <Text style={tabStyles.assessmentTitle}>
                  {String(latestAssessment.title || latestAssessment.type || 'Comprehensive Assessment')}
                </Text>
                <Text style={tabStyles.assessmentDate}>
                  Conducted {String(latestAssessment.date || latestAssessment.created_at || '').slice(0, 10)}
                </Text>
              </View>
              {latestAssessment.band ? (
                <Tag tone="teal" size="compact">
                  {String(latestAssessment.band)}
                </Tag>
              ) : null}
            </View>

            {/* Previous vs Latest Comparison */}
            {prevAssessment ? (
              <NoticeBanner
                tone="info"
                title="Since Last Assessment"
                message={`Comparing current milestones to assessment on ${String(
                  prevAssessment.date || prevAssessment.created_at || ''
                ).slice(0, 10)}.`}
              />
            ) : null}

            {latestAssessment._id ? (
              <View style={{ marginTop: space.sm }}>
                <Action
                  label="View Full Assessment Breakdown"
                  secondary
                  compact
                  icon="file-text"
                  onPress={() =>
                    router.push({
                      pathname: '/(app)/assessment/[id]',
                      params: { id: String(latestAssessment._id) },
                    })
                  }
                />
              </View>
            ) : null}
          </Panel>
        </>
      ) : null}

      {/* 4. Activity Adherence & Home Compliance */}
      {progressReport.data && (
        <>
          <SectionHeading>Care Plan & Routine Adherence</SectionHeading>
          <Panel>
            <View style={tabStyles.complianceRow}>
              <View>
                <Text style={tabStyles.complianceLabel}>Verified Activity Adherence</Text>
                <Text style={tabStyles.complianceDetail}>
                  {compliance.approved ?? 0} approved of {compliance.total_logged ?? 0} recorded activities
                </Text>
              </View>
              <Text style={tabStyles.complianceNumber}>{compliancePct}%</Text>
            </View>

            <View style={tabStyles.progressTrack}>
              <View
                style={[
                  tabStyles.progressFill,
                  {
                    width: `${Math.min(100, Math.max(0, compliancePct))}%`,
                    backgroundColor: compliancePct >= 75 ? color.teal : compliancePct >= 50 ? color.primary : color.warning,
                  },
                ]}
              />
            </View>
          </Panel>
        </>
      )}

      {/* 5. Full Trajectory Report Action */}
      <View style={{ marginTop: space.md, marginBottom: space.xl }}>
        <Action
          label="Open Full 30-Day Milestone Report"
          secondary
          icon="activity"
          onPress={() => router.push({ pathname: '/(app)/report/[id]', params: { id: childId } })}
        />
      </View>
    </View>
  );
}

function ScoreTile({
  label,
  val,
  max,
  color: tileColor,
}: {
  label: string;
  val: number | null;
  max: number;
  color: string;
}) {
  return (
    <View style={tabStyles.scoreTile}>
      <Text style={tabStyles.scoreTileLabel}>{label}</Text>
      <Text style={[tabStyles.scoreTileVal, { color: val === null ? color.inkMuted : tileColor }]}>
        {val === null ? '—' : val.toFixed(1)}
      </Text>
      <Text style={tabStyles.scoreTileMax}>/ {max}</Text>
    </View>
  );
}

const tabStyles = StyleSheet.create({
  container: {
    paddingBottom: space.xl,
  },
  latestHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    marginBottom: space.md,
  },
  latestDate: {
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  latestSubtitle: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    marginTop: 2,
    textTransform: 'capitalize',
  },
  scoreGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    justifyContent: 'space-between',
  },
  scoreTile: {
    flex: 1,
    minWidth: 55,
    backgroundColor: color.surfaceMuted,
    borderRadius: round.md,
    paddingVertical: space.sm,
    paddingHorizontal: space.xs,
    alignItems: 'center',
    borderWidth: 1,
    borderColor: color.border,
  },
  scoreTileLabel: {
    fontSize: typography.size.tiny,
    color: color.inkSecondary,
    fontWeight: typography.weight.medium,
    marginBottom: 2,
  },
  scoreTileVal: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.heavy,
  },
  scoreTileMax: {
    fontSize: 9,
    color: color.inkMuted,
  },
  privateLogBox: {
    marginTop: space.md,
    padding: space.sm,
    backgroundColor: color.primaryPale,
    borderRadius: round.sm,
    borderLeftWidth: 3,
    borderLeftColor: color.primary,
  },
  privateLogTitle: {
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.bold,
    color: color.primary,
    marginBottom: 2,
  },
  privateLogText: {
    fontSize: typography.size.small,
    color: color.ink,
    lineHeight: 18,
  },
  assessmentHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    marginBottom: space.sm,
  },
  assessmentTitle: {
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  assessmentDate: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    marginTop: 2,
  },
  complianceRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.sm,
  },
  complianceLabel: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.semibold,
    color: color.ink,
  },
  complianceDetail: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    marginTop: 2,
  },
  complianceNumber: {
    fontSize: typography.size.titleLg,
    fontWeight: typography.weight.heavy,
    color: color.teal,
  },
  progressTrack: {
    height: 8,
    borderRadius: round.full,
    backgroundColor: color.border,
    overflow: 'hidden',
  },
  progressFill: {
    height: '100%',
    borderRadius: round.full,
  },
});

const chartStyles = StyleSheet.create({
  chartCard: {
    backgroundColor: color.surface,
    borderRadius: round.lg,
    borderWidth: 1,
    borderColor: color.border,
    padding: space.md,
    marginBottom: space.md,
    ...shadow.sm,
  },
  chartHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    marginBottom: space.xs,
  },
  chartTitle: {
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  chartSubtitle: {
    fontSize: typography.size.tiny,
    color: color.inkMuted,
    marginTop: 1,
  },
  insufficientBox: {
    backgroundColor: color.surfaceMuted,
    padding: space.md,
    borderRadius: round.md,
    borderWidth: 1,
    borderColor: color.border,
    marginBottom: space.sm,
  },
  insufficientText: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    fontStyle: 'italic',
  },
});
