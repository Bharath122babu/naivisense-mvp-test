import React, { useState } from 'react';
import { Alert, Pressable, RefreshControl, ScrollView, StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { ApiError, asMessage } from '../../../src/api/client';
import { data } from '../../../src/data/repositories';
import type { Child, Meal, Session, Task } from '../../../src/data/domain';
import { childAge, prettyDate, recordId } from '../../../src/data/domain';
import { isScheduled, loggedFor, centreDate, planCurrent } from '../../../src/lib/schedule';
import { useRemote } from '../../../src/hooks/useRemote';
import { ActivePlan, SessionCard } from '../../../src/components/DomainCard';
import { DietMealCheckIn } from '../../../src/components/DietMealCheckIn';
import {
  Action,
  AppHeader,
  Empty,
  InlineError,
  Input,
  Labeled,
  LoadState,
  NoticeBanner,
  Panel,
  RecordRow,
  Screen,
  SectionHeading,
  Tag,
  styles,
  type Tone,
} from '../../../src/components/Ui';
import { Icon, type IconName } from '../../../src/components/Icons';
import { color, round, shadow, space, typography } from '../../../src/theme/tokens';

function optional<T>(load: () => Promise<T>): Promise<T | null> {
  return load().catch((error: unknown) => {
    if (error instanceof ApiError && error.status === 404) return null;
    throw error;
  });
}

function Overview({ child }: { child: Child }) {
  const age = childAge(child);
  const diagnosis = Array.isArray(child.diagnosis) ? child.diagnosis.join(', ') : child.diagnosis;

  let severityTone: Tone = 'neutral';
  if (child.severity) {
    const sev = child.severity.toLowerCase();
    if (sev.includes('mild')) severityTone = 'teal';
    else if (sev.includes('moderate')) severityTone = 'amber';
    else if (sev.includes('severe')) severityTone = 'red';
  }

  return (
    <>
      <SectionHeading>Clinical Profile</SectionHeading>
      <Panel>
        <View style={childStyles.overviewHero}>
          <View style={childStyles.overviewAvatar}>
            <Text style={childStyles.overviewAvatarText}>
              {(child.name || 'C').slice(0, 2).toUpperCase()}
            </Text>
          </View>
          <View style={{ flex: 1 }}>
            <Text style={childStyles.overviewName}>{child.name}</Text>
            {child.severity ? (
              <Tag tone={severityTone} size="compact">
                {child.severity} support
              </Tag>
            ) : null}
          </View>
        </View>

        <View style={{ marginTop: space.md }}>
          <Labeled
            label="Age"
            value={age === null ? 'Not recorded' : `${age} years old`}
            icon="users"
          />
          <Labeled label="Date of birth" value={child.dob || 'Not recorded'} icon="calendar" />
          <Labeled label="Clinical diagnosis" value={diagnosis || 'Not recorded'} icon="activity" />
          <Labeled label="Record last updated" value={prettyDate(child.updated_at)} icon="clock" />
        </View>
      </Panel>
    </>
  );
}

function ChildToday({ id }: { id: string }) {
  const [busyId, setBusyId] = useState('');
  const [note, setNote] = useState('');
  const [mutationError, setMutationError] = useState<string | null>(null);

  const plan = useRemote(() => optional(() => data.care.homePlan(id)), [id]);
  const logs = useRemote(() => data.care.homework(id), [id]);

  const centreDay = centreDate(new Date(), plan.data?.center_utc_offset_seconds);
  const active = !!plan.data && planCurrent(plan.data);
  const tasks = active ? (plan.data?.tasks ?? []).filter((t) => isScheduled(t, centreDay)) : [];

  async function modify(task: Task, done: boolean) {
    const taskId = task.task_id ?? task.id;
    if (!taskId || !plan.data) return;
    setMutationError(null);
    setBusyId(taskId);
    try {
      if (done) await data.care.undoTask(plan.data._id, taskId);
      else await data.care.completeTask(plan.data._id, taskId, note);
      setNote('');
      await logs.reload();
    } catch (error) {
      setMutationError(asMessage(error));
    } finally {
      setBusyId('');
    }
  }

  return (
    <>
      <SectionHeading>Today's Home Activities</SectionHeading>
      <LoadState
        loading={plan.loading || logs.loading}
        error={plan.error || logs.error}
        retry={() => void Promise.all([plan.reload(), logs.reload()])}
      >
        {active && plan.data ? (
          <>
            <NoticeBanner
              tone="teal"
              title="Active Care Plan"
              message={plan.data.title || 'Follow instructions provided by your clinical team.'}
            />

            {tasks.length ? (
              tasks.map((task, index) => {
                const taskId = task.task_id ?? task.id ?? String(index);
                const done = loggedFor(task, logs.data ?? [], centreDay, plan.data?.center_utc_offset_seconds);
                return (
                  <Panel key={taskId} style={done ? childStyles.taskDonePanel : undefined}>
                    <View style={childStyles.taskHeaderRow}>
                      <Text style={childStyles.taskTitle}>
                        {task.title ?? task.name ?? `Activity ${index + 1}`}
                      </Text>
                      <Tag tone={done ? 'teal' : 'amber'} size="compact">
                        {done ? 'Completed today' : 'Pending'}
                      </Tag>
                    </View>
                    <Text style={childStyles.taskDescription}>
                      {task.description || 'Follow instructions provided by your therapist.'}
                    </Text>
                    <InlineError message={busyId === taskId ? mutationError : null} />
                    <Action
                      label={done ? 'Undo completion' : 'Mark activity complete'}
                      secondary={done}
                      icon={done ? 'refresh' : 'check'}
                      disabled={!task.task_id && !task.id}
                      busy={busyId === taskId}
                      onPress={() => {
                        if (done) {
                          Alert.alert('Undo completion?', 'Remove this activity log?', [
                            { text: 'Cancel', style: 'cancel' },
                            { text: 'Undo', onPress: () => void modify(task, true) },
                          ]);
                        } else {
                          void modify(task, false);
                        }
                      }}
                    />
                  </Panel>
                );
              })
            ) : (
              <Empty
                title="No activities scheduled for today"
                detail="Home activities will appear according to your therapist's weekly plan."
                icon="calendar"
              />
            )}

            {tasks.length > 0 ? (
              <Input
                label="Optional completion note"
                placeholder="How did the child respond to today's activity?"
                value={note}
                onChange={setNote}
                multiline
              />
            ) : null}
          </>
        ) : (
          <Empty
            title="No active home plan"
            detail="Your care team will author structured exercises and routines for your child."
            icon="activity"
          />
        )}
      </LoadState>
      <InlineError message={mutationError} />
    </>
  );
}

function ChildPlans({ id, parent }: { id: string; parent: boolean }) {
  const router = useRouter();
  const role = useAuth().state.user?.role;
  const home = useRemote(() => optional(() => data.care.homePlan(id)), [id]);
  const diet = useRemote(() => optional(() => data.care.dietPlan(id)), [id]);

  return (
    <>
      <SectionHeading>Home Therapy Plan</SectionHeading>
      <LoadState loading={home.loading} error={home.error} retry={() => void home.reload()}>
        {home.data ? (
          <>
            <ActivePlan plan={home.data} />
            {(home.data.dos ?? []).length > 0 && (
              <Panel>
                <Text style={styles.sectionTitle}>Recommended Activities</Text>
                {home.data.dos?.map((item, i) => (
                  <Text key={i} style={childStyles.bulletItem}>
                    • {item}
                  </Text>
                ))}
              </Panel>
            )}
            {(home.data.donts ?? []).length > 0 && (
              <Panel>
                <Text style={styles.sectionTitle}>Practices to Avoid</Text>
                {home.data.donts?.map((item, i) => (
                  <Text key={i} style={childStyles.bulletItem}>
                    • {item}
                  </Text>
                ))}
              </Panel>
            )}
          </>
        ) : (
          <Empty title="No home plan currently active" icon="activity" />
        )}
      </LoadState>

      <SectionHeading>Nutritional & Diet Plan</SectionHeading>
      {(role === 'dietician' || role === 'therapist') && (
        <View style={{ marginBottom: space.sm }}>
          <Action
            label="Author new diet plan"
            icon="plus"
            secondary
            onPress={() => router.push({ pathname: '/(app)/diet/new', params: { childId: id } })}
          />
        </View>
      )}
      {(role === 'therapist' || role === 'center_head') && (
        <View style={{ marginBottom: space.sm }}>
          <Action
            label="Request dietician review"
            icon="diet"
            secondary
            onPress={() => router.push({ pathname: '/(app)/diet/requests', params: { childId: id } })}
          />
        </View>
      )}

      <LoadState loading={diet.loading} error={diet.error} retry={() => void diet.reload()}>
        {diet.data ? (
          <Panel>
            <View style={childStyles.taskHeaderRow}>
              <Text style={childStyles.taskTitle}>{diet.data.title || 'Nutritional Care Plan'}</Text>
              <Tag tone={planCurrent(diet.data) ? 'teal' : 'amber'} size="compact">
                {planCurrent(diet.data) ? 'Active' : 'Inactive'}
              </Tag>
            </View>
            {diet.data.description ? (
              <Text style={childStyles.taskDescription}>{diet.data.description}</Text>
            ) : null}
            {(diet.data.meals ?? []).map((meal: Meal, index) => (
              <View key={meal.meal_id ?? meal.id ?? index}>
                <RecordRow
                  title={meal.name ?? meal.title ?? `Meal ${index + 1}`}
                  description={[meal.meal_time ?? meal.time_of_day, meal.description]
                    .filter(Boolean)
                    .join(' · ')}
                  icon="diet"
                />
              </View>
            ))}
          </Panel>
        ) : (
          <Empty title="No diet plan recorded" icon="diet" />
        )}
        {parent && diet.data && <DietMealCheckIn plan={diet.data} />}
      </LoadState>
    </>
  );
}

function ChildHistory({ id }: { id: string }) {
  const router = useRouter();
  const sessions = useRemote(() => data.sessions.list(id), [id]);

  return (
    <>
      <SectionHeading count={sessions.data?.length}>Appointment & Session History</SectionHeading>
      <LoadState loading={sessions.loading} error={sessions.error} retry={() => void sessions.reload()}>
        {sessions.data?.length ? (
          sessions.data.map((session: Session) => (
            <SessionCard
              key={session._id}
              session={session}
              onPress={() =>
                router.push({ pathname: '/(app)/session/[id]', params: { id: session._id } })
              }
            />
          ))
        ) : (
          <Empty title="No sessions recorded yet" icon="calendar" />
        )}
      </LoadState>
    </>
  );
}

function ClinicalList({ id, type }: { id: string; type: 'goals' | 'assessments' | 'alerts' }) {
  const role = useAuth().state.user?.role;
  const router = useRouter();
  const loader =
    type === 'goals'
      ? data.care.goals
      : type === 'assessments'
      ? data.care.assessment
      : data.care.alerts;
  const list = useRemote(() => loader(id), [id, type]);

  const [kind, setKind] = useState('care');
  const [severity, setSeverity] = useState('medium');
  const [description, setDescription] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function raise() {
    if (!description.trim()) {
      setError('Enter a description for the alert.');
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await data.care.raiseAlert(id, kind.trim() || 'care', severity, description.trim());
      setDescription('');
      await list.reload();
      Alert.alert('Alert Submitted', 'The clinical care team has been notified.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  const canRaise = role === 'parent' || role === 'therapist' || role === 'clinical_psychologist';

  const headingText =
    type === 'goals' ? 'Therapy Goals' : type === 'assessments' ? 'Clinical Assessments' : 'Alerts & Concerns';

  return (
    <>
      <SectionHeading count={list.data?.length}>{headingText}</SectionHeading>
      <LoadState loading={list.loading} error={list.error} retry={() => void list.reload()}>
        {list.data?.length ? (
          list.data.map((item, index) => (
            <Panel key={recordId(item) || String(index)}>
              <RecordRow
                title={String(
                  item.title || item.type || item.category || item.domain || 'Clinical Record'
                )}
                description={String(item.description || item.notes || item.status || '')}
                right={item.status ? String(item.status) : undefined}
                icon={type === 'assessments' ? 'file-text' : type === 'goals' ? 'check-circle' : 'alert-circle'}
                onPress={
                  type === 'assessments' && recordId(item)
                    ? () => router.push({ pathname: '/(app)/assessment/[id]', params: { id: recordId(item) } })
                    : undefined
                }
              />
            </Panel>
          ))
        ) : (
          <Empty title={`No ${type} recorded`} icon="info" />
        )}
      </LoadState>

      {type === 'alerts' && canRaise ? (
        <Panel style={{ marginTop: space.lg }}>
          <SectionHeading>Raise a Care Concern</SectionHeading>
          <Input
            label="Category"
            value={kind}
            onChange={setKind}
            placeholder="e.g. care, behaviour, sensory, medication"
          />

          <Text style={styles.fieldLabel}>Severity Level</Text>
          <View style={childStyles.severityRow}>
            {(['low', 'medium', 'high', 'critical'] as const).map((level) => {
              const active = severity === level;
              return (
                <Pressable
                  key={level}
                  onPress={() => setSeverity(level)}
                  accessibilityRole="button"
                  style={[
                    childStyles.severityChip,
                    active && childStyles.severityChipActive,
                  ]}
                >
                  <Text
                    style={[
                      childStyles.severityChipText,
                      active && childStyles.severityChipTextActive,
                    ]}
                  >
                    {level}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          <Input
            label="Description of concern"
            placeholder="Detail any observations or events..."
            value={description}
            onChange={setDescription}
            multiline
          />
          <InlineError message={error} />
          <Action
            label="Submit concern to care team"
            busy={busy}
            disabled={!description.trim()}
            icon="alert-circle"
            onPress={() =>
              Alert.alert('Submit Concern?', 'This will notify the child’s clinical team.', [
                { text: 'Cancel', style: 'cancel' },
                { text: 'Submit', onPress: () => void raise() },
              ])
            }
          />
        </Panel>
      ) : null}
    </>
  );
}

const tabs = ['Overview', 'Today', 'Sessions', 'Plans', 'Goals', 'Assessments', 'Alerts'] as const;
type Tab = (typeof tabs)[number];

export default function ChildDetail() {
  const params = useLocalSearchParams<{ id: string }>();
  const id = String(params.id ?? '');
  const router = useRouter();
  const role = useAuth().state.user?.role;
  const [selected, setSelected] = useState<Tab>('Overview');
  const child = useRemote<Child>(() => data.children.one(id), [id]);

  const visibleTabs = tabs.filter((tab) => role === 'parent' || tab !== 'Today');

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={child.loading}
          onRefresh={() => void child.reload()}
          tintColor={color.primary}
        />
      }
    >
      <AppHeader
        title={child.data?.name || 'Child Record'}
        subtitle="Centre-Authorized Clinical Profile"
        onBack={() => router.back()}
      />

      <LoadState loading={child.loading} error={child.error} retry={() => void child.reload()}>
        {child.data && (
          <>
            {/* Scrollable Tab Strip */}
            <ScrollView
              horizontal
              showsHorizontalScrollIndicator={false}
              contentContainerStyle={childStyles.tabStrip}
            >
              {visibleTabs.map((tab) => {
                const isActive = selected === tab;
                return (
                  <Pressable
                    key={tab}
                    accessibilityRole="tab"
                    accessibilityState={{ selected: isActive }}
                    onPress={() => setSelected(tab)}
                    style={[childStyles.tabPill, isActive && childStyles.tabPillActive]}
                  >
                    <Text
                      style={[
                        childStyles.tabPillText,
                        isActive && childStyles.tabPillTextActive,
                      ]}
                    >
                      {tab}
                    </Text>
                  </Pressable>
                );
              })}
            </ScrollView>

            {/* Tab Contents */}
            {selected === 'Overview' && (
              <>
                <Overview child={child.data} />
                <View style={childStyles.actionList}>
                  <Action
                    secondary
                    label="View 30-day progress report"
                    icon="activity"
                    onPress={() =>
                      router.push({ pathname: '/(app)/report/[id]', params: { id } })
                    }
                  />
                  {role === 'center_head' ? (
                    <Action
                      secondary
                      label="Open centre clinical report"
                      icon="file-text"
                      onPress={() =>
                        router.push({ pathname: '/(app)/admin-child/[id]', params: { id } })
                      }
                    />
                  ) : null}
                  <Action
                    secondary
                    label="View authorized clinical videos"
                    icon="video"
                    onPress={() =>
                      router.push({ pathname: '/(app)/videos', params: { childId: id } })
                    }
                  />
                  {role === 'center_head' ? (
                    <Action
                      secondary
                      label="Edit child intake"
                      icon="edit"
                      onPress={() =>
                        router.push({ pathname: '/(app)/child/new', params: { id } })
                      }
                    />
                  ) : null}
                </View>
              </>
            )}

            {selected === 'Today' && <ChildToday id={id} />}
            {selected === 'Sessions' && <ChildHistory id={id} />}
            {selected === 'Plans' && <ChildPlans id={id} parent={role === 'parent'} />}
            {selected === 'Goals' && <ClinicalList id={id} type="goals" />}
            {selected === 'Assessments' && (
              <>
                {role === 'therapist' ? (
                  <View style={{ marginBottom: space.md }}>
                    <Action
                      label="Start clinical assessment"
                      icon="plus"
                      onPress={() =>
                        router.push({ pathname: '/(app)/assessment/new', params: { childId: id } })
                      }
                    />
                  </View>
                ) : null}
                <ClinicalList id={id} type="assessments" />
              </>
            )}
            {selected === 'Alerts' && <ClinicalList id={id} type="alerts" />}
          </>
        )}
      </LoadState>
    </Screen>
  );
}

const childStyles = StyleSheet.create({
  overviewHero: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    paddingBottom: space.md,
    borderBottomWidth: 1,
    borderBottomColor: color.divider,
  },
  overviewAvatar: {
    width: 52,
    height: 52,
    borderRadius: round.full,
    backgroundColor: color.primaryPale,
    borderWidth: 1.5,
    borderColor: color.primaryBorder,
    justifyContent: 'center',
    alignItems: 'center',
  },
  overviewAvatarText: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.primary,
  },
  overviewName: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
    marginBottom: 4,
  },
  tabStrip: {
    flexDirection: 'row',
    gap: space.xs,
    paddingVertical: space.sm,
    marginBottom: space.md,
  },
  tabPill: {
    paddingHorizontal: 14,
    paddingVertical: 8,
    borderRadius: round.full,
    backgroundColor: color.bgSubtle,
    borderWidth: 1,
    borderColor: color.divider,
  },
  tabPillActive: {
    backgroundColor: color.primary,
    borderColor: color.primary,
  },
  tabPillText: {
    color: color.inkSecondary,
    fontSize: typography.size.small,
    fontWeight: typography.weight.semibold,
  },
  tabPillTextActive: {
    color: color.inkInverse,
    fontWeight: typography.weight.bold,
  },
  taskDonePanel: {
    borderColor: color.tealBorder,
    backgroundColor: color.tealPale,
  },
  taskHeaderRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.sm,
    marginBottom: space.xs,
  },
  taskTitle: {
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
    color: color.ink,
    flex: 1,
  },
  taskDescription: {
    fontSize: typography.size.body,
    color: color.inkSecondary,
    lineHeight: 20,
    marginBottom: space.md,
  },
  bulletItem: {
    fontSize: typography.size.body,
    color: color.inkSecondary,
    lineHeight: 22,
    marginVertical: 2,
  },
  actionList: {
    gap: space.sm,
    marginTop: space.md,
  },
  severityRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginBottom: space.md,
  },
  severityChip: {
    paddingHorizontal: 14,
    paddingVertical: 8,
    borderRadius: round.md,
    backgroundColor: color.bgSubtle,
    borderWidth: 1,
    borderColor: color.border,
  },
  severityChipActive: {
    backgroundColor: color.primaryPale,
    borderColor: color.primary,
  },
  severityChipText: {
    color: color.ink,
    fontSize: typography.size.small,
    fontWeight: typography.weight.medium,
    textTransform: 'capitalize',
  },
  severityChipTextActive: {
    color: color.primary,
    fontWeight: typography.weight.bold,
  },
});
