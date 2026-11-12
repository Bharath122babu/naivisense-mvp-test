import React, { useEffect, useMemo, useState } from 'react';
import { RefreshControl, StyleSheet, View } from 'react-native';
import { useRouter } from 'expo-router';
import { asMessage } from '../../api/client';
import { data } from '../../data/repositories';
import {
  firstName,
  recordId,
  type Child,
  type DietPlan,
  type HomePlan,
  type Notice,
  type Session,
  type TaskLog,
  type User,
} from '../../data/domain';
import { useRemote } from '../../hooks/useRemote';
import {
  Button,
  Card,
  ConfirmationDialog,
  EmptyState,
  ErrorState,
  InlineError,
  LoadState,
  Screen,
  SectionHeader,
} from '../Ui';
import { ActivePlan, ChildCard, DietPlanCard, SessionCard } from '../DomainCard';
import {
  ActivityCard,
  ChildSwitcher,
  DashboardHeader,
  DashboardMetricGrid,
  DashboardSkeleton,
  DashboardTwoColumn,
  NotificationSummary,
  ProgressSummary,
  QuickActionsPanel,
  type DashboardMetricItem,
  type QuickActionItem,
} from '../dashboard';
import { colors, space } from '../../theme/tokens';
import {
  formatSessionWallClock,
  getGreeting,
  getTodayHomeTasks,
  optional404,
} from './helpers';

