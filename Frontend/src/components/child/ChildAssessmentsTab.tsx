import React, { useMemo } from 'react';
import { StyleSheet, Text, View } from 'react-native';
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
import { colors, space, typography, typographyStyles } from '../../theme/tokens';
import {
  getRiskVisual,
  summarizeAssessmentComparison,
  type ChildProfileCapabilities,
} from './helpers';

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

/**
 * Chronological clinical assessments workspace showing domain scores, risk tiers,
 * delta against the prior completed evaluation, and therapist-only new-assessment entry.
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
        {comparison.latest && comparison.previous && comparison.overallDelta !== null ? (
          <View style={{ marginBottom: space.md }}>
            <NoticeBanner
              tone="info"
              title="Latest Milestone Shift"
              message={`Latest overall composite is ${comparison.latestScore}% (${comparison.overallDelta >= 0 ? '+' : ''}${comparison.overallDelta}% vs previous evaluation).`}
            />
          </View>
        ) : null}

        {sorted.length > 0 ? (
          sorted.map((item) => {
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
                key={id}
                variant="interactive"
                leadingIcon="file-text"
                title={String(item.type || 'Clinical Assessment').replace(/_/g, ' ')}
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
          })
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
