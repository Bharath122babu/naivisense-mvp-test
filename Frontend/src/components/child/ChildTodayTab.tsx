import React, { useMemo, useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { asMessage, ApiError } from '../../api/client';
import { data } from '../../data/repositories';
import type { DietPlan, HomePlan, Session, TaskLog } from '../../data/domain';
import { recordId } from '../../data/domain';
import { useRemote } from '../../hooks/useRemote';
import { locationService } from '../../services/LocationService';
import {
  Button,
  Card,
  ConfirmationDialog,
  EmptyState,
  FormField,
  InlineError,
  LoadState,
  NoticeBanner,
  SectionHeader,
  StatusBadge,
  Tag,
} from '../Ui';
import { SessionCard } from '../DomainCard';
import { DietMealCheckIn } from '../DietMealCheckIn';
import { getTodayHomeTasks } from '../dashboards/helpers';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';

function optional<T>(load: () => Promise<T>): Promise<T | null> {
  return load().catch((error: unknown) => {
    if (error instanceof ApiError && error.status === 404) return null;
    throw error;
  });
}

export interface ChildTodayTabProps {
  childId: string;
  onOpenSession: (sessionId: string) => void;
  onDataChanged?: () => void;
}

const TIME_LABELS: Record<'morning' | 'afternoon' | 'evening', string> = {
  morning: 'Morning Routine',
  afternoon: 'Afternoon Practice',
  evening: 'Evening Wind-down',
};

/**
 * Parent daily care execution workspace combining:
 * 1) Active session attendance check-ins (GPS geofence for offline, direct for online)
 * 2) Today's scheduled home therapy activities grouped by time of day
 * 3) Today's scheduled meal check-ins
 */
export function ChildTodayTab({ childId, onOpenSession, onDataChanged }: ChildTodayTabProps) {
  const homePlan = useRemote<HomePlan | null>(
    () => optional(() => data.care.homePlan(childId)),
    [childId]
  );
  const dietPlan = useRemote<DietPlan | null>(
    () => optional(() => data.care.dietPlan(childId)),
    [childId]
  );
  const homework = useRemote<TaskLog[]>(() => data.care.homework(childId), [childId]);
  const pendingAttendance = useRemote<Session[]>(
    () => data.sessions.pending(childId),
    [childId]
  );

  const [completionNote, setCompletionNote] = useState('');
  const [busyTaskId, setBusyTaskId] = useState<string | null>(null);
  const [undoTaskId, setUndoTaskId] = useState<string | null>(null);
  const [taskError, setTaskError] = useState<string | null>(null);
  const [taskFeedback, setTaskFeedback] = useState<string | null>(null);

  const [confirmCheckinSession, setConfirmCheckinSession] = useState<Session | null>(null);
  const [checkinBusyId, setCheckinBusyId] = useState<string | null>(null);
  const [checkinError, setCheckinError] = useState<string | null>(null);
  const [checkinFeedback, setCheckinFeedback] = useState<string | null>(null);

  const todayHome = useMemo(
    () => getTodayHomeTasks(homePlan.data, homework.data),
    [homePlan.data, homework.data]
  );

  const groupedTasks = useMemo(() => {
    const groups: { key: 'morning' | 'afternoon' | 'evening'; label: string; items: typeof todayHome.tasks }[] = [
      { key: 'morning', label: TIME_LABELS.morning, items: [] },
      { key: 'afternoon', label: TIME_LABELS.afternoon, items: [] },
      { key: 'evening', label: TIME_LABELS.evening, items: [] },
    ];
    for (const item of todayHome.tasks) {
      const target = groups.find((g) => g.key === item.timeOfDay) ?? groups[0]!;
      target.items.push(item);
    }
    return groups.filter((g) => g.items.length > 0);
  }, [todayHome.tasks]);

  const handleCompleteTask = async (taskId: string) => {
    if (!homePlan.data || busyTaskId) return;
    setBusyTaskId(taskId);
    setTaskError(null);
    setTaskFeedback(null);
    try {
      await data.care.completeTask(recordId(homePlan.data), taskId, completionNote.trim() || 'Completed');
      setCompletionNote('');
      await homework.reload();
      setTaskFeedback('Activity logged and submitted to your centre team for review.');
      onDataChanged?.();
    } catch (e) {
      setTaskError(asMessage(e));
    } finally {
      setBusyTaskId(null);
    }
  };

  const handleConfirmUndo = async () => {
    if (!homePlan.data || !undoTaskId || busyTaskId) return;
    setBusyTaskId(undoTaskId);
    setTaskError(null);
    setTaskFeedback(null);
    try {
      await data.care.undoTask(recordId(homePlan.data), undoTaskId);
      setUndoTaskId(null);
      await homework.reload();
      setTaskFeedback('Pending home activity log removed.');
      onDataChanged?.();
    } catch (e) {
      setTaskError(asMessage(e));
    } finally {
      setBusyTaskId(null);
    }
  };

  const handleConfirmCheckin = async () => {
    if (!confirmCheckinSession || checkinBusyId) return;
    const sid = recordId(confirmCheckinSession);
    setCheckinBusyId(sid);
    setCheckinError(null);
    setCheckinFeedback(null);
    try {
      let locationPayload: { lat: number; lng: number } | undefined;
      if (confirmCheckinSession.mode !== 'online') {
        const coords = await locationService.getCurrentPosition();
        locationPayload = { lat: coords.latitude, lng: coords.longitude };
      }
      await data.attendance.parentCheckin(sid, locationPayload);
      setConfirmCheckinSession(null);
      await pendingAttendance.reload();
      setCheckinFeedback('Session attendance check-in recorded successfully.');
      onDataChanged?.();
    } catch (e) {
      setCheckinError(asMessage(e));
      setConfirmCheckinSession(null);
    } finally {
      setCheckinBusyId(null);
    }
  };

  return (
    <View style={localStyles.container}>
      {/* 1. Session Attendance Check-Ins */}
      {(pendingAttendance.data?.length ?? 0) > 0 || checkinFeedback || checkinError ? (
        <View style={localStyles.sectionWrap}>
          <SectionHeader
            title="Session Attendance Check-In"
            count={pendingAttendance.data?.length ?? 0}
          />
          <InlineError message={checkinError} />
          {checkinFeedback ? (
            <View style={{ marginBottom: space.sm }}>
              <NoticeBanner tone="teal" title="Attendance Recorded" message={checkinFeedback} />
            </View>
          ) : null}
          {(pendingAttendance.data ?? []).map((session) => (
            <SessionCard
              key={recordId(session)}
              session={session}
              busyAttendance={checkinBusyId === recordId(session)}
              onMarkAttendance={() => setConfirmCheckinSession(session)}
              onPress={() => onOpenSession(recordId(session))}
            />
          ))}
        </View>
      ) : null}

      {/* 2. Today's Home Therapy Activities */}
      <SectionHeader
        title="Today's Home Therapy Activities"
        subtitle={
          todayHome.planIsCurrent && homePlan.data?.title
            ? `${homePlan.data.title} · ${todayHome.doneCount}/${todayHome.tasks.length} logged`
            : undefined
        }
        count={todayHome.tasks.length}
      />

      <LoadState
        loading={(homePlan.loading || homework.loading) && !homePlan.data}
        error={homePlan.error || homework.error}
        retry={() => void Promise.allSettled([homePlan.reload(), homework.reload()])}
      >
        <InlineError message={taskError} />
        {taskFeedback ? (
          <View style={{ marginBottom: space.sm }}>
            <NoticeBanner tone="teal" title="Activity Updated" message={taskFeedback} />
          </View>
        ) : null}

        {todayHome.planIsCurrent && homePlan.data ? (
          todayHome.tasks.length > 0 ? (
            <>
              <FormField
                label="Optional Caregiver Observation Note"
                placeholder="Share how your child responded before tapping Complete..."
                value={completionNote}
                onChange={setCompletionNote}
                type="multiline"
              />

              {groupedTasks.map((group) => (
                <View key={group.key} style={localStyles.groupWrap}>
                  <Text style={localStyles.groupTitle}>{group.label}</Text>
                  {group.items.map((task) => {
                    const isBusy = busyTaskId === task.taskId;
                    const badgeStatus =
                      task.logStatus === 'approved'
                        ? 'approved'
                        : task.logStatus === 'pending'
                          ? 'pending'
                          : task.logStatus === 'rejected'
                            ? 'rejected'
                            : 'inactive';
                    const badgeLabel =
                      task.logStatus === 'approved'
                        ? 'Verified'
                        : task.logStatus === 'pending'
                          ? 'Pending Verification'
                          : task.logStatus === 'rejected'
                            ? 'Needs Redo'
                            : 'Due Today';

                    return (
                      <Card
                        key={task.taskId}
                        variant="clinical"
                        style={localStyles.taskCard}
                      >
                        <View style={localStyles.taskTopRow}>
                          <Tag tone="teal" size="compact" icon="clock">
                            {task.durationMin} min
                          </Tag>
                          <StatusBadge status={badgeStatus} label={badgeLabel} size="compact" />
                        </View>

                        <Text style={localStyles.taskTitle}>{task.title}</Text>
                        {task.description ? (
                          <Text style={localStyles.taskDesc}>{task.description}</Text>
                        ) : null}

                        {task.instructions.length > 0 ? (
                          <View style={localStyles.stepsList}>
                            {task.instructions.map((step, idx) => (
                              <Text key={idx} style={localStyles.stepLine}>
                                {idx + 1}. {step}
                              </Text>
                            ))}
                          </View>
                        ) : null}

                        <View style={localStyles.taskFooter}>
                          {task.canComplete ? (
                            <Button
                              label="Complete Activity"
                              variant="primary"
                              size="small"
                              leadingIcon="check-circle"
                              loading={isBusy}
                              disabled={Boolean(busyTaskId)}
                              fullWidth={false}
                              onPress={() => void handleCompleteTask(task.taskId)}
                            />
                          ) : task.canUndo ? (
                            <Button
                              label="Undo Completion"
                              variant="outline"
                              size="small"
                              leadingIcon="refresh"
                              loading={isBusy}
                              disabled={Boolean(busyTaskId)}
                              fullWidth={false}
                              onPress={() => setUndoTaskId(task.taskId)}
                            />
                          ) : (
                            <Text style={localStyles.verifiedCopy}>
                              Reviewed and verified by clinician
                            </Text>
                          )}
                        </View>
                      </Card>
                    );
                  })}
                </View>
              ))}
            </>
          ) : (
            <EmptyState
              title="No home activities scheduled today"
              detail="Activities will appear here on the scheduled weekdays in your child's active plan."
              icon="calendar"
            />
          )
        ) : (
          <EmptyState
            title="No active home therapy plan"
            detail="Structured daily exercises appear here once your child's therapist approves a home plan."
            icon="activity"
          />
        )}
      </LoadState>

      {/* 3. Today's Nutrition & Meals */}
      <View style={localStyles.dietSection}>
        <LoadState
          loading={dietPlan.loading && !dietPlan.data}
          error={dietPlan.error}
          retry={() => void dietPlan.reload()}
        >
          {dietPlan.data ? (
            <DietMealCheckIn plan={dietPlan.data} />
          ) : (
            <>
              <SectionHeader title="Today's Scheduled Meals" />
              <EmptyState
                title="No active diet plan"
                detail="Daily meal checklists appear once your care centre activates a diet plan."
                icon="diet"
              />
            </>
          )}
        </LoadState>
      </View>

      <ConfirmationDialog
        visible={Boolean(undoTaskId)}
        title="Undo Activity Completion?"
        message="This removes today's unreviewed activity log so you can mark it again later."
        confirmLabel="Remove Log"
        destructive
        loading={Boolean(busyTaskId)}
        onConfirm={() => void handleConfirmUndo()}
        onCancel={() => {
          if (!busyTaskId) setUndoTaskId(null);
        }}
      />

      <ConfirmationDialog
        visible={Boolean(confirmCheckinSession)}
        title="Confirm Session Attendance"
        message={
          confirmCheckinSession?.mode === 'online'
            ? 'Confirm that you and your child are checking into this online session.'
            : 'In-centre check-in requests your current location to verify centre arrival within the geofence.'
        }
        confirmLabel="Mark Attendance"
        loading={Boolean(checkinBusyId)}
        onConfirm={() => void handleConfirmCheckin()}
        onCancel={() => {
          if (!checkinBusyId) setConfirmCheckinSession(null);
        }}
      />
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    paddingBottom: space.xl,
  },
  sectionWrap: {
    marginBottom: space.lg,
  },
  groupWrap: {
    marginBottom: space.md,
  },
  groupTitle: {
    ...typographyStyles.label,
    color: colors.primary,
    marginBottom: space.sm,
  },
  taskCard: {
    marginBottom: space.sm,
  },
  taskTopRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.xs,
    marginBottom: space.xs,
  },
  taskTitle: {
    ...typographyStyles.cardTitle,
    color: colors.primary,
  },
  taskDesc: {
    ...typographyStyles.bodySecondary,
    marginTop: 4,
  },
  stepsList: {
    marginTop: space.sm,
    padding: space.sm,
    borderRadius: radius.sm,
    backgroundColor: colors.surfaceMuted,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    gap: 4,
  },
  stepLine: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
  },
  taskFooter: {
    marginTop: space.md,
    paddingTop: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
  verifiedCopy: {
    ...typographyStyles.caption,
    color: colors.success,
    fontWeight: typography.weight.semibold,
  },
  dietSection: {
    marginTop: space.md,
  },
});