export function ParentDashboard({ user }: { user: User }) {
  const router = useRouter();
  const userId = recordId(user);

  const children = useRemote<Child[]>(() => data.children.list(), [userId]);
  const upcoming = useRemote<Session[]>(() => data.sessions.upcoming(), [userId]);
  const notifications = useRemote<Notice[]>(() => data.utility.notifications(), [userId]);

  const childrenList = children.data ?? [];
  const [selectedChildId, setSelectedChildId] = useState('');

  useEffect(() => {
    if (!childrenList.length) {
      if (selectedChildId) setSelectedChildId('');
      return;
    }
    const stillExists = childrenList.some((c) => recordId(c) === selectedChildId);
    if (!stillExists) {
      setSelectedChildId(recordId(childrenList[0]));
    }
  }, [childrenList, selectedChildId]);

  const selectedChild = useMemo(
    () => childrenList.find((c) => recordId(c) === selectedChildId) ?? childrenList[0] ?? null,
    [childrenList, selectedChildId]
  );
  const activeChildId = selectedChild ? recordId(selectedChild) : '';

  const homePlan = useRemote<HomePlan | null>(
    () => (activeChildId ? optional404(() => data.care.homePlan(activeChildId)) : Promise.resolve(null)),
    [activeChildId]
  );
  const dietPlan = useRemote<DietPlan | null>(
    () => (activeChildId ? optional404(() => data.care.dietPlan(activeChildId)) : Promise.resolve(null)),
    [activeChildId]
  );
  const homework = useRemote<TaskLog[]>(
    () => (activeChildId ? data.care.homework(activeChildId) : Promise.resolve([])),
    [activeChildId]
  );
  const progress = useRemote<Record<string, unknown> | null>(
    () => (activeChildId ? optional404(() => data.care.progress(activeChildId)) : Promise.resolve(null)),
    [activeChildId]
  );
  const pendingAttendance = useRemote<Session[]>(
    () => (activeChildId ? data.sessions.pending(activeChildId) : Promise.resolve([])),
    [activeChildId]
  );

  const [manualRefreshing, setManualRefreshing] = useState(false);
  const [taskBusyId, setTaskBusyId] = useState<string | null>(null);
  const [undoTaskId, setUndoTaskId] = useState<string | null>(null);
  const [taskError, setTaskError] = useState<string | null>(null);
  const [attendanceBusyId, setAttendanceBusyId] = useState<string | null>(null);
  const [attendanceError, setAttendanceError] = useState<string | null>(null);

  const refresh = async () => {
    setManualRefreshing(true);
    try {
      await Promise.allSettled([
        children.reload(),
        upcoming.reload(),
        notifications.reload(),
        homePlan.reload(),
        dietPlan.reload(),
        homework.reload(),
        progress.reload(),
        pendingAttendance.reload(),
      ]);
    } finally {
      setManualRefreshing(false);
    }
  };

  const homeSummary = useMemo(
    () => getTodayHomeTasks(homePlan.data, homework.data),
    [homePlan.data, homework.data]
  );

  const urgentCheckinSession = useMemo(() => {
    const pendingForChild = pendingAttendance.data?.[0];
    if (pendingForChild) return pendingForChild;
    return (upcoming.data ?? []).find((s) => s.hasPendingAttendance) ?? null;
  }, [pendingAttendance.data, upcoming.data]);

  const handleMarkTaskDone = async (taskId: string) => {
    if (!homePlan.data || taskBusyId) return;
    setTaskBusyId(taskId);
    setTaskError(null);
    try {
      await data.care.completeTask(recordId(homePlan.data), taskId, '');
      await Promise.allSettled([homework.reload(), progress.reload()]);
    } catch (e) {
      setTaskError(asMessage(e));
    } finally {
      setTaskBusyId(null);
    }
  };

  const handleConfirmUndo = async () => {
    if (!homePlan.data || !undoTaskId || taskBusyId) return;
    setTaskBusyId(undoTaskId);
    setTaskError(null);
    try {
      await data.care.undoTask(recordId(homePlan.data), undoTaskId);
      setUndoTaskId(null);
      await Promise.allSettled([homework.reload(), progress.reload()]);
    } catch (e) {
      setTaskError(asMessage(e));
    } finally {
      setTaskBusyId(null);
    }
  };

  const handleCheckIn = async (session: Session) => {
    if (attendanceBusyId) return;
    const sid = recordId(session);
    if (session.mode !== 'online') {
      router.push({ pathname: '/(app)/session/[id]', params: { id: sid } });
      return;
    }
    setAttendanceBusyId(sid);
    setAttendanceError(null);
    try {
      await data.attendance.parentCheckin(sid);
      await Promise.allSettled([upcoming.reload(), pendingAttendance.reload()]);
    } catch (e) {
      setAttendanceError(asMessage(e));
    } finally {
      setAttendanceBusyId(null);
    }
  };

  const isInitialLoading = children.loading && !children.data;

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
      key: 'tasks',
      label: "Today's Tasks Done",
      value: homeSummary.planIsCurrent ? `${homeSummary.doneCount}/${homeSummary.tasks.length}` : '0',
      icon: 'activity',
      tone: homeSummary.tasks.length > 0 && homeSummary.doneCount === homeSummary.tasks.length ? 'green' : 'blue',
      hint: homeSummary.planIsCurrent ? 'Home care' : 'No active plan',
    },
    {
      key: 'sessions',
      label: 'Upcoming Sessions',
      value: upcoming.data?.length ?? 0,
      icon: 'calendar',
      tone: 'teal',
      onPress: () => router.push('/(app)/sessions'),
    },
  ];

  const quickActions: QuickActionItem[] = [
    {
      key: 'chat',
      title: 'Care Assistant Chat',
      description: "Ask questions about your child's home activities and routines.",
      icon: 'chat',
      onPress: () => router.push('/(app)/chat'),
    },
    {
      key: 'concerns',
      title: 'Raise or Track Concerns',
      description: 'Share observations directly with your child’s clinical team.',
      icon: 'alert-circle',
      onPress: () =>
        router.push(
          activeChildId
            ? { pathname: '/(app)/concerns', params: { childId: activeChildId } }
            : '/(app)/concerns'
        ),
    },
    {
      key: 'videos',
      title: 'Home Observation Videos',
      description: 'View shared videos or upload home practice moments.',
      icon: 'video',
      onPress: () =>
        router.push(
          activeChildId
            ? { pathname: '/(app)/videos', params: { childId: activeChildId } }
            : '/(app)/videos'
        ),
    },
    {
      key: 'payments',
      title: 'Fee & Payment Records',
      description: 'View session billing status and payment history.',
      icon: 'credit-card',
      onPress: () => router.push('/(app)/payments'),
    },
  ];

  const primaryColumn = (
    <View>
      <SectionHeader
        title="Today's Home Activities"
        subtitle={selectedChild ? `Scheduled for ${selectedChild.name}` : undefined}
        count={homeSummary.tasks.length}
        actionLabel={activeChildId ? 'View care profile' : undefined}
        onAction={
          activeChildId
            ? () => router.push({ pathname: '/(app)/child/[id]', params: { id: activeChildId } })
            : undefined
        }
      />

      <InlineError message={taskError} />

      <LoadState
        loading={Boolean(activeChildId && (homePlan.loading || homework.loading) && !homePlan.data)}
        error={homePlan.error || homework.error}
        retry={() => void Promise.allSettled([homePlan.reload(), homework.reload()])}
      >
        {homeSummary.planIsCurrent && homeSummary.tasks.length > 0 ? (
          homeSummary.tasks.map((task) => (
            <ActivityCard
              key={task.taskId}
              task={task}
              busy={taskBusyId === task.taskId}
              onComplete={(tid) => void handleMarkTaskDone(tid)}
              onUndo={(tid) => setUndoTaskId(tid)}
            />
          ))
        ) : (
          <EmptyState
            title="No home activities scheduled today"
            detail={
              selectedChild
                ? `When ${firstName(selectedChild.name)}'s therapist assigns an active home plan for today, daily exercises will appear here.`
                : 'Enrolled home care routines will appear here once your care centre assigns them.'
            }
            icon="activity"
            actionLabel={activeChildId ? 'Open child record' : undefined}
            onAction={
              activeChildId
                ? () => router.push({ pathname: '/(app)/child/[id]', params: { id: activeChildId } })
                : undefined
            }
          />
        )}
      </LoadState>

      <SectionHeader
        title="Upcoming Sessions"
        count={upcoming.data?.length}
        actionLabel="View schedule"
        onAction={() => router.push('/(app)/sessions')}
      />
      <LoadState
        loading={upcoming.loading && !upcoming.data}
        error={upcoming.error}
        retry={() => void upcoming.reload()}
      >
        {upcoming.data?.length ? (
          upcoming.data.slice(0, 3).map((session) => (
            <SessionCard
              key={recordId(session)}
              session={session}
              busyAttendance={attendanceBusyId === recordId(session)}
              onMarkAttendance={
                session.hasPendingAttendance ? () => void handleCheckIn(session) : undefined
              }
              onPress={() =>
                router.push({ pathname: '/(app)/session/[id]', params: { id: recordId(session) } })
              }
            />
          ))
        ) : (
          <EmptyState
            title="No upcoming sessions"
            detail="Scheduled appointments with your care centre will appear here."
            icon="calendar"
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

      {selectedChild ? (
        <ProgressSummary
          childName={firstName(selectedChild.name)}
          progress={progress.data}
          onOpenReport={() =>
            router.push({ pathname: '/(app)/report/[id]', params: { id: activeChildId } })
          }
        />
      ) : null}

      {homePlan.data ? (
        <>
          <SectionHeader title="Active Home Plan" />
          <ActivePlan plan={homePlan.data} />
        </>
      ) : null}

      {dietPlan.data ? (
        <>
          <SectionHeader title="Nutritional Guidance" />
          <DietPlanCard
            plan={dietPlan.data}
            onPress={
              activeChildId
                ? () => router.push({ pathname: '/(app)/child/[id]', params: { id: activeChildId } })
                : undefined
            }
          />
        </>
      ) : null}

      {childrenList.length > 0 ? (
        <>
          <SectionHeader
            title="My Children"
            count={childrenList.length}
            actionLabel={childrenList.length > 2 ? 'View all' : undefined}
            onAction={() => router.push('/(app)/children')}
          />
          {childrenList.slice(0, 2).map((child) => (
            <ChildCard
              key={recordId(child)}
              child={child}
              onPress={() =>
                router.push({ pathname: '/(app)/child/[id]', params: { id: recordId(child) } })
              }
            />
          ))}
        </>
      ) : null}

      <SectionHeader title="Care & Support" />
      <QuickActionsPanel actions={quickActions} />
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
        eyebrow="Family Care Workspace"
        title={`${getGreeting()}, ${firstName(user.name)}`}
        subtitle="Stay connected with daily home care tasks, sessions, and clinical updates."
        roleLabel="Parent"
        roleTone="teal"
      />

      {isInitialLoading ? (
        <DashboardSkeleton />
      ) : children.error ? (
        <ErrorState
          title="Could not load family workspace"
          message={children.error}
          onRetry={() => void refresh()}
        />
      ) : (
        <>
          {childrenList.length > 0 ? (
            <ChildSwitcher
              childrenList={childrenList}
              selectedId={activeChildId}
              onSelect={setSelectedChildId}
              label={childrenList.length > 1 ? 'Switch Child Context' : 'Enrolled Child'}
            />
          ) : null}

          {urgentCheckinSession ? (
            <View style={localStyles.checkinWrap}>
              <InlineError message={attendanceError} />
              <Card
                variant="status"
                status="pending"
                statusLabel="Check-in Open"
                leadingIcon="check-circle"
                eyebrow="Attendance Check-in"
                title={
                  urgentCheckinSession.child_name
                    ? `${urgentCheckinSession.child_name} · ${(
                        urgentCheckinSession.type ||
                        urgentCheckinSession.therapy_type ||
                        'Therapy Session'
                      ).replace(/_/g, ' ')}`
                    : 'Session Attendance Due'
                }
                subtitle={`${formatSessionWallClock(urgentCheckinSession).dateLabel} at ${
                  formatSessionWallClock(urgentCheckinSession).timeLabel
                } (${urgentCheckinSession.mode === 'online' ? 'Online' : 'In-Centre'})`}
                style={localStyles.noBottomMargin}
              >
                <View style={localStyles.checkinAction}>
                  <Button
                    label={
                      urgentCheckinSession.mode === 'online'
                        ? 'Mark Online Attendance'
                        : 'Open Session to Check In'
                    }
                    variant="primary"
                    size="small"
                    leadingIcon="check-circle"
                    loading={attendanceBusyId === recordId(urgentCheckinSession)}
                    fullWidth={false}
                    onPress={() => void handleCheckIn(urgentCheckinSession)}
                  />
                </View>
              </Card>
            </View>
          ) : null}

          <DashboardMetricGrid items={metrics} loading={children.loading} />
          <DashboardTwoColumn primary={primaryColumn} secondary={secondaryColumn} />
        </>
      )}

      <ConfirmationDialog
        visible={Boolean(undoTaskId)}
        title="Undo Task Completion?"
        message="This removes today's pending home activity log so you can mark it again later."
        confirmLabel="Remove Log"
        destructive
        loading={Boolean(taskBusyId)}
        onConfirm={() => void handleConfirmUndo()}
        onCancel={() => {
          if (!taskBusyId) setUndoTaskId(null);
        }}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  checkinWrap: {
    marginBottom: space.md,
  },
  checkinAction: {
    marginTop: space.xs,
  },
  noBottomMargin: {
    marginBottom: 0,
  },
});
