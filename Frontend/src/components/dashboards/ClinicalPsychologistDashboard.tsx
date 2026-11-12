import React, { useEffect, useMemo, useState } from 'react';
import { RefreshControl, StyleSheet, Text, View } from 'react-native';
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
  type VideoItem,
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
  Tag,
} from '../Ui';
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
  extractLatestAssessment,
  formatChildMeta,
  formatShortTimestamp,
  getGreeting,
  resolveChildMap,
  resolveChildName,
} from './helpers';

const OBJECT_ID_RE = /^[a-f\d]{24}$/i;

/**
 * Clinical Psychologist Dashboard.
 * Strictly RBAC-safe: reads observation videos, open concerns, open alerts,
 * upcoming appointments, and read-only assessments; never queries therapist-only
 * follow-up queues or links to therapist-only assessment creation forms.
 */
export function ClinicalPsychologistDashboard({ user }: { user: User }) {
  const router = useRouter();
  const userId = recordId(user);

  const children = useRemote<Child[]>(() => data.children.list(), [userId]);
  const videos = useRemote<VideoItem[]>(() => data.videos.list(), [userId]);
  const concerns = useRemote<Concern[]>(() => data.concerns.list(undefined, 'open'), [userId]);
  const alerts = useRemote<AlertItem[]>(() => data.alerts.list(undefined, 'open'), [userId]);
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

  const assessments = useRemote<Record<string, unknown>[]>(
    () => (activeChildId ? data.care.assessment(activeChildId) : Promise.resolve([])),
    [activeChildId]
  );

  const [manualRefreshing, setManualRefreshing] = useState(false);

  const refresh = async () => {
    setManualRefreshing(true);
    try {
      await Promise.allSettled([
        children.reload(),
        videos.reload(),
        concerns.reload(),
        alerts.reload(),
        upcoming.reload(),
        notifications.reload(),
        assessments.reload(),
      ]);
    } finally {
      setManualRefreshing(false);
    }
  };

  const videoList = videos.data ?? [];
  const openConcerns = concerns.data ?? [];
  const openAlerts = alerts.data ?? [];
  const upcomingList = upcoming.data ?? [];
  const latestAssessment = useMemo(() => extractLatestAssessment(assessments.data), [assessments.data]);

  const isInitialLoading = children.loading && !children.data && videos.loading && !videos.data;

  const metrics: DashboardMetricItem[] = [
    {
      key: 'children',
      label: 'Children in Care',
      value: childrenList.length,
      icon: 'users',
      tone: 'teal',
      onPress: () => router.push('/(app)/children'),
    },
    {
      key: 'videos',
      label: 'Observation Videos',
      value: videoList.length,
      icon: 'video',
      tone: 'purple',
      onPress: () => router.push('/(app)/videos'),
    },
    {
      key: 'cases',
      label: 'Open Concerns & Alerts',
      value: openConcerns.length + openAlerts.length,
      icon: 'alert-circle',
      tone: openConcerns.length + openAlerts.length > 0 ? 'amber' : 'green',
      onPress: () => router.push('/(app)/concerns'),
    },
    {
      key: 'sessions',
      label: 'Upcoming Sessions',
      value: upcomingList.length,
      icon: 'calendar',
      tone: 'blue',
      onPress: () => router.push('/(app)/sessions'),
    },
  ];

  const tools: QuickActionItem[] = [
    {
      key: 'videos',
      title: 'Clinical Observation Videos',
      description: 'Review internal recordings or upload behavioural observation clips.',
      right: videoList.length > 0 ? `${videoList.length} clips` : undefined,
      icon: 'video',
      onPress: () => router.push('/(app)/videos'),
    },
    {
      key: 'workspace',
      title: 'Assessments AI Workspace',
      description: 'Generate diagnostic reference summaries and observation notes.',
      icon: 'workspace',
      onPress: () =>
        router.push(
          OBJECT_ID_RE.test(activeChildId)
            ? { pathname: '/(app)/workspace', params: { childId: activeChildId } }
            : '/(app)/workspace'
        ),
    },
    {
      key: 'concerns',
      title: 'Clinical Concerns Queue',
      description: 'Track and raise developmental or behavioural observations.',
      icon: 'alert-circle',
      onPress: () =>
        router.push(
          OBJECT_ID_RE.test(activeChildId)
            ? { pathname: '/(app)/concerns', params: { childId: activeChildId } }
            : '/(app)/concerns'
        ),
    },
    {
      key: 'calendar',
      title: 'Clinical Calendar',
      description: 'Inspect upcoming schedule blocks and appointment times.',
      icon: 'calendar',
      onPress: () => router.push('/(app)/calendar'),
    },
    {
      key: 'children',
      title: 'Children Directory',
      description: 'Inspect complete child histories, goals, and published reviews.',
      icon: 'users',
      onPress: () => router.push('/(app)/children'),
    },
  ];

  const primaryColumn = (
    <View>
      <SectionHeader
        title="Observation Videos Hub"
        count={videoList.length}
        actionLabel="All videos"
        onAction={() => router.push('/(app)/videos')}
      />
      <LoadState
        loading={videos.loading && !videos.data}
        error={videos.error}
        retry={() => void videos.reload()}
      >
        {videoList.length > 0 ? (
          videoList.slice(0, 3).map((video) => {
            const vid = recordId(video);
            const childLabel = video.child_id
              ? resolveChildName(video.child_id, childMap, 'Assigned child')
              : 'General Reference';
            const isInternal = video.visibility === 'internal';
            const validId = OBJECT_ID_RE.test(vid);
            return (
              <PendingActionCard
                key={vid || video.title}
                tagLabel={isInternal ? 'INTERNAL' : 'PARENT VISIBLE'}
                tagTone={isInternal ? 'amber' : 'teal'}
                icon="video"
                tone={isInternal ? 'warning' : 'teal'}
                meta={`${video.category.replace(/_/g, ' ').toUpperCase()} · ${formatShortTimestamp(video.created_at)}`}
                title={video.title || 'Clinical Observation Recording'}
                subtitle={`${childLabel}${video.description ? ` — ${video.description}` : ''}`}
                onPress={() =>
                  validId
                    ? router.push({ pathname: '/(app)/video/[id]', params: { id: vid } })
                    : router.push('/(app)/videos')
                }
              />
            );
          })
        ) : (
          <EmptyState
            title="No observation recordings yet"
            detail="Clinical observation clips uploaded for behavioural review will appear here."
            icon="video"
            actionLabel="Open Video Hub"
            onAction={() => router.push('/(app)/videos')}
          />
        )}
      </LoadState>

      <SectionHeader
        title="Open Concerns & Behavioural Alerts"
        count={openConcerns.length + openAlerts.length}
        actionLabel="Concerns queue"
        onAction={() => router.push('/(app)/concerns')}
      />
      <LoadState
        loading={concerns.loading && !concerns.data}
        error={concerns.error}
        retry={() => void Promise.allSettled([concerns.reload(), alerts.reload()])}
      >
        {openConcerns.length > 0 || openAlerts.length > 0 ? (
          <View>
            {openConcerns.slice(0, 2).map((c) => (
              <PendingActionCard
                key={`psy-c-${recordId(c)}`}
                tagLabel={c.category.toUpperCase()}
                tagTone="amber"
                status={c.status}
                icon="alert-circle"
                tone="warning"
                meta={formatShortTimestamp(c.created_at)}
                title={`${resolveChildName(c.child_id, childMap, 'Child')}: ${c.description}`}
                subtitle={`Reported by ${c.created_by_role.replace(/_/g, ' ')}`}
                onPress={() =>
                  router.push({ pathname: '/(app)/concerns', params: { childId: c.child_id } })
                }
              />
            ))}
            {openAlerts.slice(0, 2).map((a) => (
              <PendingActionCard
                key={`psy-a-${recordId(a)}`}
                tagLabel={a.severity.toUpperCase()}
                tagTone={a.severity === 'critical' || a.severity === 'high' ? 'red' : 'amber'}
                status={a.status}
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
            title="No open behavioural concerns or alerts"
            detail="Reported observations and elevated behavioural alerts appear here for clinical inspection."
            icon="check-circle"
          />
        )}
      </LoadState>

      <SectionHeader
        title="Upcoming Clinical Sessions"
        count={upcomingList.length}
        actionLabel="All sessions"
        onAction={() => router.push('/(app)/sessions')}
      />
      {upcomingList.length > 0 ? (
        upcomingList.slice(0, 3).map((session) => (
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
          title="No upcoming clinical sessions"
          detail="Psychological consultation sessions assigned to you will appear here."
          icon="calendar"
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
        title="Evaluation Snapshot (Read-Only)"
        subtitle="Inspect developmental scores and progress reports"
      />
      {childrenList.length > 0 ? (
        <>
          <ChildSwitcher
            childrenList={childrenList}
            selectedId={activeChildId}
            onSelect={setSelectedChildId}
            label="Select Child Profile"
          />
          {selectedChild ? (
            <Card
              variant="clinical"
              clinicalCategoryAccent
              leadingIcon="file-text"
              eyebrow="Latest Clinical Evaluation"
              title={selectedChild.name}
              subtitle={formatChildMeta(selectedChild)}
              trailing={
                latestAssessment?.riskLevel ? (
                  <StatusBadge
                    status={
                      latestAssessment.riskLevel === 'green'
                        ? 'active'
                        : latestAssessment.riskLevel === 'red'
                          ? 'warning'
                          : 'pending'
                    }
                    label={
                      latestAssessment.overallScorePct !== null
                        ? `${latestAssessment.overallScorePct}% Score`
                        : latestAssessment.type
                    }
                    size="compact"
                  />
                ) : (
                  <Tag tone="neutral" size="compact">
                    No Score
                  </Tag>
                )
              }
              style={localStyles.snapshotCard}
            >
              {assessments.loading && !assessments.data ? (
                <Text style={localStyles.snapshotBody}>Loading evaluation summary…</Text>
              ) : latestAssessment ? (
                <View style={localStyles.snapshotMetrics}>
                  <View style={localStyles.metricPill}>
                    <Text style={localStyles.metricValue}>
                      {latestAssessment.overallScorePct !== null
                        ? `${latestAssessment.overallScorePct}%`
                        : '—'}
                    </Text>
                    <Text style={localStyles.metricLabel}>Overall Score</Text>
                  </View>
                  <View style={localStyles.metricPill}>
                    <Text style={localStyles.metricValue}>{latestAssessment.type}</Text>
                    <Text style={localStyles.metricLabel}>{latestAssessment.dateLabel}</Text>
                  </View>
                </View>
              ) : (
                <Text style={localStyles.snapshotBody}>
                  No completed developmental assessment has been recorded for this child yet.
                </Text>
              )}

              <View style={localStyles.snapshotActions}>
                <Button
                  label="Open Child Record"
                  variant="primary"
                  size="small"
                  trailingIcon="chevron-right"
                  fullWidth={false}
                  onPress={() =>
                    router.push({ pathname: '/(app)/child/[id]', params: { id: activeChildId } })
                  }
                />
                <Button
                  label="Progress Report"
                  variant="outline"
                  size="small"
                  trailingIcon="chevron-right"
                  fullWidth={false}
                  onPress={() =>
                    router.push({ pathname: '/(app)/report/[id]', params: { id: activeChildId } })
                  }
                />
              </View>
            </Card>
          ) : null}
        </>
      ) : (
        <EmptyState
          title="No children available"
          detail="Children enrolled in your centre will appear here."
          icon="users"
        />
      )}

      <SectionHeader title="Psychological Care Tools" />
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
        eyebrow="Psychological & Behavioral Care"
        title={`${getGreeting()}, ${firstName(user.name)}`}
        subtitle="Review protected observation videos, behavioural concerns, and developmental evaluations."
        roleLabel="Clinical Psychologist"
        roleTone="purple"
        metaPill={
          openConcerns.length + openAlerts.length > 0
            ? `${openConcerns.length + openAlerts.length} Open Cases`
            : undefined
        }
        metaTone="amber"
      />

      {isInitialLoading ? (
        <DashboardSkeleton />
      ) : children.error && videos.error ? (
        <ErrorState
          title="Could not load psychology workspace"
          message={children.error}
          onRetry={() => void refresh()}
        />
      ) : (
        <>
          {openConcerns.length > 0 || openAlerts.length > 0 ? (
            <NoticeBanner
              tone="warning"
              title={`${openConcerns.length} Concern${openConcerns.length === 1 ? '' : 's'} · ${openAlerts.length} Alert${openAlerts.length === 1 ? '' : 's'}`}
              message="Open behavioural observations and escalated alerts are ready for review."
            />
          ) : null}
          <DashboardMetricGrid items={metrics} loading={children.loading && videos.loading} />
          <DashboardTwoColumn primary={primaryColumn} secondary={secondaryColumn} />
        </>
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  snapshotCard: {
    marginBottom: space.md,
  },
  snapshotBody: {
    ...typographyStyles.bodySecondary,
    marginBottom: space.md,
  },
  snapshotMetrics: {
    flexDirection: 'row',
    gap: space.sm,
    marginBottom: space.md,
  },
  metricPill: {
    flex: 1,
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.sm,
    padding: space.sm,
  },
  metricValue: {
    ...typographyStyles.numericData,
    fontSize: 17,
    lineHeight: 22,
    color: colors.primary,
    textTransform: 'capitalize',
  },
  metricLabel: {
    ...typographyStyles.caption,
    fontSize: 11,
    fontWeight: typography.weight.regular,
    marginTop: 2,
  },
  snapshotActions: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    paddingTop: space.xs,
    borderTopWidth: 1,
    borderTopColor: colors.borderSubtle,
  },
});
