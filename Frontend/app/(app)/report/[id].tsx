import React, { useCallback, useMemo, useState } from 'react';
import { Platform, Pressable, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { ApiError } from '../../../src/api/client';
import { api } from '../../../src/api/session';
import { data } from '../../../src/data/repositories';
import {
  childAge,
  recordId,
  type AssessmentRecord,
  type Child,
  type ClinicalReview,
  type GoalItem,
} from '../../../src/data/domain';
import { parseProgressReport } from '../../../src/api/progressReports';
import { useRemote } from '../../../src/hooks/useRemote';
import {
  BottomSheet,
  Button,
  Card,
  EmptyState,
  LoadState,
  NoticeBanner,
  PageHeader,
  Screen,
  SectionHeader,
  Tag,
} from '../../../src/components/Ui';
import {
  aggregateMonthlyProgress,
  CLINICAL_SCALE_GUIDE,
  DomainBarChart,
  DomainDetailSheet,
  formatAssessmentTypeLabel,
  formatClinicalReportSummary,
  InteractiveTrendChart,
  ProgressRing,
} from '../../../src/components/analytics';
import {
  getProgressPeriodRange,
  getRiskVisual,
  isValidObjectId,
  summarizeAssessmentComparison,
  type AssessmentDomainComparisonRow,
  type ProgressPeriodKey,
} from '../../../src/components/child/helpers';
import { formatShortTimestamp } from '../../../src/components/dashboards/helpers';
import { useSafeBack } from '../../../src/navigation/back';
import { borders, colors, radius, space, typography, typographyStyles } from '../../../src/theme/tokens';

const PERIOD_OPTIONS: readonly { key: ProgressPeriodKey; label: string }[] = [
  { key: '7d', label: '7D' },
  { key: '30d', label: '30D' },
  { key: '90d', label: '90D' },
  { key: '180d', label: '6M' },
  { key: 'all', label: 'All' },
];

type WeeklyMetric = 'avgOverall' | 'avgAttention' | 'avgCommunication' | 'avgMotor' | 'avgBehavior';

const WEEKLY_METRICS: readonly {
  key: WeeklyMetric;
  label: string;
  title: string;
  stroke: string;
}[] = [
  { key: 'avgOverall', label: 'Composite', title: 'Weekly Composite Mean (0–10)', stroke: colors.primary },
  { key: 'avgAttention', label: 'Attention', title: 'Weekly Attention Mean (0–10)', stroke: colors.accent },
  { key: 'avgCommunication', label: 'Comm.', title: 'Weekly Communication Mean (0–10)', stroke: colors.info },
  { key: 'avgMotor', label: 'Motor', title: 'Weekly Motor Mean (0–10)', stroke: colors.warning },
  { key: 'avgBehavior', label: 'Behavior', title: 'Weekly Behavior Mean (0–10)', stroke: colors.clinicalCategory },
];

function optional404<T>(load: () => Promise<T>): Promise<T | null> {
  return load().catch((err: unknown) => {
    if (err instanceof ApiError && err.status === 404) return null;
    throw err;
  });
}

/**
 * Structured Clinical Progress & Outcomes Report (`/(app)/report/[id]`).
 * Supports period switching, interactive weekly/monthly analytics, domain breakdowns,
 * strict parent privacy redaction, and honest Web print/PDF export.
 */
export default function ChildProgressReport() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const role = state.user?.role;

  const params = useLocalSearchParams<{ id?: string | string[] }>();
  const rawId = Array.isArray(params.id) ? params.id[0] : params.id;
  const childId = typeof rawId === 'string' && isValidObjectId(rawId) ? rawId.trim() : '';

  const [period, setPeriod] = useState<ProgressPeriodKey>('30d');
  const [weeklyMetric, setWeeklyMetric] = useState<WeeklyMetric>('avgOverall');
  const [rollupMode, setRollupMode] = useState<'weekly' | 'monthly'>('weekly');
  const [inspectedDomain, setInspectedDomain] = useState<AssessmentDomainComparisonRow | null>(null);
  const [summaryModalOpen, setSummaryModalOpen] = useState(false);
  const [copiedBanner, setCopiedBanner] = useState<string | null>(null);
  const [generatedAt] = useState(() => new Date().toISOString());

  const range = useMemo(() => getProgressPeriodRange(period), [period]);

  const allowed = [
    'parent',
    'therapist',
    'lead_therapist',
    'center_head',
    'dietician',
    'clinical_psychologist',
  ].includes(role ?? '');

  const child = useRemote<Child | null>(
    () => (allowed && childId ? optional404(() => data.children.one(childId)) : Promise.resolve(null)),
    [allowed, childId]
  );

  const report = useRemote(async () => {
    if (!allowed) throw new Error('Access restricted for your role.');
    if (!childId) throw new Error('Select a valid child record.');
    const response = await api.get<unknown>('/reports/progress', {
      childId,
      ...(range.from ? { from: range.from } : {}),
      ...(range.to ? { to: range.to } : {}),
    });
    return parseProgressReport(response, childId);
  }, [allowed, childId, range.from, range.to]);

  const assessments = useRemote<AssessmentRecord[]>(
    () =>
      allowed && childId
        ? optional404(() => data.care.assessment(childId)).then((r) => r ?? [])
        : Promise.resolve([]),
    [allowed, childId]
  );

  const goals = useRemote<GoalItem[]>(
    () =>
      allowed && childId
        ? optional404(() => data.care.goals(childId)).then((r) => r ?? [])
        : Promise.resolve([]),
    [allowed, childId]
  );

  const reviews = useRemote<ClinicalReview[]>(
    () =>
      allowed && childId
        ? optional404(() => data.reviews.list(childId)).then((r) => r ?? [])
        : Promise.resolve([]),
    [allowed, childId]
  );

  const assessmentSummary = useMemo(
    () => summarizeAssessmentComparison(assessments.data),
    [assessments.data]
  );
  const measuredDomainRows = useMemo(
    () => assessmentSummary.domainRows.filter((d) => d.latestPct !== null || d.previousPct !== null),
    [assessmentSummary.domainRows]
  );

  const visibleGoals = useMemo(() => {
    const raw = goals.data ?? [];
    return role === 'parent'
      ? raw.filter((g) => g.status !== 'proposed' && g.status !== 'archived')
      : raw;
  }, [goals.data, role]);

  const activeGoalsCount = visibleGoals.filter(
    (g) => g.status === 'active' || g.status === 'accepted'
  ).length;
  const completedGoalsCount = visibleGoals.filter((g) => g.status === 'completed').length;

  const visibleReviews = useMemo(() => {
    const raw = reviews.data ?? [];
    return role === 'parent' ? raw.filter((r) => r.status === 'published') : raw;
  }, [reviews.data, role]);

  const monthlyBuckets = useMemo(
    () => (report.data ? aggregateMonthlyProgress(report.data.weeks, assessments.data) : []),
    [report.data, assessments.data]
  );

  const activeWeeklyMetric =
    WEEKLY_METRICS.find((m) => m.key === weeklyMetric) ?? WEEKLY_METRICS[0]!;

  const weeklyChartPoints = useMemo(() => {
    if (!report.data) return [];
    const pts: {
      id: string;
      shortLabel: string;
      fullLabel: string;
      value: number;
      meta?: string;
    }[] = [];
    for (const w of report.data.weeks) {
      const val = w[weeklyMetric];
      if (typeof val !== 'number' || !Number.isFinite(val)) continue;
      pts.push({
        id: `${w.year}-W${w.week}`,
        shortLabel: `W${w.week}`,
        fullLabel: w.label,
        value: val,
        meta: `${w.completed}/${w.total} sessions completed`,
      });
    }
    return pts;
  }, [report.data, weeklyMetric]);

  const summaryText = useMemo(() => {
    if (!report.data) return '';
    return formatClinicalReportSummary({
      child: child.data,
      periodLabel: range.label,
      fromDate: range.from,
      toDate: range.to,
      completedSessions: report.data.completedSessions,
      totalSessions: report.data.totalSessions,
      approvedLogged: report.data.approvedLogged,
      totalLogged: report.data.totalLogged,
      compliancePct: report.data.compliancePct,
      latestAssessment: assessmentSummary.latest,
      activeGoalsCount,
      completedGoalsCount,
      generatedAtIso: generatedAt,
    });
  }, [
    report.data,
    child.data,
    range,
    assessmentSummary.latest,
    activeGoalsCount,
    completedGoalsCount,
    generatedAt,
  ]);

  const handlePrintWeb = useCallback(() => {
    if (
      Platform.OS === 'web' &&
      typeof window !== 'undefined' &&
      typeof window.print === 'function'
    ) {
      window.print();
    } else {
      setSummaryModalOpen(true);
    }
  }, []);

  const handleCopySummary = useCallback(async () => {
    if (!summaryText) return;
    setCopiedBanner(null);
    if (
      Platform.OS === 'web' &&
      typeof navigator !== 'undefined' &&
      navigator.clipboard &&
      typeof navigator.clipboard.writeText === 'function'
    ) {
      try {
        await navigator.clipboard.writeText(summaryText);
        setCopiedBanner('Report summary copied to clipboard.');
        return;
      } catch {
        // Fall through cleanly
      }
    }
    setCopiedBanner('Summary ready below for review.');
  }, [summaryText]);

  if (!allowed) {
    return (
      <Screen>
        <PageHeader title="Progress Report" subtitle="Clinical Access Restricted" onBack={goBack} />
        <EmptyState
          icon="shield"
          title="Access Restricted"
          detail="This clinical progress report is available only to centre care staff and authorized parents."
        />
      </Screen>
    );
  }

  if (!childId) {
    return (
      <Screen>
        <PageHeader title="Progress Report" subtitle="Invalid Record" onBack={goBack} />
        <EmptyState
          icon="alert-circle"
          title="Select a Valid Child Profile"
          detail="Open a child record from your directory to inspect their progress report."
        />
      </Screen>
    );
  }

  const age = child.data ? childAge(child.data) : null;
  const sessionPct =
    report.data && report.data.totalSessions > 0
      ? Math.round((report.data.completedSessions / report.data.totalSessions) * 100)
      : null;
  const goalPct =
    visibleGoals.length > 0 ? Math.round((completedGoalsCount / visibleGoals.length) * 100) : null;

  return (
    <Screen>
      <PageHeader
        title={child.data?.name ? `${child.data.name} · Report` : 'Clinical Progress Report'}
        subtitle={range.label}
        onBack={() => router.push({ pathname: '/(app)/child/[id]', params: { id: childId } })}
        rightAction={
          Platform.OS === 'web' ? (
            <Button
              label="Print / PDF"
              variant="outline"
              size="small"
              fullWidth={false}
              onPress={handlePrintWeb}
            />
          ) : (
            <Button
              label="Summary"
              variant="outline"
              size="small"
              fullWidth={false}
              onPress={() => setSummaryModalOpen(true)}
            />
          )
        }
      />

      {/* Period Filter Strip */}
      <View style={localStyles.periodRow}>
        <Text style={localStyles.periodLabel}>
          {range.from && range.to ? `${range.from} to ${range.to}` : 'All recorded dates'}
        </Text>
        <View style={localStyles.periodPills}>
          {PERIOD_OPTIONS.map((opt) => {
            const active = opt.key === period;
            return (
              <Pressable
                key={opt.key}
                accessibilityRole="button"
                accessibilityState={{ selected: active }}
                onPress={() => setPeriod(opt.key)}
                style={[localStyles.periodPill, active && localStyles.periodPillActive]}
              >
                <Text style={[localStyles.periodText, active && localStyles.periodTextActive]}>
                  {opt.label}
                </Text>
              </Pressable>
            );
          })}
        </View>
      </View>

      <LoadState loading={report.loading} error={report.error} retry={() => void report.reload()}>
        {report.data ? (
          <View style={localStyles.stack}>
            {/* 1. Report Identity Header */}
            <Card variant="clinical" style={localStyles.headerCard}>
              <View style={localStyles.headerTopRow}>
                <View style={{ flex: 1, minWidth: 0 }}>
                  <Text style={localStyles.eyebrow}>Clinical Milestone Report</Text>
                  <Text style={localStyles.childName}>
                    {child.data?.name || 'Pediatric Care Record'}
                  </Text>
                  <Text style={localStyles.metaText}>
                    {age !== null ? `Age ${age} years · ` : ''}
                    Generated {formatShortTimestamp(generatedAt)}
                  </Text>
                </View>
                {child.data?.severity ? (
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
                    {child.data.severity.toUpperCase()}
                  </Tag>
                ) : null}
              </View>

              <NoticeBanner
                tone="info"
                title="Verified Outcome Sources"
                message={CLINICAL_SCALE_GUIDE.adherenceDetail}
              />
            </Card>

            {/* 2. Engagement & Outcome Rings */}
            <SectionHeader title="Adherence & Completion Summary" />
            <Card variant="standard" style={localStyles.ringsCard}>
              <View style={localStyles.ringsRow}>
                <ProgressRing
                  percentage={report.data.compliancePct}
                  label="Verified Logs"
                  caption={`${report.data.approvedLogged} of ${report.data.totalLogged} approved`}
                  tone={
                    report.data.compliancePct >= 75
                      ? 'teal'
                      : report.data.compliancePct >= 45
                        ? 'blue'
                        : 'amber'
                  }
                />
                <ProgressRing
                  percentage={sessionPct}
                  label="Sessions Completed"
                  caption={`${report.data.completedSessions} of ${report.data.totalSessions} scheduled`}
                  tone="blue"
                />
                <ProgressRing
                  percentage={goalPct}
                  label="Goals Achieved"
                  caption={
                    visibleGoals.length > 0
                      ? `${completedGoalsCount} achieved · ${activeGoalsCount} active`
                      : 'No goals logged'
                  }
                  tone="purple"
                />
              </View>
            </Card>

            {/* 3. Weekly Session Rating Trajectory (0–10 Scale) */}
            <SectionHeader title="Session Rating Trajectory (0–10)" count={report.data.weeks.length} />
            <View style={localStyles.metricFilterRow}>
              {WEEKLY_METRICS.map((m) => {
                const selected = m.key === weeklyMetric;
                return (
                  <Pressable
                    key={m.key}
                    accessibilityRole="button"
                    accessibilityState={{ selected }}
                    onPress={() => setWeeklyMetric(m.key)}
                    style={[localStyles.metricPill, selected && localStyles.metricPillActive]}
                  >
                    <Text
                      style={[
                        localStyles.metricPillText,
                        selected && localStyles.metricPillTextActive,
                      ]}
                    >
                      {m.label}
                    </Text>
                  </Pressable>
                );
              })}
            </View>

            <InteractiveTrendChart
              title={activeWeeklyMetric.title}
              subtitle={`${range.label} · ISO week aggregates`}
              points={weeklyChartPoints}
              minValue={0}
              maxValue={10}
              decimals={1}
              unit=" / 10"
              strokeColor={activeWeeklyMetric.stroke}
              scaleNote={CLINICAL_SCALE_GUIDE.sessionDetail}
              emptyTitle="No Multi-Week Rating Trajectory"
              emptyDetail="Two or more ISO weeks with rated therapy sessions are needed to plot a directional curve."
            />

            {/* 4. Weekly vs Monthly Breakdown */}
            <View style={localStyles.cadenceRow}>
              <SectionHeader
                title={rollupMode === 'weekly' ? 'Weekly Breakdown' : 'Monthly Breakdown'}
                count={rollupMode === 'weekly' ? report.data.weeks.length : monthlyBuckets.length}
              />
              <View style={localStyles.periodPills}>
                {(['weekly', 'monthly'] as const).map((mode) => {
                  const selected = rollupMode === mode;
                  return (
                    <Pressable
                      key={mode}
                      accessibilityRole="button"
                      accessibilityState={{ selected }}
                      onPress={() => setRollupMode(mode)}
                      style={[localStyles.periodPill, selected && localStyles.periodPillActive]}
                    >
                      <Text
                        style={[localStyles.periodText, selected && localStyles.periodTextActive]}
                      >
                        {mode === 'weekly' ? 'Weekly' : 'Monthly'}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>
            </View>

            {rollupMode === 'weekly' ? (
              report.data.weeks.length > 0 ? (
                report.data.weeks.map((w) => (
                  <Card key={`${w.year}-${w.week}`} variant="standard" style={localStyles.weekCard}>
                    <View style={localStyles.weekHeader}>
                      <Text style={localStyles.weekTitle}>{w.label}</Text>
                      <Tag tone={w.completed > 0 ? 'green' : 'neutral'} size="compact">
                        {w.completed} / {w.total} sessions
                      </Tag>
                    </View>
                    <View style={localStyles.weekGrid}>
                      <MetricCell label="Overall" value={w.avgOverall} />
                      <MetricCell label="Attention" value={w.avgAttention} />
                      <MetricCell label="Comm." value={w.avgCommunication} />
                      <MetricCell label="Motor" value={w.avgMotor} />
                      <MetricCell label="Behavior" value={w.avgBehavior} />
                    </View>
                  </Card>
                ))
              ) : (
                <EmptyState
                  icon="calendar"
                  title="No Sessions in Window"
                  detail={`No therapy sessions recorded for ${range.label.toLowerCase()}.`}
                />
              )
            ) : monthlyBuckets.length > 0 ? (
              monthlyBuckets.map((m) => (
                <Card key={m.monthKey} variant="standard" style={localStyles.weekCard}>
                  <View style={localStyles.weekHeader}>
                    <Text style={localStyles.weekTitle}>{m.monthLabel}</Text>
                    <Tag tone="blue" size="compact">
                      {m.completedSessions} / {m.totalSessions} sessions
                    </Tag>
                  </View>
                  <View style={localStyles.monthlyMetaRow}>
                    <Text style={localStyles.monthlyMeta}>
                      Attendance: {m.attendancePct !== null ? `${m.attendancePct}%` : '—'}
                    </Text>
                    <Text style={localStyles.monthlyMeta}>
                      Session Avg: {m.avgOverall !== null ? `${m.avgOverall.toFixed(1)} / 10` : '—'}
                    </Text>
                    {m.assessmentCount > 0 ? (
                      <Text style={localStyles.monthlyMeta}>
                        Assessments: {m.assessmentCount}
                        {m.latestAssessmentScorePct !== null ? ` (${m.latestAssessmentScorePct}%)` : ''}
                      </Text>
                    ) : null}
                  </View>
                </Card>
              ))
            ) : (
              <EmptyState
                icon="calendar"
                title="No Monthly Summary Available"
                detail="Switch to another reporting window once sessions or assessments are recorded."
              />
            )}

            {/* 5. Latest Developmental Assessment Domains (0–100%) */}
            {assessmentSummary.latest ? (
              <>
                <SectionHeader
                  title="Developmental Domain Summary (0–100%)"
                  count={measuredDomainRows.length}
                />
                <Card variant="standard" style={localStyles.assessmentCard}>
                  <View style={localStyles.weekHeader}>
                    <View style={{ flex: 1 }}>
                      <Text style={localStyles.weekTitle}>
                        {formatAssessmentTypeLabel(assessmentSummary.latest.type)}
                      </Text>
                      <Text style={localStyles.metaText}>
                        Recorded {formatShortTimestamp(assessmentSummary.latest.date || assessmentSummary.latest.created_at)}
                        {assessmentSummary.latestScore !== null
                          ? ` · Composite ${assessmentSummary.latestScore}%`
                          : ''}
                      </Text>
                    </View>
                    <Tag tone={getRiskVisual(assessmentSummary.latest.risk_level).tone} size="compact">
                      {getRiskVisual(assessmentSummary.latest.risk_level).label}
                    </Tag>
                  </View>

                  <NoticeBanner
                    tone="info"
                    title="Normalized Assessment Scale"
                    message={CLINICAL_SCALE_GUIDE.proxyDqNote}
                  />

                  {measuredDomainRows.length > 0 ? (
                    <DomainBarChart
                      rows={assessmentSummary.domainRows}
                      onSelectDomain={(row) => setInspectedDomain(row)}
                    />
                  ) : null}
                </Card>
              </>
            ) : null}

            {/* 6. Published Clinical Observations */}
            {visibleReviews.length > 0 ? (
              <>
                <SectionHeader title="Clinical Observations" count={visibleReviews.length} />
                {visibleReviews.slice(0, 3).map((rev) => (
                  <Card key={recordId(rev) || rev.period_end} variant="standard" style={localStyles.reviewCard}>
                    <View style={localStyles.weekHeader}>
                      <Text style={localStyles.weekTitle}>
                        {formatAssessmentTypeLabel(rev.review_type)}
                      </Text>
                      <Tag tone={rev.status === 'published' ? 'teal' : 'neutral'} size="compact">
                        {rev.status.toUpperCase()}
                      </Tag>
                    </View>
                    <Text style={localStyles.reviewBody}>{rev.text_observations}</Text>
                    {role !== 'parent' && rev.admin_notes ? (
                      <Text style={localStyles.adminNote}>Staff note: {rev.admin_notes}</Text>
                    ) : null}
                  </Card>
                ))}
              </>
            ) : null}

            {/* Actions */}
            <View style={localStyles.actionsStack}>
              <Button
                label="Preview Text Summary"
                variant="outline"
                leadingIcon="file-text"
                onPress={() => setSummaryModalOpen(true)}
              />
              {Platform.OS === 'web' ? (
                <Button
                  label="Print / Export as PDF"
                  variant="secondary"
                  onPress={handlePrintWeb}
                />
              ) : null}
              <Button
                label="Return to Child Profile"
                variant="primary"
                onPress={() =>
                  router.push({ pathname: '/(app)/child/[id]', params: { id: childId } })
                }
              />
            </View>
          </View>
        ) : (
          <EmptyState
            icon="activity"
            title="No Progress Data"
            detail="No clinical progress data was returned for this child."
          />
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

      <BottomSheet
        visible={summaryModalOpen}
        onClose={() => {
          setSummaryModalOpen(false);
          setCopiedBanner(null);
        }}
        title="Clinical Report Summary"
        subtitle={
          Platform.OS === 'web'
            ? 'Copy summary or print as PDF via browser print dialog'
            : 'Structured plain-text report summary'
        }
      >
        <View style={localStyles.summarySheetBody}>
          <View style={localStyles.summaryTextBox}>
            <Text selectable style={localStyles.summaryText}>
              {summaryText}
            </Text>
          </View>
          {copiedBanner ? <Text style={localStyles.copiedText}>{copiedBanner}</Text> : null}
          <Button
            label={Platform.OS === 'web' ? 'Copy Report Summary' : 'Confirm Summary'}
            variant="secondary"
            onPress={() => void handleCopySummary()}
          />
          {Platform.OS === 'web' ? (
            <Button label="Open Browser Print / PDF" variant="primary" onPress={handlePrintWeb} />
          ) : null}
        </View>
      </BottomSheet>
    </Screen>
  );
}

function MetricCell({ label, value }: { label: string; value: number | null | undefined }) {
  const hasVal = typeof value === 'number' && Number.isFinite(value);
  return (
    <View style={localStyles.metricCell}>
      <Text style={localStyles.metricCellLabel}>{label}</Text>
      <Text style={[localStyles.metricCellVal, !hasVal && localStyles.metricCellMuted]}>
        {hasVal ? value.toFixed(1) : '—'}
      </Text>
    </View>
  );
}

const localStyles = StyleSheet.create({
  periodRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.sm,
    marginBottom: space.md,
  },
  periodLabel: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    fontWeight: typography.weight.medium,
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
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
  },
  periodTextActive: {
    color: colors.primaryForeground,
  },
  stack: {
    gap: space.md,
    paddingBottom: space.xl,
  },
  headerCard: {
    gap: space.md,
  },
  headerTopRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  eyebrow: {
    ...typographyStyles.label,
    fontSize: typography.size.tiny,
    color: colors.accent,
    textTransform: 'uppercase',
  },
  childName: {
    ...typographyStyles.pageTitle,
    color: colors.primary,
    marginTop: 2,
  },
  metaText: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    marginTop: 2,
  },
  ringsCard: {
    paddingVertical: space.md,
  },
  ringsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'space-between',
    gap: space.md,
  },
  metricFilterRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 6,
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
  cadenceRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.xs,
  },
  weekCard: {
    gap: space.sm,
  },
  weekHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  weekTitle: {
    ...typographyStyles.cardTitle,
  },
  weekGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  metricCell: {
    flex: 1,
    minWidth: 54,
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    paddingVertical: space.xs,
    paddingHorizontal: space.xxs,
    alignItems: 'center',
  },
  metricCellLabel: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textMuted,
  },
  metricCellVal: {
    ...typographyStyles.clinicalData,
    fontSize: typography.size.small,
    color: colors.primary,
    marginTop: 2,
  },
  metricCellMuted: {
    color: colors.textMuted,
  },
  monthlyMetaRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.md,
  },
  monthlyMeta: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  assessmentCard: {
    gap: space.md,
  },
  reviewCard: {
    gap: space.xs,
  },
  reviewBody: {
    ...typographyStyles.body,
    color: colors.textPrimary,
  },
  adminNote: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    fontStyle: 'italic',
  },
  actionsStack: {
    gap: space.sm,
  },
  summarySheetBody: {
    gap: space.md,
  },
  summaryTextBox: {
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.border,
    padding: space.md,
  },
  summaryText: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
    lineHeight: 20,
  },
  copiedText: {
    ...typographyStyles.caption,
    color: colors.accent,
    fontWeight: typography.weight.semibold,
  },
});
