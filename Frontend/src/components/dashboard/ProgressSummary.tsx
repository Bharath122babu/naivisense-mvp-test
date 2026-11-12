import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { Button, Card, ProgressIndicator, StatusBadge, Tag } from '../Ui';
import { colors, radius, space, typographyStyles } from '../../theme/tokens';
import { extractLatestAssessment } from '../dashboards/helpers';

interface WeeklyRow {
  total?: number;
  completed?: number;
}

interface ComplianceShape {
  total_logged?: number;
  approved?: number;
  percentage?: number;
}

/**
 * Real clinical progress & adherence summary card for Parent dashboard.
 * Uses only measured backend fields from `/parent/child/{cid}/progress`.
 */
export function ProgressSummary({
  childName,
  progress,
  onOpenReport,
}: {
  childName: string;
  progress: Record<string, unknown> | null | undefined;
  onOpenReport: () => void;
}) {
  const compliance = (progress?.compliance ?? {}) as ComplianceShape;
  const totalLogged = Number(compliance.total_logged ?? 0);
  const approved = Number(compliance.approved ?? 0);
  const pct = Number(compliance.percentage ?? 0);

  const weeks = Array.isArray(progress?.sessions_by_week)
    ? (progress!.sessions_by_week as WeeklyRow[])
    : [];
  const totalSessions = weeks.reduce((acc, w) => acc + Number(w.total ?? 0), 0);
  const completedSessions = weeks.reduce((acc, w) => acc + Number(w.completed ?? 0), 0);

  const latest = progress?.latest
    ? extractLatestAssessment([progress.latest as Record<string, unknown>])
    : null;

  return (
    <Card
      variant="standard"
      leadingIcon="trending-up"
      eyebrow="Care Progress"
      title={`${childName}'s Care Engagement`}
      trailing={
        latest?.riskLevel ? (
          <StatusBadge
            status={latest.riskLevel === 'green' ? 'active' : latest.riskLevel === 'red' ? 'warning' : 'pending'}
            label={latest.overallScorePct !== null ? `${latest.overallScorePct}% Score` : 'Evaluated'}
            size="compact"
          />
        ) : undefined
      }
      style={localStyles.card}
    >
      {totalLogged > 0 || totalSessions > 0 || latest ? (
        <View style={localStyles.content}>
          {totalLogged > 0 ? (
            <ProgressIndicator
              value={pct}
              max={100}
              label={`Verified Home & Meal Logs (${approved} of ${totalLogged})`}
              valueText={`${Math.round(pct)}%`}
              tone={pct >= 70 ? 'success' : 'teal'}
            />
          ) : (
            <Text style={localStyles.emptyMetricText}>
              Home activity and meal logs will accumulate adherence progress as you log daily tasks.
            </Text>
          )}

          <View style={localStyles.statsRow}>
            <View style={localStyles.statBox}>
              <Text style={localStyles.statValue}>
                {completedSessions}/{totalSessions}
              </Text>
              <Text style={localStyles.statLabel}>Sessions Completed</Text>
            </View>
            <View style={localStyles.statBox}>
              <Text style={localStyles.statValue}>
                {latest?.overallScorePct !== null && latest?.overallScorePct !== undefined
                  ? `${latest.overallScorePct}%`
                  : '—'}
              </Text>
              <Text style={localStyles.statLabel}>
                {latest ? `Latest ${latest.type}` : 'No Assessment'}
              </Text>
            </View>
          </View>
        </View>
      ) : (
        <Text style={localStyles.emptyMetricText}>
          Progress insights will populate once sessions and home care logs are recorded.
        </Text>
      )}

      <View style={localStyles.footer}>
        <Tag tone="teal" size="compact">
          Clinical Record
        </Tag>
        <Button
          label="View Full Report"
          variant="outline"
          size="small"
          trailingIcon="chevron-right"
          fullWidth={false}
          onPress={onOpenReport}
        />
      </View>
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    marginBottom: space.md,
  },
  content: {
    gap: space.md,
  },
  statsRow: {
    flexDirection: 'row',
    gap: space.sm,
  },
  statBox: {
    flex: 1,
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.sm,
    padding: space.sm,
  },
  statValue: {
    ...typographyStyles.numericData,
    fontSize: 17,
    lineHeight: 22,
    color: colors.primary,
  },
  statLabel: {
    ...typographyStyles.caption,
    fontSize: 11,
    color: colors.textSecondary,
    textTransform: 'capitalize',
    marginTop: 2,
  },
  emptyMetricText: {
    ...typographyStyles.bodySecondary,
  },
  footer: {
    marginTop: space.md,
    paddingTop: space.sm,
    borderTopWidth: 1,
    borderTopColor: colors.borderSubtle,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    flexWrap: 'wrap',
    gap: space.sm,
  },
});
