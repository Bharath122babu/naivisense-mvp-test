import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import type { AssessmentRecord, Role } from '../../data/domain';
import { recordId } from '../../data/domain';
import type { AssessmentDomainComparisonRow } from '../child/helpers';
import { BottomSheet, NoticeBanner, ProgressIndicator, Tag } from '../Ui';
import { InteractiveTrendChart } from './InteractiveTrendChart';
import {
  DOMAIN_SCORING_EXPLANATIONS,
  extractDomainHistory,
  getAssessmentDomainMeta,
  summarizeDomainItemsForRecord,
} from './analyticsSpecs';

export interface DomainDetailSheetProps {
  visible: boolean;
  onClose: () => void;
  domainRow: AssessmentDomainComparisonRow | null;
  record: AssessmentRecord | null | undefined;
  assessments: AssessmentRecord[] | null | undefined;
  role?: Role | string;
}

/**
 * Interactive BottomSheet presenting longitudinal progression, scoring rules,
 * and (for clinical staff only) item-level measurements for any of the 15 clinical domains.
 */
export function DomainDetailSheet({
  visible,
  onClose,
  domainRow,
  record,
  assessments,
  role,
}: DomainDetailSheetProps) {
  if (!domainRow) {
    return (
      <BottomSheet visible={visible} onClose={onClose} title="Domain Details">
        <View />
      </BottomSheet>
    );
  }

  const meta = getAssessmentDomainMeta(domainRow.key);
  const scoring = DOMAIN_SCORING_EXPLANATIONS[domainRow.type];
  const history = extractDomainHistory(assessments, domainRow.key);
  const itemRows = summarizeDomainItemsForRecord(record, domainRow.key, role);
  const activeAssessmentId = record ? recordId(record) : undefined;

  return (
    <BottomSheet
      visible={visible}
      onClose={onClose}
      title={domainRow.title}
      subtitle={`${scoring.badge} · ${meta?.items.length ?? 0} cataloged items`}
    >
      <View style={localStyles.container}>
        {/* Score Summary Card */}
        <View style={localStyles.scoreCard}>
          <View style={localStyles.scoreHeader}>
            <View style={{ flex: 1 }}>
              <Text style={localStyles.scoreLabel}>Measured Score</Text>
              <Text style={localStyles.scoreValue}>
                {domainRow.latestPct !== null ? `${domainRow.latestPct}%` : 'Not measured'}
              </Text>
            </View>
            {domainRow.delta !== null ? (
              <Tag tone={domainRow.delta >= 0 ? 'green' : 'amber'} size="compact">
                {domainRow.delta >= 0 ? `+${domainRow.delta}% vs prior` : `${domainRow.delta}% vs prior`}
              </Tag>
            ) : null}
          </View>

          {domainRow.latestPct !== null ? (
            <ProgressIndicator
              value={domainRow.latestPct}
              showPercentage={false}
              tone={
                domainRow.latestPct >= 70
                  ? 'teal'
                  : domainRow.latestPct >= 40
                    ? 'primary'
                    : 'warning'
              }
            />
          ) : null}

          {domainRow.previousPct !== null ? (
            <Text style={localStyles.priorNote}>
              Prior evaluation score: {domainRow.previousPct}%
            </Text>
          ) : (
            <Text style={localStyles.priorNote}>No prior measurement recorded in this domain.</Text>
          )}
        </View>

        {/* Scoring Rule Transparency */}
        <NoticeBanner
          tone="info"
          title={scoring.scaleLabel}
          message={`${scoring.explanation} ${scoring.higherMeaning}`}
        />

        {/* Historical Trend in this Specific Domain */}
        {history.length >= 2 ? (
          <InteractiveTrendChart
            title={`${domainRow.title} Progression`}
            subtitle={`Across ${history.length} evaluations where this domain was measured`}
            points={history.map((pt, index) => ({
              id: pt.assessmentId || `${domainRow.key}-${index}`,
              shortLabel: pt.shortDate,
              fullLabel: `${pt.shortDate} · ${pt.typeLabel}`,
              value: pt.scorePct,
              meta: pt.typeLabel,
            }))}
            minValue={0}
            maxValue={100}
            unit="%"
            strokeColor={colors.accent}
            highlightPointId={activeAssessmentId}
          />
        ) : null}

        {/* Item-Level Clinical Breakdown (Clinician / Staff Only; Redacted from Parent) */}
        {role !== 'parent' && role !== 'platform_admin' && itemRows.length > 0 ? (
          <View style={localStyles.itemsSection}>
            <Text style={localStyles.sectionTitle}>
              Evaluated Clinical Items ({itemRows.length}/{meta?.items.length ?? itemRows.length})
            </Text>
            <View style={localStyles.itemsList}>
              {itemRows.map((item) => (
                <View key={item.itemKey} style={localStyles.itemCard}>
                  <View style={localStyles.itemTop}>
                    <Text style={localStyles.itemLabel}>{item.label}</Text>
                    <Tag tone={item.tone} size="compact">
                      {item.summary}
                    </Tag>
                  </View>
                  {item.detail ? <Text style={localStyles.itemDetail}>{item.detail}</Text> : null}
                </View>
              ))}
            </View>
          </View>
        ) : role === 'parent' ? (
          <Text style={localStyles.privacyFooter}>
            Individual clinical test item sheets remain restricted to your therapy team. Domain percentages summarize verified overall readiness in this area.
          </Text>
        ) : null}
      </View>
    </BottomSheet>
  );
}

const localStyles = StyleSheet.create({
  container: {
    gap: space.md,
  },
  scoreCard: {
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    padding: space.md,
    gap: space.sm,
  },
  scoreHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
  },
  scoreLabel: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    textTransform: 'uppercase',
  },
  scoreValue: {
    ...typographyStyles.numericData,
    fontSize: typography.size.titleLg,
    color: colors.primary,
  },
  priorNote: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  itemsSection: {
    gap: space.xs,
  },
  sectionTitle: {
    ...typographyStyles.cardTitle,
  },
  itemsList: {
    gap: space.xs,
  },
  itemCard: {
    backgroundColor: colors.surface,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    padding: space.sm,
    gap: 4,
  },
  itemTop: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  itemLabel: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
    flex: 1,
    minWidth: 140,
  },
  itemDetail: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textMuted,
  },
  privacyFooter: {
    ...typographyStyles.caption,
    color: colors.textMuted,
  },
});
