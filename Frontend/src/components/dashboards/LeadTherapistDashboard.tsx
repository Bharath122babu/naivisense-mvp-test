import React, { useMemo, useState } from 'react';
import { RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { data } from '../../data/repositories';
import {
  firstName,
  recordId,
  type Child,
  type Concern,
  type Notice,
  type Session,
  type SessionFeedback,
  type User,
} from '../../data/domain';
import { useRemote } from '../../hooks/useRemote';
import { Card, EmptyState, ErrorState, LoadState, NoticeBanner, Screen, SectionHeader, Tag } from '../Ui';
import {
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
import { colors, space, typography, typographyStyles } from '../../theme/tokens';
import {
  aggregateLeadTherapistTeam,
  formatShortTimestamp,
  getGreeting,
  resolveChildMap,
  resolveChildName,
} from './helpers';

/**
 * Lead Therapist Clinical Supervision Dashboard.
 * RBAC safe: derives clinician caseload strictly from authorized `GET /children`
 * and never calls center_head-only `/users/therapists-overview` or `/users/staff`
 * or therapist-only `/sessions/today`.
 */
export function LeadTherapistDashboard({ user }: { user: User }) {
  const router = useRouter();
  const userId = recordId(user);

  const children = useRemote<Child[]>(() => data.children.list(), [userId]);
  const concerns = useRemote<Concern[]>(() => data.concerns.list(undefined, 'open'), [userId]);
  const verification = useRemote<Record<string, unknown>[]>(() => data.utility.verification(), [userId]);
  const changes = useRemote<Record<string, unknown>[]>(() => data.sessions.changes(), [userId]);
  const followups = useRemote<Record<string, unknown>[]>(() => data.sessions.followups(), [userId]);
  const notesOwedQuery = useRemote<{ count: number }>(() => data.sessions.notesOwedCount(), [userId]);
  const feedbackList = useRemote<SessionFeedback[]>(() => data.sessions.feedbackList(), [userId]);
  const upcoming = useRemote<Session[]>(() => data.sessions.upcoming(), [userId]);
  const notifications = useRemote<Notice[]>(() => data.utility.notifications(), [userId]);

  const [manualRefreshing, setManualRefreshing] = useState(false);

  const refresh = async () => {
    setManualRefreshing(true);
    try {
      await Promise.allSettled([
        children.reload(),
        concerns.reload(),
        verification.reload(),
        changes.reload(),
        followups.reload(),
        notesOwedQuery.reload(),
        feedbackList.reload(),
        upcoming.reload(),
        notifications.reload(),
      ]);
    } finally {
      setManualRefreshing(false);
    }
  };

  const childrenList = children.data ?? [];
  const childMap = useMemo(() => resolveChildMap(childrenList), [childrenList]);
  const teamCoverage = useMemo(() => aggregateLeadTherapistTeam(childrenList), [childrenList]);
  const openConcerns = concerns.data ?? [];
  const pendingVerifications = verification.data ?? [];
  const pendingChanges = useMemo(
    () => (changes.data ?? []).filter((r) => String(r.status || '').toLowerCase() === 'pending'),
    [changes.data]
  );
  const openFollowups = followups.data ?? [];
  const feedbackItems = feedbackList.data ?? [];
  const notesOwed = notesOwedQuery.data?.count ?? 0;

  const isInitialLoading = children.loading && !children.data && concerns.loading && !concerns.data;

  const metrics: DashboardMetricItem[] = [
    {
      key: 'concerns',
      label: 'Open Concerns',
      value: openConcerns.length,
      icon: 'alert-circle',
      tone: openConcerns.length > 0 ? 'amber' : 'green',
      onPress: () => router.push('/(app)/concerns'),
    },
    {
      key: 'verifications',
      label: 'Pending Verifications',
      value: pendingVerifications.length,
      icon: 'shield',
      tone: pendingVerifications.length > 0 ? 'amber' : 'teal',
      onPress: () => router.push('/(app)/verification'),
    },
    {
      key: 'changes',
      label: 'Schedule Requests',
      value: pendingChanges.length,
      icon: 'calendar',
      tone: pendingChanges.length > 0 ? 'amber' : 'teal',
      onPress: () => router.push('/(app)/sessions'),
    },
    {
      key: 'children',
      label: 'Supervised Children',
      value: childrenList.length,
      icon: 'users',
      tone: 'blue',
      hint: `${teamCoverage.length} clinicians`,
      onPress: () => router.push('/(app)/children'),
    },
  ];

  const tools: QuickActionItem[] = [
    {
      key: 'concerns',
      title: 'Concern Review Queue',
      description: 'Resolve or guide caregiver and therapist-reported clinical concerns.',
      icon: 'alert-circle',
      onPress: () => router.push('/(app)/concerns'),
    },
    {
      key: 'verification',
      title: 'Clinical Verification Logs',
      description: 'Verify home activities, meal logs, and parent attendance check-ins.',
      icon: 'shield',
      onPress: () => router.push('/(app)/verification'),
    },
    {
      key: 'reviews',
      title: 'Reviews & Session Feedback',
      description: 'Inspect parent feedback and reply to session reviews.',
      icon: 'reviews',
      onPress: () => router.push('/(app)/reviews'),
    },
    {
      key: 'workspace',
      title: 'AI Clinical Workspace',
      description: 'Support clinical teams with reference-grounded guidance.',
      icon: 'workspace',
      onPress: () => router.push('/(app)/workspace'),
    },
    {
      key: 'diet',
      title: 'Diet Request Directory',
      description: 'Monitor nutritional consultation referrals across supervised children.',
      icon: 'diet',
      onPress: () => router.push('/(app)/diet/requests'),
    },
  ];

  const primaryColumn = (
    <View>
      <SectionHeader
        title="Concerns & Schedule Change Requests"
        count={openConcerns.length + pendingChanges.length}
        actionLabel="Review concerns"
        onAction={() => router.push('/(app)/concerns')}
      />
      <LoadState
        loading={concerns.loading && !concerns.data}
        error={concerns.error}
        retry={() => void concerns.reload()}
      >
        {openConcerns.length > 0 || pendingChanges.length > 0 ? (
          <View>
            {openConcerns.slice(0, 3).map((c) => (
              <PendingActionCard
                key={`c-${recordId(c)}`}
                tagLabel={c.category.toUpperCase()}
                tagTone="amber"
                status={c.status}
                icon="alert-circle"
                tone="warning"
                meta={formatShortTimestamp(c.created_at)}
                title={`${resolveChildName(c.child_id, childMap, 'Assigned child')}: ${c.description}`}
                subtitle={`Reported by ${c.created_by_role.replace(/_/g, ' ')}`}
                actionLabel="Resolve Concern"
                onAction={() =>
                  router.push({ pathname: '/(app)/concerns', params: { childId: c.child_id } })
                }
                onPress={() =>
                  router.push({ pathname: '/(app)/concerns', params: { childId: c.child_id } })
                }
              />
            ))}

            {pendingChanges.slice(0, 2).map((req) => (
              <PendingActionCard
                key={`chg-${recordId(req)}`}
                tagLabel={String(req.kind || 'Change').toUpperCase()}
                tagTone="purple"
                icon="calendar"
                tone="info"
                meta={formatShortTimestamp(req.created_at)}
                title={`${String(req.child_name || resolveChildName(req.child_id, childMap))} · Session change request`}
                subtitle={String(req.reason || 'Parent requested schedule update')}
                onPress={() =>
                  router.push({
                    pathname: '/(app)/session/[id]',
                    params: { id: String(req.session_id || '') },
                  })
                }
              />
            ))}
          </View>
        ) : (
          <EmptyState
            title="No pending escalations"
            detail="Open clinical concerns and schedule change requests will appear here for supervision."
            icon="check-circle"
          />
        )}
      </LoadState>

      <SectionHeader
        title="Supervision & Verification Queue"
        count={pendingVerifications.length + openFollowups.length}
        actionLabel="Open verification"
        onAction={() => router.push('/(app)/verification')}
      />
      <LoadState
        loading={verification.loading && !verification.data}
        error={verification.error}
        retry={() => void verification.reload()}
      >
        {pendingVerifications.length > 0 || openFollowups.length > 0 ? (
          <View>
            {pendingVerifications.slice(0, 3).map((item, idx) => {
              const sub =
                item.submission && typeof item.submission === 'object'
                  ? (item.submission as Record<string, unknown>)
                  : {};
              return (
                <PendingActionCard
                  key={`v-${recordId(item) || idx}`}
                  tagLabel={String(item.log_type || 'Log').toUpperCase()}
                  tagTone="teal"
                  icon="shield"
                  tone="teal"
                  meta={formatShortTimestamp(sub.occurrence_date ?? item.created_at)}
                  title={String(sub.title || 'Submission Awaiting Verification')}
                  subtitle={resolveChildName(item.child_id, childMap, 'Assigned child')}
                  onPress={() => router.push('/(app)/verification')}
                />
              );
            })}
            {openFollowups.slice(0, 2).map((fu) => (
              <PendingActionCard
                key={`fu-${recordId(fu)}`}
                tagLabel="Follow-up"
                tagTone="amber"
                icon="clock"
                tone="warning"
                meta={formatShortTimestamp(fu.follow_up_due ?? fu.scheduled_at)}
                title={`${String(fu.child_name || 'Session Follow-up')}`}
                subtitle={String(fu.outcome_reason || 'Supervisory follow-up open')}
                onPress={() =>
                  router.push({ pathname: '/(app)/session/[id]', params: { id: recordId(fu) } })
                }
              />
            ))}
          </View>
        ) : (
          <EmptyState
            title="All logs verified"
            detail="No caregiver submissions or session follow-ups are waiting for review."
            icon="check-circle"
          />
        )}
      </LoadState>

      <SectionHeader
        title="Upcoming Supervised Sessions"
        count={upcoming.data?.length}
        actionLabel="All sessions"
        onAction={() => router.push('/(app)/sessions')}
      />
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
        <EmptyState title="No upcoming sessions scheduled" icon="calendar" />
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
        title="Clinical Team Coverage"
        subtitle="Active assignments derived from supervised children"
        count={teamCoverage.length}
      />
      {teamCoverage.length ? (
        <Card padding="compact" style={localStyles.coverageCard}>
          {teamCoverage.slice(0, 5).map((member, index) => (
            <View
              key={member.therapistId}
              style={[
                localStyles.memberRow,
                index === Math.min(teamCoverage.length, 5) - 1 && localStyles.memberRowLast,
              ]}
            >
              <View style={localStyles.memberText}>
                <Text style={localStyles.memberName} numberOfLines={1}>
                  {member.name}
                </Text>
                <Text style={localStyles.memberMeta} numberOfLines={1}>
                  {member.therapyTypes.map((t) => t.replace(/_/g, ' ')).join(', ') || 'Therapy'}
                </Text>
              </View>
              <Tag tone="purple" size="compact">
                {member.assignedChildren.length} {member.assignedChildren.length === 1 ? 'child' : 'children'}
              </Tag>
            </View>
          ))}
        </Card>
      ) : (
        <EmptyState
          title="No clinician assignments found"
          detail="Therapist-child pairings appear here once children are assigned."
          icon="users"
        />
      )}

      {feedbackItems.length > 0 ? (
        <Card
          variant="interactive"
          leadingIcon="star"
          eyebrow="Family Feedback"
          title={`${feedbackItems.length} Recent Session Review${feedbackItems.length > 1 ? 's' : ''}`}
          subtitle="Tap to read parent session feedback and therapist responses."
          onPress={() => router.push('/(app)/reviews')}
        />
      ) : null}

      <SectionHeader title="Clinical Oversight Tools" />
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
        eyebrow="Clinical Supervision"
        title={`${getGreeting()}, ${firstName(user.name)}`}
        subtitle="Oversee therapy quality, resolve clinical concerns, and verify care documentation."
        roleLabel="Lead Therapist"
        roleTone="purple"
        metaPill={notesOwed > 0 ? `${notesOwed} Notes Owed` : undefined}
        metaTone="amber"
      />

      {isInitialLoading ? (
        <DashboardSkeleton />
      ) : children.error && concerns.error ? (
        <ErrorState
          title="Could not load clinical supervision"
          message={children.error}
          onRetry={() => void refresh()}
        />
      ) : (
        <>
          {openConcerns.length > 0 || pendingChanges.length > 0 ? (
            <NoticeBanner
              tone="warning"
              title={`${openConcerns.length} Open Concern${openConcerns.length === 1 ? '' : 's'} · ${pendingChanges.length} Schedule Request${pendingChanges.length === 1 ? '' : 's'}`}
              message="Prioritize supervisory clinical guidance and family schedule reviews."
            />
          ) : null}
          <DashboardMetricGrid items={metrics} loading={children.loading && concerns.loading} />
          <DashboardTwoColumn primary={primaryColumn} secondary={secondaryColumn} />
        </>
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  coverageCard: {
    marginBottom: space.md,
  },
  memberRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
    paddingVertical: space.sm,
    borderBottomWidth: 1,
    borderBottomColor: colors.borderSubtle,
  },
  memberRowLast: {
    borderBottomWidth: 0,
  },
  memberText: {
    flex: 1,
    minWidth: 0,
  },
  memberName: {
    ...typographyStyles.cardTitle,
    color: colors.textPrimary,
  },
  memberMeta: {
    ...typographyStyles.caption,
    textTransform: 'capitalize',
    marginTop: 1,
  },
  starText: {
    fontWeight: typography.weight.semibold,
  },
});
