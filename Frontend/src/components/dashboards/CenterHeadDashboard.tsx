import React, { useMemo, useState } from 'react';
import { RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { data } from '../../data/repositories';
import {
  recordId,
  type CentreProfile,
  type Child,
  type Concern,
  type Notice,
  type Session,
  type User,
} from '../../data/domain';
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
import { ChildCard } from '../DomainCard';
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
import { colors, radius, space, typographyStyles } from '../../theme/tokens';
import {
  formatShortTimestamp,
  parsePaymentSummary,
  resolveChildMap,
  resolveChildName,
} from './helpers';

export function CenterHeadDashboard({ user }: { user: User }) {
  const router = useRouter();
  const userId = recordId(user);

  const centre = useRemote<CentreProfile>(() => data.centre.profile(), [userId]);
  const children = useRemote<Child[]>(() => data.children.list(), [userId]);
  const therapists = useRemote<Record<string, unknown>[]>(() => data.users.therapists(), [userId]);
  const requests = useRemote<Record<string, unknown>[]>(() => data.centre.requests(), [userId]);
  const verification = useRemote<Record<string, unknown>[]>(() => data.utility.verification(), [userId]);
  const paymentsSummary = useRemote<Record<string, unknown>>(() => data.centre.paymentsSummary(), [userId]);
  const feedbackSummary = useRemote<Record<string, unknown>>(() => data.sessions.feedbackSummary(30), [userId]);
  const upcoming = useRemote<Session[]>(() => data.sessions.upcoming(), [userId]);
  const concerns = useRemote<Concern[]>(() => data.concerns.list(undefined, 'open'), [userId]);
  const notifications = useRemote<Notice[]>(() => data.utility.notifications(), [userId]);

  const [manualRefreshing, setManualRefreshing] = useState(false);

  const refresh = async () => {
    setManualRefreshing(true);
    try {
      await Promise.allSettled([
        centre.reload(),
        children.reload(),
        therapists.reload(),
        requests.reload(),
        verification.reload(),
        paymentsSummary.reload(),
        feedbackSummary.reload(),
        upcoming.reload(),
        concerns.reload(),
        notifications.reload(),
      ]);
    } finally {
      setManualRefreshing(false);
    }
  };

  const centreName = centre.data?.center_name || 'Care Centre';
  const centreCode = centre.data?.centre_code;
  const childrenList = children.data ?? [];
  const childMap = useMemo(() => resolveChildMap(childrenList), [childrenList]);
  const therapistList = therapists.data ?? [];
  const joinRequests = requests.data ?? [];
  const pendingVerifications = verification.data ?? [];
  const openConcerns = concerns.data ?? [];
  const paymentTotals = useMemo(() => parsePaymentSummary(paymentsSummary.data), [paymentsSummary.data]);

  const avgRating =
    typeof feedbackSummary.data?.average_rating === 'number'
      ? feedbackSummary.data.average_rating.toFixed(1)
      : null;
  const ratingCount = Number(feedbackSummary.data?.count ?? 0);

  const isInitialLoading = centre.loading && !centre.data && children.loading && !children.data;

  const metrics: DashboardMetricItem[] = [
    {
      key: 'children',
      label: 'Enrolled Children',
      value: childrenList.length,
      icon: 'users',
      tone: 'teal',
      onPress: () => router.push('/(app)/children'),
    },
    {
      key: 'therapists',
      label: 'Active Therapists',
      value: therapistList.length,
      icon: 'activity',
      tone: 'blue',
      onPress: () => router.push('/(app)/team'),
    },
    {
      key: 'requests',
      label: 'Join Requests',
      value: joinRequests.length,
      icon: 'user',
      tone: joinRequests.length > 0 ? 'amber' : 'neutral',
      onPress: () => router.push('/(app)/join-requests'),
    },
    {
      key: 'payments',
      label: 'Pending Invoices',
      value: paymentTotals.pendingCount,
      icon: 'credit-card',
      tone: paymentTotals.pendingCount > 0 ? 'amber' : 'green',
      hint: paymentTotals.pendingFormatted,
      onPress: () => router.push('/(app)/payments'),
    },
  ];

  const governanceActions: QuickActionItem[] = [
    {
      key: 'join',
      title: 'Membership Applications',
      description: 'Review and approve parent and specialist join requests.',
      right: joinRequests.length > 0 ? `${joinRequests.length} pending` : undefined,
      icon: 'users',
      onPress: () => router.push('/(app)/join-requests'),
    },
    {
      key: 'team',
      title: 'Team & Specialists',
      description: 'View therapists, lead therapists, dieticians, and psychologists.',
      icon: 'activity',
      onPress: () => router.push('/(app)/team'),
    },
    {
      key: 'payments',
      title: 'Payments & Billing',
      description: 'Track collected fees, pending invoices, and ledger status.',
      icon: 'credit-card',
      onPress: () => router.push('/(app)/payments'),
    },
    {
      key: 'centre',
      title: 'Centre Profile & Geofence',
      description: 'Configure address, timezone, registration proof, and check-in radius.',
      icon: 'centres',
      onPress: () => router.push('/(app)/centre'),
    },
    {
      key: 'workspace',
      title: 'Clinical AI Workspace',
      description: 'Oversee reference-backed clinical care drafting and tools.',
      icon: 'workspace',
      onPress: () => router.push('/(app)/workspace'),
    },
  ];

  const primaryColumn = (
    <View>
      <SectionHeader
        title="Pending Join Requests"
        count={joinRequests.length}
        actionLabel="Review queue"
        onAction={() => router.push('/(app)/join-requests')}
      />
      <LoadState
        loading={requests.loading && !requests.data}
        error={requests.error}
        retry={() => void requests.reload()}
      >
        {joinRequests.length > 0 ? (
          joinRequests.slice(0, 3).map((req, idx) => {
            const requestedRole = String(req.requested_role ?? 'member').replace(/_/g, ' ');
            return (
              <PendingActionCard
                key={String(req._id || idx)}
                tagLabel={requestedRole.toUpperCase()}
                tagTone="blue"
                icon="user"
                tone="primary"
                meta={formatShortTimestamp(req.created_at)}
                title={String(req.name || req.phone || 'Applicant')}
                subtitle={`Phone: ${String(req.phone || 'Not provided')}${req.email ? ` · ${String(req.email)}` : ''}`}
                onPress={() => router.push('/(app)/join-requests')}
              />
            );
          })
        ) : (
          <EmptyState
            title="No pending join requests"
            detail="New parent and clinician membership requests using your centre code will appear here."
            icon="check-circle"
          />
        )}
      </LoadState>

      <SectionHeader
        title="Operations & Clinical Attention"
        count={pendingVerifications.length + openConcerns.length}
      />
      {pendingVerifications.length > 0 || openConcerns.length > 0 ? (
        <View>
          {pendingVerifications.length > 0 ? (
            <PendingActionCard
              tagLabel="VERIFICATIONS"
              tagTone="teal"
              icon="shield"
              tone="teal"
              title={`${pendingVerifications.length} Care Log${pendingVerifications.length > 1 ? 's' : ''} Pending Verification`}
              subtitle="Parent home activities, diet meals, and attendance awaiting staff sign-off."
              actionLabel="Review Logs"
              onAction={() => router.push('/(app)/verification')}
              onPress={() => router.push('/(app)/verification')}
            />
          ) : null}
          {openConcerns.slice(0, 2).map((c) => (
            <PendingActionCard
              key={`ch-c-${recordId(c)}`}
              tagLabel={c.category.toUpperCase()}
              tagTone="amber"
              icon="alert-circle"
              tone="warning"
              meta={formatShortTimestamp(c.created_at)}
              title={`${resolveChildName(c.child_id, childMap, 'Enrolled child')}: ${c.description}`}
              subtitle={`Raised by ${c.created_by_role.replace(/_/g, ' ')}`}
              onPress={() =>
                router.push({ pathname: '/(app)/concerns', params: { childId: c.child_id } })
              }
            />
          ))}
        </View>
      ) : (
        <EmptyState
          title="Operations running smoothly"
          detail="All submitted care verifications and clinical concerns are resolved."
          icon="check-circle"
        />
      )}

      <SectionHeader
        title="Children Directory"
        count={childrenList.length}
        actionLabel="Enroll child"
        onAction={() => router.push('/(app)/child/new')}
      />
      <LoadState
        loading={children.loading && !children.data}
        error={children.error}
        retry={() => void children.reload()}
      >
        {childrenList.length > 0 ? (
          childrenList.slice(0, 3).map((child) => (
            <ChildCard
              key={recordId(child)}
              child={child}
              onPress={() =>
                router.push({ pathname: '/(app)/child/[id]', params: { id: recordId(child) } })
              }
            />
          ))
        ) : (
          <EmptyState
            title="No children enrolled yet"
            detail="Enroll a child profile to begin therapy assignments and scheduling."
            icon="users"
            actionLabel="Enroll child"
            onAction={() => router.push('/(app)/child/new')}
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
        leadingIcon="credit-card"
        eyebrow="Billing & Ledger"
        title={`Financial Summary (${paymentTotals.currency})`}
        trailing={
          <Tag tone={paymentTotals.pendingCount > 0 ? 'amber' : 'green'} size="compact">
            {paymentTotals.totalCount} total
          </Tag>
        }
        style={localStyles.summaryCard}
      >
        <View style={localStyles.financeGrid}>
          <View style={localStyles.financeBox}>
            <Text style={localStyles.financeValue}>{paymentTotals.collectedFormatted}</Text>
            <Text style={localStyles.financeLabel}>Collected</Text>
          </View>
          <View style={localStyles.financeBox}>
            <Text style={[localStyles.financeValue, paymentTotals.pendingCount > 0 && localStyles.warnText]}>
              {paymentTotals.pendingFormatted}
            </Text>
            <Text style={localStyles.financeLabel}>{paymentTotals.pendingCount} Pending</Text>
          </View>
        </View>
        {paymentTotals.extraCurrencies.length > 0 ? (
          <Text style={localStyles.multiCurrencyHint}>
            Additional ledger currencies:{' '}
            {paymentTotals.extraCurrencies
              .map((c) => `${c.currency} ${c.collectedFormatted} (${c.pendingCount} pending)`)
              .join(' · ')}
          </Text>
        ) : null}
        <View style={localStyles.cardActionRow}>
          <Button
            label="Manage Payments"
            variant="outline"
            size="small"
            trailingIcon="chevron-right"
            fullWidth={false}
            onPress={() => router.push('/(app)/payments')}
          />
        </View>
      </Card>

      <Card
        variant="standard"
        leadingIcon="star"
        eyebrow="30-Day Experience"
        title="Clinical Quality & Sessions"
        style={localStyles.summaryCard}
      >
        <View style={localStyles.financeGrid}>
          <View style={localStyles.financeBox}>
            <Text style={localStyles.financeValue}>{avgRating ? `${avgRating}/5` : '—'}</Text>
            <Text style={localStyles.financeLabel}>
              {ratingCount > 0 ? `${ratingCount} parent reviews` : 'No reviews yet'}
            </Text>
          </View>
          <View style={localStyles.financeBox}>
            <Text style={localStyles.financeValue}>{upcoming.data?.length ?? 0}</Text>
            <Text style={localStyles.financeLabel}>Upcoming Sessions</Text>
          </View>
        </View>
      </Card>

      {therapistList.length > 0 ? (
        <>
          <SectionHeader
            title="Active Therapists"
            count={therapistList.length}
            actionLabel="All staff"
            onAction={() => router.push('/(app)/team')}
          />
          <Card padding="compact" style={localStyles.summaryCard}>
            {therapistList.slice(0, 4).map((t, idx) => {
              const kids = Array.isArray(t.children) ? t.children.length : 0;
              const score =
                typeof t.session_rating_average === 'number'
                  ? `${t.session_rating_average.toFixed(1)}★`
                  : null;
              return (
                <View
                  key={String(t._id || idx)}
                  style={[
                    localStyles.staffRow,
                    idx === Math.min(therapistList.length, 4) - 1 && localStyles.staffRowLast,
                  ]}
                >
                  <View style={localStyles.staffInfo}>
                    <Text style={localStyles.staffName} numberOfLines={1}>
                      {String(t.name || 'Therapist')}
                    </Text>
                    <Text style={localStyles.staffMeta} numberOfLines={1}>
                      {String(t.qualification || 'Therapy Specialist')}
                    </Text>
                  </View>
                  <Tag tone="blue" size="compact">
                    {kids} {kids === 1 ? 'child' : 'children'}
                    {score ? ` · ${score}` : ''}
                  </Tag>
                </View>
              );
            })}
          </Card>
        </>
      ) : null}

      <SectionHeader title="Operations & Governance" />
      <QuickActionsPanel actions={governanceActions} />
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
        eyebrow="Centre Operations"
        title={centreName}
        subtitle="Manage enrolments, clinical staffing, billing health, and centre approvals."
        roleLabel="Centre Head"
        roleTone="blue"
        metaPill={centreCode ? `Code: ${centreCode}` : undefined}
        metaTone="teal"
      />

      {isInitialLoading ? (
        <DashboardSkeleton />
      ) : centre.error && children.error ? (
        <ErrorState
          title="Could not load centre operations"
          message={centre.error}
          onRetry={() => void refresh()}
        />
      ) : (
        <>
          {joinRequests.length > 0 ? (
            <NoticeBanner
              tone="warning"
              title={`${joinRequests.length} Pending Join Request${joinRequests.length > 1 ? 's' : ''}`}
              message="Parents or clinicians have submitted membership applications awaiting approval."
            />
          ) : null}
          <DashboardMetricGrid items={metrics} loading={centre.loading && children.loading} />
          <DashboardTwoColumn primary={primaryColumn} secondary={secondaryColumn} />
        </>
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  summaryCard: {
    marginBottom: space.md,
  },
  financeGrid: {
    flexDirection: 'row',
    gap: space.sm,
  },
  financeBox: {
    flex: 1,
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.sm,
    padding: space.sm,
  },
  financeValue: {
    ...typographyStyles.numericData,
    fontSize: 18,
    lineHeight: 24,
    color: colors.primary,
  },
  warnText: {
    color: colors.warning,
  },
  financeLabel: {
    ...typographyStyles.caption,
    fontSize: 11,
    marginTop: 2,
  },
  multiCurrencyHint: {
    ...typographyStyles.caption,
    marginTop: space.sm,
  },
  cardActionRow: {
    marginTop: space.md,
    paddingTop: space.sm,
    borderTopWidth: 1,
    borderTopColor: colors.borderSubtle,
  },
  staffRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
    paddingVertical: space.sm,
    borderBottomWidth: 1,
    borderBottomColor: colors.borderSubtle,
  },
  staffRowLast: {
    borderBottomWidth: 0,
  },
  staffInfo: {
    flex: 1,
    minWidth: 0,
  },
  staffName: {
    ...typographyStyles.cardTitle,
  },
  staffMeta: {
    ...typographyStyles.caption,
    marginTop: 1,
  },
});
