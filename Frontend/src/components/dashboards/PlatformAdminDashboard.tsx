import React, { useMemo, useState } from 'react';
import { RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { data } from '../../data/repositories';
import { firstName, recordId, type Notice, type User } from '../../data/domain';
import { useRemote } from '../../hooks/useRemote';
import {
  Button,
  Card,
  EmptyState,
  ErrorState,
  LoadState,
  NoticeBanner,
  Screen,
  SectionHeader,
  Tag,
} from '../Ui';
import {
  DashboardHeader,
  DashboardMetricGrid,
  DashboardSkeleton,
  DashboardTwoColumn,
  NotificationSummary,
  PendingActionCard,
  QuickActionsPanel,
  type DashboardMetricItem,
  type QuickActionItem,
} from '../dashboard';
import { colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { formatShortTimestamp, getGreeting, summarizeCentres } from './helpers';

const STATUS_PRIORITY: Record<string, number> = {
  pending: 0,
  suspended: 1,
  active: 2,
  rejected: 3,
};

/**
 * Platform Administrator Governance Dashboard.
 * Strictly tenant-blind: queries only `/admin/centres`, `/admin/jobs`,
 * and own `/notifications`. Never queries tenant clinical endpoints.
 */
export function PlatformAdminDashboard({ user }: { user: User }) {
  const router = useRouter();
  const userId = recordId(user);

  const centres = useRemote<Record<string, unknown>[]>(() => data.centre.approvals(), [userId]);
  const failedJobs = useRemote<Record<string, unknown>[]>(() => data.centre.adminJobs('failed'), [userId]);
  const pendingJobs = useRemote<Record<string, unknown>[]>(() => data.centre.adminJobs('pending'), [userId]);
  const notifications = useRemote<Notice[]>(() => data.utility.notifications(), [userId]);

  const [manualRefreshing, setManualRefreshing] = useState(false);

  const refresh = async () => {
    setManualRefreshing(true);
    try {
      await Promise.allSettled([
        centres.reload(),
        failedJobs.reload(),
        pendingJobs.reload(),
        notifications.reload(),
      ]);
    } finally {
      setManualRefreshing(false);
    }
  };

  const centreList = centres.data ?? [];
  const failedList = failedJobs.data ?? [];
  const pendingList = pendingJobs.data ?? [];

  const pipeline = useMemo(() => summarizeCentres(centreList), [centreList]);
  const prioritizedCentres = useMemo(() => {
    return [...centreList]
      .sort((a, b) => {
        const pa = STATUS_PRIORITY[String(a.status ?? '').toLowerCase()] ?? 9;
        const pb = STATUS_PRIORITY[String(b.status ?? '').toLowerCase()] ?? 9;
        return pa - pb;
      })
      .slice(0, 5);
  }, [centreList]);

  const isInitialLoading = centres.loading && !centres.data && failedJobs.loading && !failedJobs.data;

  const metrics: DashboardMetricItem[] = [
    {
      key: 'pending',
      label: 'Pending Approvals',
      value: pipeline.pending,
      icon: 'shield',
      tone: pipeline.pending > 0 ? 'amber' : 'green',
      onPress: () => router.push('/(app)/centres'),
    },
    {
      key: 'active',
      label: 'Active Centres',
      value: pipeline.active,
      icon: 'centres',
      tone: 'teal',
      onPress: () => router.push('/(app)/centres'),
    },
    {
      key: 'total',
      label: 'Registered Facilities',
      value: pipeline.total,
      icon: 'activity',
      tone: 'blue',
      hint: pipeline.suspended > 0 ? `${pipeline.suspended} suspended` : undefined,
      onPress: () => router.push('/(app)/centres'),
    },
    {
      key: 'jobs',
      label: 'Failed Delivery Jobs',
      value: failedList.length,
      icon: 'alert-triangle',
      tone: failedList.length > 0 ? 'red' : 'green',
      hint: `${pendingList.length} queued`,
    },
  ];

  const platformControls: QuickActionItem[] = [
    {
      key: 'centres',
      title: 'Partner Centres & Approvals',
      description: 'Approve onboarding centres, inspect registration docs, or suspend access.',
      right: pipeline.pending > 0 ? `${pipeline.pending} pending` : undefined,
      icon: 'centres',
      onPress: () => router.push('/(app)/centres'),
    },
    {
      key: 'notifications',
      title: 'Platform Notifications',
      description: 'Inspect platform-level alerts and onboarding events.',
      icon: 'bell',
      onPress: () => router.push('/(app)/notifications'),
    },
    {
      key: 'more',
      title: 'Account & Governance Directory',
      description: 'Manage administrator credentials and security settings.',
      icon: 'user',
      onPress: () => router.push('/(app)/more'),
    },
  ];

  const primaryColumn = (
    <View>
      <SectionHeader
        title="Partner Centre Onboarding"
        count={centreList.length}
        actionLabel="Manage all"
        onAction={() => router.push('/(app)/centres')}
      />
      <LoadState
        loading={centres.loading && !centres.data}
        error={centres.error}
        retry={() => void centres.reload()}
      >
        {prioritizedCentres.length > 0 ? (
          prioritizedCentres.map((row, idx) => {
            const status = String(row.status ?? 'pending').toLowerCase();
            const centreCode = row.centre_code ? ` · Code: ${String(row.centre_code)}` : '';
            const cityLabel = row.city ? ` · ${String(row.city)}` : '';
            return (
              <PendingActionCard
                key={recordId(row) || idx}
                status={status}
                statusLabel={status === 'suspended' ? 'Suspended' : undefined}
                icon="centres"
                tone={
                  status === 'active'
                    ? 'teal'
                    : status === 'suspended' || status === 'rejected'
                      ? 'danger'
                      : 'warning'
                }
                meta={formatShortTimestamp(row.created_at)}
                title={String(row.center_name || 'Clinical Care Centre')}
                subtitle={`Head: ${String(row.head_name || 'Unassigned')}${cityLabel}${centreCode}`}
                actionLabel={status === 'pending' || status === 'suspended' ? 'Review Centre' : undefined}
                onAction={
                  status === 'pending' || status === 'suspended'
                    ? () => router.push('/(app)/centres')
                    : undefined
                }
                onPress={() => router.push('/(app)/centres')}
              />
            );
          })
        ) : (
          <EmptyState
            title="No partner centres registered"
            detail="Submitted care centre applications will appear here for platform governance review."
            icon="centres"
          />
        )}
      </LoadState>

      <SectionHeader
        title="Background Job Queue Health"
        count={failedList.length}
      />
      <LoadState
        loading={failedJobs.loading && !failedJobs.data}
        error={failedJobs.error}
        retry={() => void Promise.allSettled([failedJobs.reload(), pendingJobs.reload()])}
      >
        {failedList.length > 0 ? (
          failedList.slice(0, 4).map((job, idx) => {
            const kind = String(job.kind || 'job').replace(/_/g, ' ');
            const errorCode = String(job.error_code || 'DELIVERY_ERROR');
            const attempts = Number(job.attempts ?? 0);
            const mayDelivered = Boolean(job.delivery_may_have_occurred);
            return (
              <PendingActionCard
                key={String(job.id || idx)}
                tagLabel={errorCode}
                tagTone="red"
                status="failed"
                icon="alert-triangle"
                tone="danger"
                meta={formatShortTimestamp(job.updated_at ?? job.created_at)}
                title={`${kind} · ${attempts} attempt${attempts === 1 ? '' : 's'}`}
                subtitle={
                  mayDelivered
                    ? 'External delivery may have occurred — verify delivery logs before re-queuing.'
                    : 'Background worker failed after retry backoff window.'
                }
              />
            );
          })
        ) : (
          <Card
            variant="status"
            status="active"
            statusLabel="Healthy"
            leadingIcon="check-circle"
            eyebrow="Worker Queue Telemetry"
            title="No Failed Background Jobs"
            subtitle={`${pendingList.length} background job${pendingList.length === 1 ? '' : 's'} currently pending delivery.`}
            style={localStyles.healthCard}
          />
        )}
      </LoadState>
    </View>
  );

  const secondaryColumn = (
    <View>
      <NotificationSummary
        notices={notifications.data}
        onOpenInbox={() => router.push('/(app)/notifications')}
      />

      <Card
        variant="standard"
        leadingIcon="centres"
        eyebrow="Registry Breakdown"
        title="Tenant Standing Summary"
        trailing={
          <Tag tone={pipeline.pending > 0 ? 'amber' : 'teal'} size="compact">
            {pipeline.total} total
          </Tag>
        }
        style={localStyles.summaryCard}
      >
        <View style={localStyles.breakdownGrid}>
          <View style={localStyles.breakdownBox}>
            <Text style={localStyles.breakdownValue}>{pipeline.active}</Text>
            <Text style={localStyles.breakdownLabel}>Active</Text>
          </View>
          <View style={localStyles.breakdownBox}>
            <Text style={[localStyles.breakdownValue, pipeline.pending > 0 && localStyles.warnValue]}>
              {pipeline.pending}
            </Text>
            <Text style={localStyles.breakdownLabel}>Pending</Text>
          </View>
          <View style={localStyles.breakdownBox}>
            <Text style={[localStyles.breakdownValue, pipeline.suspended > 0 && localStyles.dangerValue]}>
              {pipeline.suspended}
            </Text>
            <Text style={localStyles.breakdownLabel}>Suspended</Text>
          </View>
          <View style={localStyles.breakdownBox}>
            <Text style={localStyles.breakdownValue}>{pipeline.rejected}</Text>
            <Text style={localStyles.breakdownLabel}>Rejected</Text>
          </View>
        </View>
        <View style={localStyles.cardActionRow}>
          <Button
            label="Open Centre Registry"
            variant="outline"
            size="small"
            trailingIcon="chevron-right"
            fullWidth={false}
            onPress={() => router.push('/(app)/centres')}
          />
        </View>
      </Card>

      <SectionHeader title="Platform Controls" />
      <QuickActionsPanel actions={platformControls} />
    </View>
  );

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={manualRefreshing}
          onRefresh={() => void refresh()}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <DashboardHeader
        eyebrow="Platform Governance"
        title={`${getGreeting()}, ${firstName(user.name)}`}
        subtitle="Approve partner centres, enforce operational governance, and monitor background delivery health."
        roleLabel="Platform Admin"
        roleTone="purple"
        metaPill={
          pipeline.pending > 0
            ? `${pipeline.pending} Pending Approval${pipeline.pending === 1 ? '' : 's'}`
            : 'Governance Clear'
        }
        metaTone={pipeline.pending > 0 ? 'amber' : 'teal'}
      />

      {isInitialLoading ? (
        <DashboardSkeleton />
      ) : centres.error && failedJobs.error ? (
        <ErrorState
          title="Could not load platform governance"
          message={centres.error}
          onRetry={() => void refresh()}
        />
      ) : (
        <>
          {pipeline.pending > 0 || failedList.length > 0 ? (
            <NoticeBanner
              tone="warning"
              title={
                pipeline.pending > 0
                  ? `${pipeline.pending} Centre Application${pipeline.pending > 1 ? 's' : ''} Pending Review`
                  : `${failedList.length} Failed Background Job${failedList.length > 1 ? 's' : ''}`
              }
              message={
                pipeline.pending > 0
                  ? 'Review registration credentials before activating new centre tenants.'
                  : 'Inspect delivery job error codes before dispositioning failed workers.'
              }
            />
          ) : null}
          <DashboardMetricGrid items={metrics} loading={centres.loading && failedJobs.loading} />
          <DashboardTwoColumn primary={primaryColumn} secondary={secondaryColumn} />
        </>
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  healthCard: {
    marginBottom: space.md,
  },
  summaryCard: {
    marginBottom: space.md,
  },
  breakdownGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  breakdownBox: {
    flex: 1,
    minWidth: '45%',
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.sm,
    padding: space.sm,
  },
  breakdownValue: {
    ...typographyStyles.numericData,
    fontSize: 18,
    lineHeight: 24,
    color: colors.primary,
  },
  warnValue: {
    color: colors.warning,
  },
  dangerValue: {
    color: colors.error,
  },
  breakdownLabel: {
    ...typographyStyles.caption,
    fontSize: 11,
    fontWeight: typography.weight.regular,
    marginTop: 2,
  },
  cardActionRow: {
    marginTop: space.md,
    paddingTop: space.sm,
    borderTopWidth: 1,
    borderTopColor: colors.borderSubtle,
  },
});
