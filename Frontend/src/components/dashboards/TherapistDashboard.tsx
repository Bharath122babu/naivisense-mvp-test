import React, { useEffect, useMemo, useState } from 'react';
import { RefreshControl, View } from 'react-native';
import { useRouter } from 'expo-router';
import { data } from '../../data/repositories';
import {
  firstName,
  recordId,
  type AlertItem,
  type Child,
  type Concern,
  type Notice,
  type Session,
  type User,
} from '../../data/domain';
import { useRemote } from '../../hooks/useRemote';
import {
  EmptyState,
  ErrorState,
  LoadState,
  NoticeBanner,
  Screen,
  SectionHeader,
} from '../Ui';
import { ChildCard } from '../DomainCard';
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
import { colors } from '../../theme/tokens';
import { formatShortTimestamp, getGreeting, resolveChildMap, resolveChildName } from './helpers';

export function TherapistDashboard({ user }: { user: User }) {
  const router = useRouter();
  const userId = recordId(user);

  const children = useRemote<Child[]>(() => data.children.list(), [userId]);
  const todaySessions = useRemote<Session[]>(() => data.sessions.today(), [userId]);
  const upcoming = useRemote<Session[]>(() => data.sessions.upcoming(), [userId]);
  const notesOwedQuery = useRemote<{ count: number }>(() => data.sessions.notesOwedCount(), [userId]);
  const followups = useRemote<Record<string, unknown>[]>(() => data.sessions.followups(), [userId]);
  const verification = useRemote<Record<string, unknown>[]>(() => data.utility.verification(), [userId]);
  const concerns = useRemote<Concern[]>(() => data.concerns.list(undefined, 'open'), [userId]);
  const alerts = useRemote<AlertItem[]>(() => data.alerts.list(undefined, 'open'), [userId]);
  const notifications = useRemote<Notice[]>(() => data.utility.notifications(), [userId]);

  const childrenList = children.data ?? [];
  const childMap = useMemo(() => resolveChildMap(childrenList), [childrenList]);
  const [activeChildId, setActiveChildId] = useState('');

  useEffect(() => {
    if (!childrenList.length) {
      if (activeChildId) setActiveChildId('');
      return;
    }
    if (!childrenList.some((c) => recordId(c) === activeChildId)) {
      setActiveChildId(recordId(childrenList[0]));
    }
  }, [childrenList, activeChildId]);

  const selectedChild = useMemo(
    () => childrenList.find((c) => recordId(c) === activeChildId) ?? childrenList[0] ?? null,
    [childrenList, activeChildId]
  );

  const [manualRefreshing, setManualRefreshing] = useState(false);

  const refresh = async () => {
    setManualRefreshing(true);
    try {
      await Promise.allSettled([
        children.reload(),
        todaySessions.reload(),
        upcoming.reload(),
        notesOwedQuery.reload(),
        followups.reload(),
        verification.reload(),
        concerns.reload(),
        alerts.reload(),
        notifications.reload(),
      ]);
    } finally {
      setManualRefreshing(false);
    }
  };

  const notesOwed = notesOwedQuery.data?.count ?? 0;
  const pendingVerifications = verification.data ?? [];
  const openFollowups = followups.data ?? [];
  const openConcerns = concerns.data ?? [];
  const openAlerts = alerts.data ?? [];
  const isInitialLoading = children.loading && !children.data && todaySessions.loading && !todaySessions.data;

  const metrics: DashboardMetricItem[] = [
    {
      key: 'today',
      label: "Today's Sessions",
      value: todaySessions.data?.length ?? 0,
      icon: 'clock',
      tone: 'teal',
      onPress: () => router.push('/(app)/sessions'),
    },
    {
      key: 'owed',
      label: 'Notes Owed',
      value: notesOwed,
      icon: 'file-text',
      tone: notesOwed > 0 ? 'amber' : 'green',
      hint: notesOwed > 0 ? 'Past sessions' : 'Up to date',
      onPress: () => router.push('/(app)/sessions'),
    },
    {
      key: 'verify',
      label: 'Pending Verifications',
      value: pendingVerifications.length,
      icon: 'shield',
      tone: pendingVerifications.length > 0 ? 'amber' : 'teal',
      onPress: () => router.push('/(app)/verification'),
    },
    {
      key: 'children',
      label: 'Assigned Children',
      value: childrenList.length,
      icon: 'users',
      tone: 'blue',
      onPress: () => router.push('/(app)/children'),
    },
  ];

  const clinicalTools: QuickActionItem[] = [
    {
      key: 'assessment',
      title: 'Record New Assessment',
      description: selectedChild
        ? `Evaluate milestones for ${selectedChild.name}.`
        : 'Select an assigned child to record milestone scores.',
      icon: 'file-text',
      onPress: () =>
        router.push(
          activeChildId
            ? { pathname: '/(app)/assessment/new', params: { childId: activeChildId } }
            : '/(app)/children'
        ),
    },
    {
      key: 'workspace',
      title: 'Clinical AI Workspace',
      description: 'Reference guidance, speech prompts, and clinical care notes.',
      icon: 'workspace',
      onPress: () =>
        router.push(
          activeChildId
            ? { pathname: '/(app)/workspace', params: { childId: activeChildId } }
            : '/(app)/workspace'
        ),
    },
    {
      key: 'schedule',
      title: 'Schedule New Session',
      description: 'Book an online or in-centre therapy appointment.',
      icon: 'calendar',
      onPress: () => router.push('/(app)/session/new'),
    },
    {
      key: 'diet',
      title: 'Request Diet Consultation',
      description: 'Refer an assigned child for nutritional evaluation.',
      icon: 'diet',
      onPress: () =>
        router.push(
          activeChildId
            ? { pathname: '/(app)/diet/requests', params: { childId: activeChildId } }
            : '/(app)/diet/requests'
        ),
    },
  ];

  const hasQueueItems =
    openFollowups.length > 0 ||
    pendingVerifications.length > 0 ||
    openConcerns.length > 0 ||
    openAlerts.length > 0;

  const primaryColumn = (
    <View>
      <SectionHeader
        title="Today's Clinical Schedule"
        count={todaySessions.data?.length}
        actionLabel="New session"
        onAction={() => router.push('/(app)/session/new')}
      />
      <LoadState
        loading={todaySessions.loading && !todaySessions.data}
        error={todaySessions.error}
        retry={() => void todaySessions.reload()}
      >
        {todaySessions.data?.length ? (
          todaySessions.data.map((session) => (
            <TimelineItem
              key={recordId(session)}
              session={session}
              onPress={() =>
                router.push({ pathname: '/(app)/session/[id]', params: { id: recordId(session) } })
              }
            />
          ))
        ) : (
          <EmptyState
            title="No sessions scheduled today"
            detail="Check upcoming appointments or schedule a new clinical session."
            icon="calendar"
            actionLabel="Schedule session"
            onAction={() => router.push('/(app)/session/new')}
          />
        )}
      </LoadState>

      <SectionHeader
        title="Upcoming Sessions"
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
          upcoming.data.slice(0, 4).map((session) => (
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
          <EmptyState title="No upcoming sessions" icon="calendar" />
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

      <SectionHeader
        title="Urgent Clinical Queue"
        count={openFollowups.length + pendingVerifications.length + openConcerns.length + openAlerts.length}
      />
      {hasQueueItems ? (
        <View>
          {openFollowups.slice(0, 2).map((item) => (
            <PendingActionCard
              key={`fu-${recordId(item)}`}
              tagLabel="Follow-up"
              tagTone="amber"
              icon="clock"
              tone="warning"
              meta={formatShortTimestamp(item.follow_up_due ?? item.scheduled_at)}
              title={String(item.child_name || 'Session Follow-up Required')}
              subtitle={String(item.outcome_reason || item.type || 'Clinical follow-up action')}
              onPress={() =>
                router.push({ pathname: '/(app)/session/[id]', params: { id: recordId(item) } })
              }
            />
          ))}

          {pendingVerifications.slice(0, 2).map((item, idx) => {
            const sub =
              item.submission && typeof item.submission === 'object'
                ? (item.submission as Record<string, unknown>)
                : {};
            return (
              <PendingActionCard
                key={`ver-${recordId(item) || idx}`}
                tagLabel={String(item.log_type || 'Verification').toUpperCase()}
                tagTone="teal"
                icon="shield"
                tone="teal"
                meta={formatShortTimestamp(sub.occurrence_date ?? item.created_at)}
                title={String(sub.title || 'Care Log Awaiting Review')}
                subtitle={resolveChildName(item.child_id, childMap, 'Assigned child')}
                onPress={() => router.push('/(app)/verification')}
              />
            );
          })}

          {openConcerns.slice(0, 2).map((c) => (
            <PendingActionCard
              key={`con-${recordId(c)}`}
              tagLabel={c.category.toUpperCase()}
              tagTone="amber"
              icon="alert-circle"
              tone="warning"
              meta={formatShortTimestamp(c.created_at)}
              title={`${resolveChildName(c.child_id, childMap, 'Child')}: ${c.description}`}
              subtitle={`Raised by ${c.created_by_role.replace(/_/g, ' ')}`}
              onPress={() =>
                router.push({ pathname: '/(app)/concerns', params: { childId: c.child_id } })
              }
            />
          ))}

          {openAlerts.slice(0, 1).map((a) => (
            <PendingActionCard
              key={`al-${recordId(a)}`}
              tagLabel={a.severity.toUpperCase()}
              tagTone={a.severity === 'critical' || a.severity === 'high' ? 'red' : 'amber'}
              icon="alert-triangle"
              tone="danger"
              meta={formatShortTimestamp(a.created_at)}
              title={a.description}
              subtitle={resolveChildName(a.child_id, childMap, 'Assigned child')}
              onPress={() =>
                router.push({ pathname: '/(app)/child/[id]', params: { id: a.child_id } })
              }
            />
          ))}
        </View>
      ) : (
        <EmptyState
          title="All clinical queues clear"
          detail="No pending follow-ups, caregiver submissions, or open concerns require review."
          icon="check-circle"
        />
      )}

      <SectionHeader
        title="Assigned Caseload"
        count={childrenList.length}
        actionLabel={childrenList.length > 0 ? 'Directory' : undefined}
        onAction={() => router.push('/(app)/children')}
      />
      {childrenList.length ? (
        <>
          <ChildSwitcher
            childrenList={childrenList}
            selectedId={activeChildId}
            onSelect={setActiveChildId}
            label="Quick Context for Actions"
          />
          {selectedChild ? (
            <ChildCard
              child={selectedChild}
              onPress={() =>
                router.push({ pathname: '/(app)/child/[id]', params: { id: recordId(selectedChild) } })
              }
            />
          ) : null}
        </>
      ) : (
        <EmptyState title="No children assigned yet" icon="users" />
      )}

      <SectionHeader title="Clinical Tools" />
      <QuickActionsPanel actions={clinicalTools} />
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
        eyebrow="Clinical Therapy Workspace"
        title={`${getGreeting()}, ${firstName(user.name)}`}
        subtitle="Manage today's therapy schedule, session notes, and child care plans."
        roleLabel="Therapist"
        roleTone="blue"
      />

      {isInitialLoading ? (
        <DashboardSkeleton />
      ) : children.error && todaySessions.error ? (
        <ErrorState
          title="Could not load clinical workspace"
          message={children.error}
          onRetry={() => void refresh()}
        />
      ) : (
        <>
          {notesOwed > 0 ? (
            <NoticeBanner
              tone="warning"
              title={`${notesOwed} Session Note${notesOwed > 1 ? 's' : ''} Owed`}
              message="Completed or past sessions require clinical documentation before progress tracking updates."
            />
          ) : null}
          <DashboardMetricGrid items={metrics} loading={children.loading && todaySessions.loading} />
          <DashboardTwoColumn primary={primaryColumn} secondary={secondaryColumn} />
        </>
      )}
    </Screen>
  );
}
