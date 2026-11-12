import React, { useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api } from '../../../src/api/session';
import { parseProgressReport, progressDateRange } from '../../../src/api/progressReports';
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
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../../src/components/Ui';
import { color, radius, typography } from '../../../src/theme/tokens';
import { useSafeBack } from '../../../src/navigation/back';

export default function ChildProgressReport() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const { id } = useLocalSearchParams<{ id: string }>();
  const childId = typeof id === 'string' && /^[a-f0-9]{24}$/i.test(id) ? id : '';
  const [range] = useState(() => progressDateRange(new Date()));

  const report = useRemote(async () => {
    if (!childId) throw new Error('Select a valid child record.');
    const response = await api.get<unknown>('/reports/progress', {
      childId,
      from: range.from,
      to: range.to,
    });
    return parseProgressReport(response, childId);
  }, [childId, range.from, range.to]);

  const allowed = [
    'parent',
    'therapist',
    'lead_therapist',
    'center_head',
    'dietician',
    'clinical_psychologist',
  ].includes(state.user?.role ?? '');

  if (!allowed) {
    return (
      <Screen>
        <AppHeader title="Progress Report" onBack={goBack} />
        <Heading title="Clinical Progress Report" />
        <Empty title="Access Restricted" detail="This report is not available for your account role." />
      </Screen>
    );
  }

  const compliancePct = report.data ? Math.round(report.data.compliancePct) : 0;

  return (
    <Screen>
      <AppHeader
        title="Progress Report"
        subtitle="30-Day Developmental Trajectory"
        onBack={() => {
          if (childId) router.push({ pathname: '/(app)/child/[id]', params: { id: childId } });
          else goBack();
        }}
      />

      <Heading
        eyebrow="Clinical Milestone Analytics"
        title="30-Day Trajectory Summary"
        description={`Reporting period: ${range.from} to ${range.to}. Derived from server-verified sessions, clinical ratings and verified home activities.`}
      />

      <LoadState loading={report.loading} error={report.error} retry={() => void report.reload()}>
        {report.data ? (
          <>
            {/* Top Metric Cards */}
            <View style={localStyles.metricsRow}>
              <Panel style={localStyles.metricCard}>
                <Text style={localStyles.metricLabel}>Sessions</Text>
                <Text style={localStyles.metricValue}>
                  {report.data.completedSessions}
                  <Text style={localStyles.metricSub}> / {report.data.totalSessions}</Text>
                </Text>
                <Text style={localStyles.metricFoot}>Completed in period</Text>
              </Panel>

              <Panel style={localStyles.metricCard}>
                <Text style={localStyles.metricLabel}>Activity Logs</Text>
                <Text style={localStyles.metricValue}>{report.data.totalLogged}</Text>
                <Text style={localStyles.metricFoot}>
                  {report.data.approvedLogged} clinically approved
                </Text>
              </Panel>
            </View>

            {/* Verified Compliance Card */}
            <SectionHeading>Verified Engagement Ratio</SectionHeading>
            <Panel style={localStyles.complianceCard}>
              <View style={localStyles.complianceHeader}>
                <View>
                  <Text style={localStyles.complianceTitle}>Activity Adherence</Text>
                  <Text style={localStyles.complianceSub}>
                    Approved recorded logs over total scheduled logs
                  </Text>
                </View>
                <Text style={localStyles.compliancePctText}>{compliancePct}%</Text>
              </View>

              <View
                accessibilityRole="progressbar"
                accessibilityValue={{ min: 0, max: 100, now: compliancePct }}
                style={localStyles.progressTrack}
              >
                <View
                  style={[
                    localStyles.progressFill,
                    {
                      width: `${Math.min(100, Math.max(0, compliancePct))}%`,
                      backgroundColor: compliancePct >= 75 ? color.teal : compliancePct >= 50 ? color.primary : color.warning,
                    },
                  ]}
                />
              </View>

              <NoticeBanner
                tone="info"
                title="Clinical Scope Note"
                message="Adherence percentage measures consistency of recorded activities; it does not replace individualized clinical milestone reviews."
              />
            </Panel>

            {/* Weekly Trend */}
            <SectionHeading count={report.data.weeks.length}>
              Weekly Clinical Performance Trend
            </SectionHeading>

            {report.data.weeks.length ? (
              report.data.weeks.map((w) => (
                <Panel key={`${w.year}-${w.week}`} style={localStyles.weekCard}>
                  <View style={localStyles.weekHeader}>
                    <Text style={localStyles.weekTitle}>{w.label}</Text>
                    <Tag tone={w.completed > 0 ? 'green' : 'neutral'}>
                      {w.completed} / {w.total} sessions
                    </Tag>
                  </View>

                  <View style={localStyles.weekScoreGrid}>
                    <View style={localStyles.domainChip}>
                      <Text style={localStyles.domainChipLabel}>Overall</Text>
                      <Text style={localStyles.domainChipVal}>
                        {w.avgOverall === null ? '—' : w.avgOverall.toFixed(1)}
                      </Text>
                    </View>
                    <View style={localStyles.domainChip}>
                      <Text style={localStyles.domainChipLabel}>Attention</Text>
                      <Text style={localStyles.domainChipVal}>
                        {w.avgAttention !== null && w.avgAttention !== undefined
                          ? w.avgAttention.toFixed(1)
                          : '—'}
                      </Text>
                    </View>
                    <View style={localStyles.domainChip}>
                      <Text style={localStyles.domainChipLabel}>Comms</Text>
                      <Text style={localStyles.domainChipVal}>
                        {w.avgCommunication !== null && w.avgCommunication !== undefined
                          ? w.avgCommunication.toFixed(1)
                          : '—'}
                      </Text>
                    </View>
                    <View style={localStyles.domainChip}>
                      <Text style={localStyles.domainChipLabel}>Motor</Text>
                      <Text style={localStyles.domainChipVal}>
                        {w.avgMotor !== null && w.avgMotor !== undefined
                          ? w.avgMotor.toFixed(1)
                          : '—'}
                      </Text>
                    </View>
                    <View style={localStyles.domainChip}>
                      <Text style={localStyles.domainChipLabel}>Behavior</Text>
                      <Text style={localStyles.domainChipVal}>
                        {w.avgBehavior !== null && w.avgBehavior !== undefined
                          ? w.avgBehavior.toFixed(1)
                          : '—'}
                      </Text>
                    </View>
                  </View>
                </Panel>
              ))
            ) : (
              <Empty
                title="No Sessions in Period"
                detail="There are no completed or scheduled sessions recorded during this 30-day timeframe."
              />
            )}

            <Action
              label="Return to Child Profile"
              secondary
              onPress={() => router.push({ pathname: '/(app)/child/[id]', params: { id: childId } })}
              disabled={!childId}
            />
          </>
        ) : (
          <Empty
            title="No Progress Data"
            detail="The server returned no clinical progress data for this child."
          />
        )}
      </LoadState>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  metricsRow: {
    flexDirection: 'row',
    gap: 12,
    marginBottom: 8,
  },
  metricCard: {
    flex: 1,
    padding: 14,
    gap: 4,
  },
  metricLabel: {
    fontFamily: typography.font,
    fontSize: 12,
    fontWeight: '600',
    color: color.inkMuted,
    textTransform: 'uppercase',
    letterSpacing: 0.5,
  },
  metricValue: {
    fontFamily: typography.font,
    fontSize: 24,
    fontWeight: '800',
    color: color.primary,
  },
  metricSub: {
    fontSize: 14,
    fontWeight: '500',
    color: color.inkMuted,
  },
  metricFoot: {
    fontFamily: typography.font,
    fontSize: 11,
    color: color.inkSecondary,
    marginTop: 2,
  },
  complianceCard: {
    padding: 16,
    gap: 12,
  },
  complianceHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
  },
  complianceTitle: {
    fontFamily: typography.font,
    fontSize: 15,
    fontWeight: '700',
    color: color.ink,
  },
  complianceSub: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
    marginTop: 2,
  },
  compliancePctText: {
    fontFamily: typography.font,
    fontSize: 28,
    fontWeight: '800',
    color: color.teal,
  },
  progressTrack: {
    height: 8,
    borderRadius: radius.full,
    backgroundColor: color.slate100,
    overflow: 'hidden',
  },
  progressFill: {
    height: '100%',
    borderRadius: radius.full,
  },
  weekCard: {
    padding: 14,
    gap: 10,
    marginBottom: 8,
  },
  weekHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  weekTitle: {
    fontFamily: typography.font,
    fontSize: 14,
    fontWeight: '700',
    color: color.ink,
  },
  weekScoreGrid: {
    flexDirection: 'row',
    gap: 8,
  },
  domainChip: {
    flex: 1,
    paddingVertical: 6,
    paddingHorizontal: 8,
    borderRadius: radius.sm,
    backgroundColor: color.slate50,
    borderWidth: 1,
    borderColor: color.divider,
    alignItems: 'center',
  },
  domainChipLabel: {
    fontFamily: typography.font,
    fontSize: 10,
    fontWeight: '600',
    color: color.inkMuted,
    textTransform: 'uppercase',
  },
  domainChipVal: {
    fontFamily: typography.font,
    fontSize: 13,
    fontWeight: '700',
    color: color.ink,
    marginTop: 2,
  },
});
