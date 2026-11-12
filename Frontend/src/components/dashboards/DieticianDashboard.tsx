import React, { useEffect, useMemo, useState } from 'react';
import { RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { data } from '../../data/repositories';
import {
  firstName,
  recordId,
  type AiHomePlanDraft,
  type Child,
  type DietPlan,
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
  StatusBadge,
} from '../Ui';
import { DietPlanCard } from '../DomainCard';
import {
  ChildSwitcher,
  DashboardHeader,
  DashboardMetricGrid,
  DashboardSkeleton,
  DashboardTwoColumn,
  NotificationSummary,
  PendingActionCard,
  QuickActionsPanel,
  TimelineItem,
  type DashboardMetricItem,
  type QuickActionItem,
} from '../dashboard';
import { colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import {
  formatChildMeta,
  formatShortTimestamp,
  getGreeting,
  optional404,
  partitionDietRequests,
  resolveChildMap,
  resolveChildName,
  summarizeDietStatus,
} from './helpers';

const OBJECT_ID_RE = /^[a-f\d]{24}$/i;

export function DieticianDashboard({ user }: { user: User }) {
  const router = useRouter();
  const userId = recordId(user);

  const children = useRemote<Child[]>(() => data.children.list(), [userId]);
  const dietRequests = useRemote<Record<string, unknown>[]>(() => data.utility.dietRequests(), [userId]);
  const upcoming = useRemote<Session[]>(() => data.sessions.upcoming(), [userId]);
  const notifications = useRemote<Notice[]>(() => data.utility.notifications(), [userId]);

  const childrenList = children.data ?? [];
  const childMap = useMemo(() => resolveChildMap(childrenList), [childrenList]);
  const [selectedChildId, setSelectedChildId] = useState('');

  useEffect(() => {
    if (!childrenList.length) {
      if (selectedChildId) setSelectedChildId('');
      return;
    }
    if (!childrenList.some((c) => recordId(c) === selectedChildId)) {
      setSelectedChildId(recordId(childrenList[0]));
    }
  }, [childrenList, selectedChildId]);

  const selectedChild = useMemo(
    () => childrenList.find((c) => recordId(c) === selectedChildId) ?? childrenList[0] ?? null,
    [childrenList, selectedChildId]
  );
  const activeChildId = selectedChild ? recordId(selectedChild) : '';

  const activePlan = useRemote<DietPlan | null>(
    () => (activeChildId ? optional404(() => data.dietPlans.active(activeChildId)) : Promise.resolve(null)),
    [activeChildId]
  );
  const pendingDraft = useRemote<AiHomePlanDraft | null>(
    () => (activeChildId ? optional404(() => data.dietPlans.pendingDraft(activeChildId)) : Promise.resolve(null)),
    [activeChildId]
  );

  const [manualRefreshing, setManualRefreshing] = useState(false);

  const refresh = async () => {
    setManualRefreshing(true);
    try {
      await Promise.allSettled([
        children.reload(),
        dietRequests.reload(),
        upcoming.reload(),
        notifications.reload(),
        activePlan.reload(),
        pendingDraft.reload(),
      ]);
    } finally {
      setManualRefreshing(false);
    }
  };

  const partitioned = useMemo(
    () => partitionDietRequests(dietRequests.data),
    [dietRequests.data]
  );
  const prioritizedQueue = useMemo(
    () => [...partitioned.urgentNew, ...partitioned.inProgress].slice(0, 4),
    [partitioned]
  );
  const dietStatus = useMemo(
    () => summarizeDietStatus(activePlan.data, pendingDraft.data),
    [activePlan.data, pendingDraft.data]
  );

  const isInitialLoading = children.loading && !children.data && dietRequests.loading && !dietRequests.data;

  const metrics: DashboardMetricItem[] = [
    {
      key: 'new',
      label: 'New Referrals',
      value: partitioned.urgentNew.length,
      icon: 'diet',
      tone: partitioned.urgentNew.length > 0 ? 'amber' : 'green',
      hint: 'Requested',
      onPress: () => router.push('/(app)/diet/requests'),
    },
    {
      key: 'progress',
      label: 'In Progress',
      value: partitioned.inProgress.length,
      icon: 'clock',
      tone: 'blue',
      hint: 'Active review',
      onPress: () => router.push('/(app)/diet/requests'),
    },
    {
      key: 'children',
      label: 'Children in Care',
      value: childrenList.length,
      icon: 'users',
      tone: 'teal',
      onPress: () => router.push('/(app)/children'),
    },
    {
      key: 'completed',
      label: 'Completed Plans',
      value: partitioned.completed.length,
      icon: 'check-circle',
      tone: 'neutral',
      onPress: () => router.push('/(app)/diet/requests'),
    },
  ];

  const tools: QuickActionItem[] = [
    {
      key: 'requests',
      title: 'Diet Request Queue',
      description: 'Review incoming clinical nutrition referrals and triage requests.',
      right: partitioned.activeCount > 0 ? `${partitioned.activeCount} active` : undefined,
      icon: 'diet',
      onPress: () => router.push('/(app)/diet/requests'),
    },
    {
      key: 'author',
      title: 'Author New Diet Plan',
      description: selectedChild
        ? `Create structured weekly meals for ${selectedChild.name}.`
        : 'Open the nutrition queue to select a child for meal planning.',
      icon: 'plus',
      onPress: () =>
        router.push(
          OBJECT_ID_RE.test(activeChildId)
            ? { pathname: '/(app)/diet/new', params: { childId: activeChildId } }
            : '/(app)/diet/requests'
        ),
    },
    {
      key: 'workspace',
      title: 'Diet Plans AI Workspace',
      description: 'Draft evidence-backed nutritional accommodations and allergen guidance.',
      icon: 'workspace',
      onPress: () =>
        router.push(
          OBJECT_ID_RE.test(activeChildId)
            ? { pathname: '/(app)/workspace', params: { childId: activeChildId } }
            : '/(app)/workspace'
        ),
    },
    {
      key: 'children',
      title: 'Children Directory',
      description: 'Inspect child profiles, diagnoses, and current feeding context.',
      icon: 'users',
      onPress: () => router.push('/(app)/children'),
    },
    {
      key: 'videos',
      title: 'Observation Videos',
      description: 'Watch clinical feeding or caregiver mealtime recordings.',
      icon: 'video',
      onPress: () => router.push('/(app)/videos'),
    },
  ];

  const primaryColumn = (
    <View>
      <SectionHeader
        title="Nutrition Referral Queue"
        count={partitioned.activeCount}
        actionLabel="Open queue"
        onAction={() => router.push('/(app)/diet/requests')}
      />
      <LoadState
        loading={dietRequests.loading && !dietRequests.data}
        error={dietRequests.error}
        retry={() => void dietRequests.reload()}
      >
        {prioritizedQueue.length > 0 ? (
          prioritizedQueue.map((req, idx) => {
            const reqId = recordId(req);
            const cid = String(req.child_id ?? '');
            const status = String(req.status ?? 'requested').toLowerCase();
            const childName = resolveChildName(cid, childMap, 'Enrolled child');
            const validChild = OBJECT_ID_RE.test(cid);
            return (
              <PendingActionCard
                key={reqId || `${cid}-${idx}`}
                status={status}
                statusLabel={status === 'requested' ? 'Requested' : status === 'accepted' ? 'Accepted' : undefined}
                icon="diet"
                tone={status === 'requested' ? 'warning' : 'primary'}
                meta={formatShortTimestamp(req.created_at)}
                title={childName}
                subtitle={String(req.reason || req.notes || 'Nutrition consultation requested')}
                actionLabel={validChild ? 'Author Plan' : undefined}
                onAction={
                  validChild
                    ? () =>
                        router.push({
                          pathname: '/(app)/diet/new',
                          params: { childId: cid, ...(reqId ? { requestId: reqId } : {}) },
                        })
                    : undefined
                }
                onPress={() => router.push('/(app)/diet/requests')}
              />
            );
          })
        ) : (
          <EmptyState
            title="Diet referral queue clear"
            detail="New nutritional consultation requests from therapists and centre leads will appear here."
            icon="check-circle"
          />
        )}
      </LoadState>

      <SectionHeader
        title="Child Nutrition Focus"
        subtitle="Inspect current active plan or AI draft status"
        actionLabel={selectedChild ? 'Full profile' : undefined}
        onAction={
          selectedChild
            ? () => router.push({ pathname: '/(app)/child/[id]', params: { id: activeChildId } })
            : undefined
        }
      />

      {childrenList.length > 0 ? (
        <>
          <ChildSwitcher
            childrenList={childrenList}
            selectedId={activeChildId}
            onSelect={setSelectedChildId}
            label="Select Child Care Context"
          />

          {selectedChild ? (
            <Card
              variant="clinical"
              clinicalCategoryAccent
              leadingIcon="diet"
              eyebrow={dietStatus.label}
              title={selectedChild.name}
              subtitle={formatChildMeta(selectedChild)}
              trailing={
                <StatusBadge
                  status={
                    dietStatus.status === 'pending_draft'
                      ? 'pending'
                      : dietStatus.status === 'active'
                        ? 'approved'
                        : 'inactive'
                  }
                  label={
                    dietStatus.status === 'active'
                      ? `${dietStatus.mealCount} meal${dietStatus.mealCount === 1 ? '' : 's'}`
                      : dietStatus.status === 'pending_draft'
                        ? 'Draft Ready'
                        : 'Unassigned'
                  }
                  size="compact"
                />
              }
              style={localStyles.focusCard}
            >
              <Text style={localStyles.planSummaryText}>
                {dietStatus.status === 'pending_draft'
                  ? 'An AI-assisted diet plan draft is awaiting clinical review and approval on this child profile.'
                  : dietStatus.status === 'active'
                    ? `Current active plan: "${dietStatus.title}".`
                    : 'No active nutrition plan is currently assigned to this child.'}
              </Text>
              <View style={localStyles.focusActions}>
                <Button
                  label="Author New Diet Plan"
                  variant="primary"
                  size="small"
                  leadingIcon="plus"
                  fullWidth={false}
                  onPress={() =>
                    router.push({
                      pathname: '/(app)/diet/new',
                      params: { childId: activeChildId },
                    })
                  }
                />
                <Button
                  label="View Child Profile"
                  variant="outline"
                  size="small"
                  trailingIcon="chevron-right"
                  fullWidth={false}
                  onPress={() =>
                    router.push({ pathname: '/(app)/child/[id]', params: { id: activeChildId } })
                  }
                />
              </View>
            </Card>
          ) : null}

          {activePlan.data ? (
            <DietPlanCard
              plan={activePlan.data}
              onPress={
                activeChildId
                  ? () => router.push({ pathname: '/(app)/child/[id]', params: { id: activeChildId } })
                  : undefined
              }
            />
          ) : null}
        </>
      ) : (
        <EmptyState
          title="No children in centre care yet"
          detail="Enrolled children in your care centre will appear here once registered."
          icon="users"
        />
      )}
    </View>
  );

  const secondaryColumn = (
    <View>
      <NotificationSummary
        notices={notifications.data}
        onOpenInbox={() => router.push('/(app)/notifications')}
      />

      <SectionHeader
        title="Upcoming Consultations"
        count={upcoming.data?.length}
        actionLabel="All sessions"
        onAction={() => router.push('/(app)/sessions')}
      />
      <LoadState
        loading={upcoming.loading && !upcoming.data}
        error={upcoming.error}
        retry={() => void upcoming.reload()}
      >
        {upcoming.data?.length ? (
          upcoming.data.slice(0, 3).map((session) => (
            <TimelineItem
              key={recordId(session)}
              session={session}
              showDate
              onPress={() =>
                router.push({ pathname: '/(app)/session/[id]', params: { id: recordId(session) } })
              }
            />
          ))
        ) : (
          <EmptyState
            title="No upcoming consultations"
            detail="Assigned dietary or clinical appointments appear here."
            icon="calendar"
          />
        )}
      </LoadState>

      <SectionHeader title="Clinical Nutrition Tools" />
      <QuickActionsPanel actions={tools} />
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
        eyebrow="Nutrition & Dietetics"
        title={`${getGreeting()}, ${firstName(user.name)}`}
        subtitle="Review dietary referrals, inspect active nutrition plans, and author tailored pediatric meal schedules."
        roleLabel="Dietician"
        roleTone="amber"
        metaPill={partitioned.activeCount > 0 ? `${partitioned.activeCount} Active Requests` : undefined}
        metaTone="teal"
      />

      {isInitialLoading ? (
        <DashboardSkeleton />
      ) : children.error && dietRequests.error ? (
        <ErrorState
          title="Could not load nutrition workspace"
          message={children.error}
          onRetry={() => void refresh()}
        />
      ) : (
        <>
          {partitioned.urgentNew.length > 0 ? (
            <NoticeBanner
              tone="warning"
              title={`${partitioned.urgentNew.length} New Diet Referral${partitioned.urgentNew.length > 1 ? 's' : ''}`}
              message="Clinicians have requested nutritional evaluation and personalized meal planning."
            />
          ) : null}
          <DashboardMetricGrid items={metrics} loading={children.loading && dietRequests.loading} />
          <DashboardTwoColumn primary={primaryColumn} secondary={secondaryColumn} />
        </>
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  focusCard: {
    marginBottom: space.md,
  },
  planSummaryText: {
    ...typographyStyles.bodySecondary,
    marginBottom: space.md,
  },
  focusActions: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    paddingTop: space.xs,
    borderTopWidth: 1,
    borderTopColor: colors.borderSubtle,
  },
  statusBadgeSpacer: {
    borderRadius: radius.xs,
    fontWeight: typography.weight.medium,
  },
});
