import React, { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api } from '../../../src/api/session';
import { data } from '../../../src/data/repositories';
import { ASSESSMENT_DOMAINS } from '../../../src/data/assessmentCatalog';
import { prettyDate, type AssessmentRecord, type Child } from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
import {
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
  buildAssessmentTrajectory,
  CLINICAL_SCALE_GUIDE,
  DomainBarChart,
  DomainDetailSheet,
  formatAssessmentTypeLabel,
  InteractiveTrendChart,
  ProgressRing,
  readAssessmentDomainScore,
} from '../../../src/components/analytics';
import {
  getRiskVisual,
  isValidObjectId,
  type AssessmentDomainComparisonRow,
} from '../../../src/components/child/helpers';
import { useSafeBack } from '../../../src/navigation/back';
import { colors, space, typography, typographyStyles } from '../../../src/theme/tokens';

/**
 * Assessment Result & Domain Analytics Screen (`/(app)/assessment/[id]`).
 * Displays normalized composite score ring, historical trajectory across completed assessments,
 * interactive 15-domain bar comparison, and role-safe item detail sheet.
 */
export default function AssessmentDetail() {
  const { id } = useLocalSearchParams<{ id?: string | string[] }>();
  const rawId = Array.isArray(id) ? id[0] : id;
  const assessmentId = typeof rawId === 'string' && isValidObjectId(rawId) ? rawId.trim() : '';

  const { state } = useAuth();
  const role = state.user?.role;
  const router = useRouter();
  const goBack = useSafeBack();

  const [showUnmeasured, setShowUnmeasured] = useState(false);
  const [selectedDomain, setSelectedDomain] = useState<AssessmentDomainComparisonRow | null>(null);

  const record = useRemote<AssessmentRecord>(
    () =>
      assessmentId
        ? api.get<AssessmentRecord>(`/assessments/${assessmentId}`)
        : Promise.reject(new Error('Invalid assessment identifier.')),
    [assessmentId]
  );

  const childId = record.data?.child_id && isValidObjectId(record.data.child_id) ? record.data.child_id : '';

  const child = useRemote<Child | null>(
    () => (childId ? data.children.one(childId).catch(() => null) : Promise.resolve(null)),
    [childId]
  );

  const history = useRemote<AssessmentRecord[]>(
    () => (childId ? data.care.assessment(childId).catch(() => []) : Promise.resolve([])),
    [childId]
  );

  const domainRows = useMemo<AssessmentDomainComparisonRow[]>(() => {
    if (!record.data) return [];
    const prev = record.data.previous;
    return ASSESSMENT_DOMAINS.map((d) => {
      const latestPct = readAssessmentDomainScore(record.data, d.key);
      const previousPct = readAssessmentDomainScore(prev, d.key);
      const delta = latestPct !== null && previousPct !== null ? latestPct - previousPct : null;
      return {
        key: d.key,
        title: d.title,
        type: d.type,
        latestPct,
        previousPct,
        delta,
      };
    });
  }, [record.data]);

  const measuredCount = domainRows.filter((r) => r.latestPct !== null).length;

  const trajectory = useMemo(
    () => buildAssessmentTrajectory(history.data, 'all'),
    [history.data]
  );

  if (role === 'platform_admin') {
    return (
      <Screen>
        <PageHeader title="Assessment Analytics" subtitle="Clinical Access Restricted" onBack={goBack} />
        <EmptyState
          icon="shield"
          title="Clinical Assessment Restricted"
          detail="Platform administrators govern centre onboarding rather than individual child clinical assessments."
        />
      </Screen>
    );
  }

  const overallPct =
    typeof record.data?.overall_score_pct === 'number' && Number.isFinite(record.data.overall_score_pct)
      ? Math.round(record.data.overall_score_pct)
      : null;
  const risk = getRiskVisual(record.data?.risk_level);

  return (
    <Screen>
      <PageHeader
        title={child.data?.name ? `${child.data.name} · Assessment` : 'Assessment Analytics'}
        subtitle={record.data ? formatAssessmentTypeLabel(record.data.type) : 'Domain Breakdown'}
        onBack={goBack}
      />

      <LoadState loading={record.loading} error={record.error} retry={() => void record.reload()}>
        {record.data ? (
          <View style={localStyles.contentStack}>
            {/* 1. Composite Hero Card */}
            <Card variant="clinical" style={localStyles.heroCard}>
              <View style={localStyles.heroTop}>
                <ProgressRing
                  percentage={overallPct}
                  label="Normalized Score"
                  caption="0–100% scale"
                  tone={
                    record.data.risk_level === 'green'
                      ? 'teal'
                      : record.data.risk_level === 'red'
                        ? 'red'
                        : 'amber'
                  }
                  size={92}
                />
                <View style={localStyles.heroMeta}>
                  <View style={localStyles.badgeRow}>
                    <Tag tone={risk.tone} size="compact">
                      {risk.label}
                    </Tag>
                    <Tag tone="blue" size="compact">
                      {formatAssessmentTypeLabel(record.data.type)}
                    </Tag>
                  </View>

                  <Text style={localStyles.heroDate}>
                    Recorded {prettyDate(record.data.date || record.data.created_at)}
                  </Text>
                  <Text style={localStyles.heroCount}>
                    {measuredCount} of {ASSESSMENT_DOMAINS.length} domains evaluated
                  </Text>
                </View>
              </View>

              <NoticeBanner
                tone="info"
                title="Normalized Score Interpretation"
                message={CLINICAL_SCALE_GUIDE.proxyDqNote}
              />
            </Card>

            {/* 2. Historical Composite Trajectory across child's evaluations */}
            {trajectory.points.length >= 2 ? (
              <>
                <SectionHeader title="Historical Composite Comparison" count={trajectory.points.length} />
                <InteractiveTrendChart
                  title="Developmental Assessment Progression"
                  subtitle="Highlighted point indicates this evaluation"
                  points={trajectory.points.map((pt, index) => ({
                    id: pt.assessmentId || `hist-${index}`,
                    shortLabel: pt.shortDate,
                    fullLabel: `${pt.shortDate} · ${pt.typeLabel}`,
                    value: pt.scorePct,
                    meta: `${pt.measuredCount}/15 domains evaluated`,
                  }))}
                  minValue={0}
                  maxValue={100}
                  unit="%"
                  strokeColor={colors.primary}
                  highlightPointId={assessmentId}
                  scaleNote={trajectory.compatibilityNote ?? undefined}
                />
              </>
            ) : null}

            {/* 3. Interactive 15-Domain Breakdown */}
            <SectionHeader title="Domain Breakdown" count={measuredCount} />
            <Card variant="standard" style={localStyles.domainSectionCard}>
              <Text style={localStyles.tapHint}>
                Tap any domain bar to inspect scoring rules, historical progression
                {role !== 'parent' ? ', and evaluated clinical items.' : '.'}
              </Text>

              {measuredCount > 0 ? (
                <DomainBarChart
                  rows={domainRows}
                  showUnmeasured={showUnmeasured}
                  onSelectDomain={(row) => setSelectedDomain(row)}
                />
              ) : (
                <EmptyState
                  icon="file-text"
                  title="No Measured Domains Populated"
                  detail="Domain scores are empty on this assessment record."
                />
              )}

              {measuredCount < ASSESSMENT_DOMAINS.length ? (
                <Pressable
                  accessibilityRole="button"
                  onPress={() => setShowUnmeasured((prev) => !prev)}
                  style={localStyles.toggleBtn}
                >
                  <Text style={localStyles.toggleText}>
                    {showUnmeasured
                      ? 'Hide unmeasured domains'
                      : `Show all ${ASSESSMENT_DOMAINS.length} domains (${ASSESSMENT_DOMAINS.length - measuredCount} not measured)`}
                  </Text>
                </Pressable>
              ) : null}
            </Card>

            {/* 4. Clinical Notes (Redacted from parents by server, guarded in UI as well) */}
            {role !== 'parent' &&
            typeof record.data.general_notes === 'string' &&
            record.data.general_notes.trim() ? (
              <>
                <SectionHeader title="Clinical Notes & Observations" />
                <Card variant="standard">
                  <Text style={localStyles.notesBody}>{record.data.general_notes}</Text>
                </Card>
              </>
            ) : null}

            {/* 5. Actions */}
            <View style={localStyles.actionsStack}>
              {childId ? (
                <>
                  <Button
                    label="Open Child Profile"
                    variant="secondary"
                    leadingIcon="user"
                    onPress={() =>
                      router.push({ pathname: '/(app)/child/[id]', params: { id: childId } })
                    }
                  />
                  <Button
                    label="Open Clinical Progress Report"
                    variant="outline"
                    leadingIcon="activity"
                    onPress={() =>
                      router.push({ pathname: '/(app)/report/[id]', params: { id: childId } })
                    }
                  />
                </>
              ) : (
                <Button
                  label="Return to Children Directory"
                  variant="secondary"
                  onPress={() => router.replace('/(app)/children')}
                />
              )}
            </View>
          </View>
        ) : (
          <EmptyState
            icon="file-text"
            title="Assessment Not Available"
            detail="The requested assessment record could not be found or is outside your centre access."
          />
        )}
      </LoadState>

      <DomainDetailSheet
        visible={Boolean(selectedDomain)}
        onClose={() => setSelectedDomain(null)}
        domainRow={selectedDomain}
        record={record.data}
        assessments={history.data}
        role={role}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  contentStack: {
    gap: space.md,
    paddingBottom: space.xl,
  },
  heroCard: {
    gap: space.md,
  },
  heroTop: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
    gap: space.md,
  },
  heroMeta: {
    flex: 1,
    minWidth: 190,
    gap: space.xs,
  },
  badgeRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  heroDate: {
    ...typographyStyles.cardTitle,
  },
  heroCount: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  domainSectionCard: {
    gap: space.sm,
  },
  tapHint: {
    ...typographyStyles.caption,
    color: colors.textMuted,
  },
  toggleBtn: {
    alignSelf: 'flex-start',
    paddingVertical: space.xxs,
  },
  toggleText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.accent,
  },
  notesBody: {
    ...typographyStyles.body,
    color: colors.textPrimary,
    lineHeight: 22,
  },
  actionsStack: {
    gap: space.sm,
  },
});
