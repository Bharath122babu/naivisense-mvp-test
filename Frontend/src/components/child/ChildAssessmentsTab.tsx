import React, { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import {
  Button,
  Card,
  EmptyState,
  LoadState,
  NoticeBanner,
  SectionHeader,
  StatusBadge,
  Tag,
} from '../Ui';
import type { AssessmentRecord, Role } from '../../data/domain';
import { recordId } from '../../data/domain';
import { ASSESSMENT_DOMAINS } from '../../data/assessmentCatalog';
import { formatShortTimestamp } from '../dashboards/helpers';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import {
  getRiskVisual,
  summarizeAssessmentComparison,
  type ChildProfileCapabilities,
} from './helpers';
import {
  buildAssessmentTrajectory,
  CLINICAL_SCALE_GUIDE,
  formatAssessmentTypeLabel,
  InteractiveTrendChart,
  ProgressRing,
  type AssessmentCadenceFilter,
} from '../analytics';

export interface ChildAssessmentsTabProps {
  assessments: AssessmentRecord[] | null | undefined;
  loading: boolean;
  error: string | null;
  caps: ChildProfileCapabilities;
  role?: Role | string;
  onRetry: () => void;
  onStartAssessment: () => void;
  onOpenAssessment: (assessmentId: string) => void;
}

const CADENCE_FILTERS: readonly { key: AssessmentCadenceFilter; label: string }[] = [
  { key: 'all', label: 'All' },
  { key: 'initial', label: 'Initial' },
  { key: 'monthly', label: 'Monthly' },
  { key: 'quarterly', label: 'Quarterly' },
];

/**
 * Assessment overview, historical composite trajectory, pending evaluation banner,
 * and chronological assessment history with therapist-only new-assessment entry.
 */
export function ChildAssessmentsTab({
  assessments,
  loading,
  error,
  caps,
  role,
  onRetry,
  onStartAssessment,
  onOpenAssessment,
}: ChildAssessmentsTabProps) {
  const [cadence, setCadence] = useState<AssessmentCadenceFilter>('all');

  const sorted = useMemo(
    () =>
      [...(assessments ?? [])].sort((a, b) => {
        const da = new Date(a.date || a.created_at || 0).getTime();
        const db = new Date(b.date || b.created_at || 0).getTime();
        return db - da;
      }),
    [assessments]
  );

  const comparison = useMemo(
    () => summarizeAssessmentComparison(assessments),
    [assessments]
  );

  const trajectory = useMemo(
    () => buildAssessmentTrajectory(assessments, cadence),
    [assessments, cadence]
  );

  const latestId = comparison.latest ? recordId(comparison.latest) : '';

  return (
    <View style={localStyles.container}>
      {caps.canCreateAssessment ? (
        <View style={localStyles.ctaWrap}>
          <Button
            label="Start Clinical Assessment"
            variant="primary"
            leadingIcon="plus"
            onPress={onStartAssessment}
          />
        </View>
      ) : null}

      <SectionHeader
        title="Developmental & Clinical Assessments"
        count={sorted.length}
      />

      <LoadState loading={loading && sorted.length === 0} error={error} retry={onRetry}>
        {/* 1. Latest Completed Assessment Snapshot */}
        {comparison.latest ? (
          <Card variant="clinical" style={localStyles.overviewCard}>
            <View style={localStyles.overviewTop}>
              <View style={localStyles.ringCol}>
                <ProgressRing
                  percentage={comparison.latestScore}
                  label="Latest Composite"
                  caption={formatAssessmentTypeLabel(comparison.latest.type)}
                  tone={
                    comparison.latest.risk_level === 'green'
                      ? 'teal'
                      : comparison.latest.risk_level === 'red'
                        ? 'red'
                        : 'amber'
                  }
                  size={86}
                />
              </View>
              <View style={localStyles.overviewMetaCol}>
                <View style={localStyles.overviewBadgeRow}>
                  <Tag tone={getRiskVisual(comparison.latest.risk_level).tone} size="compact">
                    {getRiskVisual(comparison.latest.risk_level).label}
                  </Tag>
                  {comparison.overallDelta !== null ? (
                    <Tag tone={comparison.overallDelta >= 0 ? 'green' : 'amber'} size="compact">
                      {comparison.overallDelta >= 0
                        ? `+${comparison.overallDelta}% vs prior`
                        : `${comparison.overallDelta}% vs prior`}
                    </Tag>
                  ) : null}
                </View>

                <Text style={localStyles.overviewDate}>
                  Recorded {formatShortTimestamp(comparison.latest.date || comparison.latest.created_at)}
                </Text>
                <Text style={localStyles.overviewScaleHint}>
                  Normalized item composite (0–100%) across evaluated domains only.
                </Text>

                {latestId ? (
                  <View style={localStyles.overviewBtnWrap}>
                    <Button
                      label="Inspect Full Domain Breakdown"
                      variant="secondary"
                      size="small"
                      leadingIcon="file-text"
                      fullWidth={false}
                      onPress={() => onOpenAssessment(latestId)}
                    />
                  </View>
                ) : null}
              </View>
            </View>
          </Card>
        ) : null}

        {/* Incomplete assessment separation notice */}
        {trajectory.incompleteCount > 0 ? (
          <View style={localStyles.noticeWrap}>
            <NoticeBanner
              tone="warning"
              title="In-Progress Evaluations"
              message={`${trajectory.incompleteCount} incomplete assessment record${trajectory.incompleteCount === 1 ? '' : 's'} remain excluded from composite trend averages.`}
            />
          </View>
        ) : null}

        {/* 2. Historical Composite Trajectory with Cadence Filter */}
        {trajectory.completedCount >= 1 ? (
          <View style={localStyles.trajectorySection}>
            <View style={localStyles.filterHeader}>
              <Text style={localStyles.filterTitle}>Historical Composite Trajectory</Text>
              <View style={localStyles.filterPills}>
                {CADENCE_FILTERS.map((opt) => {
                  const selected = opt.key === cadence;
                  return (
                    <Pressable
                      key={opt.key}
                      accessibilityRole="button"
                      accessibilityState={{ selected }}
                      onPress={() => setCadence(opt.key)}
                      style={[localStyles.filterPill, selected && localStyles.filterPillActive]}
                    >
                      <Text
                        style={[
                          localStyles.filterText,
                          selected && localStyles.filterTextActive,
                        ]}
                      >
                        {opt.label}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>
            </View>

            <InteractiveTrendChart
              title="Developmental Composite Trend (0–100%)"
              subtitle={
                cadence === 'all'
                  ? `Showing ${trajectory.points.length} completed evaluations`
                  : `${formatAssessmentTypeLabel(cadence)} evaluations (${trajectory.points.length})`
              }
              points={trajectory.points.map((pt, index) => ({
                id: pt.assessmentId || `ass-${index}`,
                shortLabel: pt.shortDate,
                fullLabel: `${pt.shortDate} · ${pt.typeLabel}`,
                value: pt.scorePct,
                meta: `${pt.measuredCount}/${ASSESSMENT_DOMAINS.length} domains measured`,
              }))}
              minValue={0}
              maxValue={100}
              unit="%"
              strokeColor={colors.primary}
              scaleNote={CLINICAL_SCALE_GUIDE.proxyDqNote}
              emptyTitle="No Matching Completed Evaluations"
              emptyDetail={
                cadence === 'all'
                  ? 'A second completed assessment is needed to display a composite trend.'
                  : `No completed ${cadence} assessments found for trend comparison.`
              }
            />

            {trajectory.compatibilityNote ? (
              <View style={localStyles.noticeWrap}>
                <NoticeBanner
                  tone="info"
                  title="Comparison Context"
                  message={trajectory.compatibilityNote}
                />
              </View>
            ) : null}
          </View>
        ) : null}

        {/* 3. Chronological Assessment History */}
        {sorted.length > 0 ? (
          <>
            <SectionHeader title="Evaluation Records" count={sorted.length} />
            {sorted.map((item) => {
              const id = recordId(item);
              const risk = getRiskVisual(item.risk_level);
              const scorePct =
                typeof item.overall_score_pct === 'number' && Number.isFinite(item.overall_score_pct)
                  ? Math.round(item.overall_score_pct)
                  : null;
              const scoresObj = item.domain_scores ?? {};
              const measuredEntries = ASSESSMENT_DOMAINS.filter(
                (d) => typeof scoresObj[d.key] === 'number' && Number.isFinite(scoresObj[d.key])
              );

              return (
                <Card
                  key={id || String(item.date || Math.random())}
                  variant="interactive"
                  leadingIcon="file-text"
                  title={formatAssessmentTypeLabel(item.type)}
                  subtitle={`Conducted ${formatShortTimestamp(item.date || item.created_at)}${scorePct !== null ? ` · Composite ${scorePct}%` : ''}`}
                  onPress={id ? () => onOpenAssessment(id) : undefined}
                  style={localStyles.card}
                >
                  <View style={localStyles.badgeRow}>
                    <Tag tone={risk.tone} size="compact">
                      {risk.label}
                    </Tag>
                    <StatusBadge
                      status={item.is_complete === false ? 'pending' : 'completed'}
                      label={item.is_complete === false ? 'In Progress' : 'Completed'}
                      size="compact"
                    />
                    {measuredEntries.length > 0 ? (
                      <Tag tone="neutral" size="compact">
                        {measuredEntries.length}/{ASSESSMENT_DOMAINS.length} domains
                      </Tag>
                    ) : null}
                  </View>

                  {measuredEntries.length > 0 ? (
                    <View style={localStyles.domainChips}>
                      {measuredEntries.slice(0, 4).map((d) => (
                        <Tag key={d.key} tone="blue" size="compact">
                          {d.title.split(' ')[0]}: {Math.round(Number(scoresObj[d.key]))}%
                        </Tag>
                      ))}
                      {measuredEntries.length > 4 ? (
                        <Tag tone="neutral" size="compact">
                          +{measuredEntries.length - 4} more
                        </Tag>
                      ) : null}
                    </View>
                  ) : null}

                  {role !== 'parent' &&
                  typeof item.general_notes === 'string' &&
                  item.general_notes.trim() ? (
                    <Text style={localStyles.notePreview} numberOfLines={2}>
                      {item.general_notes}
                    </Text>
                  ) : null}
                </Card>
              );
            })}
          </>
        ) : (
          <EmptyState
            title="No clinical assessments recorded"
            detail={
              caps.canCreateAssessment
                ? 'Start a structured clinical assessment to benchmark developmental domains.'
                : 'Completed clinical assessments and domain breakdowns will appear here.'
            }
            icon="file-text"
            actionLabel={caps.canCreateAssessment ? 'Start Assessment' : undefined}
            onAction={caps.canCreateAssessment ? onStartAssessment : undefined}
          />
        )}
      </LoadState>
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    paddingBottom: space.xl,
  },
  ctaWrap: {
    marginBottom: space.md,
  },
  overviewCard: {
    marginBottom: space.md,
  },
  overviewTop: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
    gap: space.md,
  },
  ringCol: {
    minWidth: 96,
    alignItems: 'center',
  },
  overviewMetaCol: {
    flex: 1,
    minWidth: 190,
    gap: space.xs,
  },
  overviewBadgeRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  overviewDate: {
    ...typographyStyles.cardTitle,
  },
  overviewScaleHint: {
    ...typographyStyles.caption,
    color: colors.textMuted,
  },
  overviewBtnWrap: {
    marginTop: space.xxs,
    alignItems: 'flex-start',
  },
  noticeWrap: {
    marginBottom: space.md,
  },
  trajectorySection: {
    marginBottom: space.xs,
  },
  filterHeader: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.xs,
    marginBottom: space.xs,
  },
  filterTitle: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
  },
  filterPills: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 6,
  },
  filterPill: {
    paddingHorizontal: space.sm,
    paddingVertical: 5,
    borderRadius: radius.full,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surface,
    minHeight: 30,
    justifyContent: 'center',
  },
  filterPillActive: {
    backgroundColor: colors.primary,
    borderColor: colors.primary,
  },
  filterText: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
  },
  filterTextActive: {
    color: colors.primaryForeground,
  },
  card: {
    marginBottom: space.sm,
  },
  badgeRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  domainChips: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginTop: space.xs,
  },
  notePreview: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: space.xs,
    fontStyle: 'italic',
  },
});
