import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { api } from '../../../src/api/session';
import { ASSESSMENT_DOMAINS } from '../../../src/data/assessmentCatalog';
import { useRemote } from '../../../src/hooks/useRemote';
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
import { prettyDate } from '../../../src/data/domain';
import { color, radius, typography } from '../../../src/theme/tokens';
import { Icon } from '../../../src/components/Icons';
import { useSafeBack } from '../../../src/navigation/back';

type Report = {
  _id: string;
  child_id: string;
  type?: string;
  date?: string;
  overall_score_pct?: number;
  risk_level?: string;
  domain_scores?: Record<string, number | null>;
  previous?: { domain_scores?: Record<string, number | null> } | null;
  score_interpretation?: string;
  has_measurements?: boolean;
  general_notes?: string;
};

function percentage(value: unknown): string {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0 && value <= 100
    ? `${Math.round(value)}%`
    : 'Not measured';
}

function numericScore(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0 && value <= 100
    ? Math.round(value)
    : null;
}

export default function AssessmentDetail() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const router = useRouter();
  const goBack = useSafeBack();
  const validId = typeof id === 'string' && /^[a-f\d]{24}$/.test(id) ? id : '';
  const record = useRemote<Report>(
    () => (validId ? api.get<Report>(`/assessments/${validId}`) : Promise.reject(Error('Invalid assessment identifier.'))),
    [validId]
  );

  const overallPct = record.data?.overall_score_pct;
  const risk = record.data?.risk_level;
  const riskTone = risk === 'green' ? 'green' : risk === 'red' ? 'red' : 'amber';

  return (
    <Screen>
      <AppHeader
        title="Assessment Result"
        subtitle="Measured clinical outcome"
        onBack={goBack}
      />

      <Heading
        eyebrow="Clinical Report"
        title="Assessment Summary"
        description="Measured scores calculated by the authorized NaiviSense backend. This represents developmental milestone measurements, not an autonomous clinical diagnosis."
      />

      <LoadState loading={record.loading} error={record.error} retry={() => void record.reload()}>
        {record.data ? (
          <>
            {/* Overall Score Highlight Card */}
            <Panel style={localStyles.summaryCard}>
              <View style={localStyles.scoreRow}>
                <View style={{ flex: 1 }}>
                  <Text style={localStyles.scoreEyebrow}>Overall Measured Score</Text>
                  <Text style={localStyles.scoreNumber}>
                    {typeof overallPct === 'number' ? `${Math.round(overallPct)}%` : 'Incomplete'}
                  </Text>
                </View>
                <Tag tone={riskTone}>
                  {risk ? `Risk: ${risk.toUpperCase()}` : 'Standard'}
                </Tag>
              </View>

              {typeof overallPct === 'number' && (
                <View style={localStyles.progressTrack}>
                  <View
                    style={[
                      localStyles.progressFill,
                      { width: `${Math.min(100, Math.max(0, overallPct))}%` },
                    ]}
                  />
                </View>
              )}

              <View style={localStyles.metaGrid}>
                <Labeled label="Assessment Type" value={record.data.type ?? 'Standard'} />
                <Labeled label="Recorded On" value={prettyDate(record.data.date)} />
              </View>

              <NoticeBanner
                tone="info"
                title="Clinical Interpretation Notice"
                message="Normalized item score based on observed interactions and parent report. Scores must be interpreted by a certified clinician in the context of comprehensive developmental history."
              />
            </Panel>

            {/* Domain Breakdown */}
            <SectionHeading count={ASSESSMENT_DOMAINS.length}>
              Developmental Domain Breakdown
            </SectionHeading>

            {ASSESSMENT_DOMAINS.map((domain) => {
              const score = record.data?.domain_scores?.[domain.key];
              const scoreNum = numericScore(score);
              const earlier = record.data?.previous?.domain_scores?.[domain.key];
              const earlierNum = numericScore(earlier);

              return (
                <Panel key={domain.key} style={localStyles.domainCard}>
                  <View style={localStyles.domainHeader}>
                    <Text style={localStyles.domainTitle}>{domain.title}</Text>
                    <Text style={localStyles.domainScore}>{percentage(score)}</Text>
                  </View>

                  {scoreNum !== null ? (
                    <View style={localStyles.domainProgressTrack}>
                      <View
                        style={[
                          localStyles.domainProgressFill,
                          {
                            width: `${scoreNum}%`,
                            backgroundColor: scoreNum >= 75 ? color.teal : scoreNum >= 40 ? color.primary : color.warning,
                          },
                        ]}
                      />
                    </View>
                  ) : null}

                  <View style={localStyles.domainFooter}>
                    <Text style={localStyles.domainComparison}>
                      {earlierNum !== null ? `Previous measurement: ${earlierNum}%` : 'Baseline assessment'}
                    </Text>
                    {earlierNum !== null && scoreNum !== null && (
                      <Text
                        style={[
                          localStyles.deltaText,
                          { color: scoreNum >= earlierNum ? color.teal : color.danger },
                        ]}
                      >
                        {scoreNum >= earlierNum ? `+${scoreNum - earlierNum}%` : `${scoreNum - earlierNum}%`}
                      </Text>
                    )}
                  </View>
                </Panel>
              );
            })}

            {/* General Notes */}
            {record.data.general_notes ? (
              <Panel>
                <SectionHeading>Clinical Notes & Observations</SectionHeading>
                <Text style={styles.body}>{record.data.general_notes}</Text>
              </Panel>
            ) : null}

            <Action
              label="Return to Children Directory"
              secondary
              onPress={() => router.replace('/(app)/children')}
            />
          </>
        ) : (
          <Empty title="Assessment not available" detail="The requested assessment record could not be found or is not accessible." />
        )}
      </LoadState>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  summaryCard: {
    padding: 16,
    gap: 12,
  },
  scoreRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
  },
  scoreEyebrow: {
    fontFamily: typography.font,
    fontSize: 12,
    fontWeight: '600',
    color: color.inkMuted,
    textTransform: 'uppercase',
    letterSpacing: 0.5,
  },
  scoreNumber: {
    fontFamily: typography.font,
    fontSize: 32,
    fontWeight: '800',
    color: color.primary,
    marginTop: 2,
  },
  progressTrack: {
    height: 8,
    borderRadius: radius.full,
    backgroundColor: color.slate100,
    overflow: 'hidden',
    marginVertical: 4,
  },
  progressFill: {
    height: '100%',
    backgroundColor: color.teal,
    borderRadius: radius.full,
  },
  metaGrid: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    paddingTop: 8,
    borderTopWidth: 1,
    borderTopColor: color.divider,
  },
  domainCard: {
    padding: 14,
    gap: 6,
  },
  domainHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  domainTitle: {
    fontFamily: typography.font,
    fontSize: 14,
    fontWeight: '700',
    color: color.ink,
    flex: 1,
  },
  domainScore: {
    fontFamily: typography.font,
    fontSize: 14,
    fontWeight: '700',
    color: color.primary,
  },
  domainProgressTrack: {
    height: 6,
    borderRadius: radius.full,
    backgroundColor: color.slate100,
    overflow: 'hidden',
    marginTop: 4,
  },
  domainProgressFill: {
    height: '100%',
    borderRadius: radius.full,
  },
  domainFooter: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginTop: 2,
  },
  domainComparison: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
  },
  deltaText: {
    fontFamily: typography.font,
    fontSize: 12,
    fontWeight: '700',
  },
});
