import React, { useMemo, useState } from 'react';
import {
  Alert,
  Pressable,
  RefreshControl,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { data } from '../../src/data/repositories';
import { useRemote } from '../../src/hooks/useRemote';
import type { CalendarContext, Child, Session, User } from '../../src/data/domain';
import { personName, sessionCentreDate } from '../../src/data/domain';
import {
  Action,
  AppHeader,
  Empty,
  Heading,
  InlineError,
  Labeled,
  LoadState,
  NoticeBanner,
  Panel,
  RecordRow,
  Screen,
  SectionHeading,
  Tag,
} from '../../src/components/Ui';
import { Icon } from '../../src/components/Icons';
import { color, round, shadow, space, typography } from '../../src/theme/tokens';
import { GoogleCalendarCard } from '../../src/components/GoogleCalendarCard';
import { useSafeBack } from '../../src/navigation/back';

const WEEKDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'] as const;

function pad(n: number): string {
  return n < 10 ? `0${n}` : String(n);
}

function formatDateKey(d: Date): string {
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

function parseDateKey(key: string): Date {
  const parts = key.split('-').map(Number);
  const y = parts[0] ?? 2026;
  const m = parts[1] ?? 1;
  const d = parts[2] ?? 1;
  return new Date(y, m - 1, d);
}

function addDays(d: Date, days: number): Date {
  const result = new Date(d);
  result.setDate(result.getDate() + days);
  return result;
}

function startOfWeek(d: Date): Date {
  const result = new Date(d);
  const day = result.getDay();
  result.setDate(result.getDate() - day);
  return result;
}

export default function AppointmentCalendar() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const role = state.user?.role;
  const isParent = role === 'parent';
  const isCenterHead = role === 'center_head';

  const [activeTab, setActiveTab] = useState<'day' | 'week' | 'sync'>('day');
  const [selectedDate, setSelectedDate] = useState<string>(() => formatDateKey(new Date()));
  const [filterTherapistId, setFilterTherapistId] = useState<string>('');
  const [filterChildId, setFilterChildId] = useState<string>('');
  const [filterStatus, setFilterStatus] = useState<string>('all');
  const [filterMode, setFilterMode] = useState<string>('all');

  // Load calendar context (centre timezone, authority)
  const context = useRemote<CalendarContext>(() => data.sessions.calendarContext(), []);

  // Compute the 7-day strip anchor (Sunday of the current week of selectedDate)
  const currentDate = useMemo(() => parseDateKey(selectedDate), [selectedDate]);
  const weekStart = useMemo(() => startOfWeek(currentDate), [currentDate]);

  const weekDays = useMemo(() => {
    return Array.from({ length: 7 }, (_, i) => {
      const d = addDays(weekStart, i);
      const key = formatDateKey(d);
      return {
        key,
        date: d,
        dayName: WEEKDAYS[d.getDay()],
        dayNum: d.getDate(),
        month: d.toLocaleString('default', { month: 'short' }),
        isToday: key === formatDateKey(new Date()),
        isSelected: key === selectedDate,
      };
    });
  }, [weekStart, selectedDate]);

  // Determine query range based on active tab
  const { queryFrom, queryTo } = useMemo(() => {
    if (activeTab === 'week') {
      const from = formatDateKey(weekStart);
      const to = formatDateKey(addDays(weekStart, 6));
      return { queryFrom: from, queryTo: to };
    }
    // Day view loads 7 days around selected date to display badges accurately
    const from = formatDateKey(weekStart);
    const to = formatDateKey(addDays(weekStart, 6));
    return { queryFrom: from, queryTo: to };
  }, [activeTab, weekStart]);

  // Load appointments
  const calendarSessions = useRemote<Session[]>(
    () =>
      data.sessions.calendar({
        from_date: queryFrom,
        to_date: queryTo,
        child_id: filterChildId || undefined,
        therapist_id: filterTherapistId || undefined,
        status: filterStatus !== 'all' ? filterStatus : undefined,
        mode: filterMode !== 'all' ? filterMode : undefined,
      }),
    [queryFrom, queryTo, filterChildId, filterTherapistId, filterStatus, filterMode]
  );

  // Load filter options (children and therapists)
  const children = useRemote<Child[]>(() => data.children.list(), []);
  const therapists = useRemote<User[]>(() => data.users.staff('therapist'), []);

  // Group sessions by date
  const sessionsByDate = useMemo(() => {
    const map = new Map<string, Session[]>();
    for (const session of calendarSessions.data ?? []) {
      const rawDate = session.center_scheduled_at || session.scheduled_at || session.date || '';
      const dateKey = rawDate.slice(0, 10);
      if (dateKey) {
        const list = map.get(dateKey) ?? [];
        list.push(session);
        map.set(dateKey, list);
      }
    }
    return map;
  }, [calendarSessions.data]);

  // Sessions to display for Day view
  const daySessions = useMemo(() => {
    return sessionsByDate.get(selectedDate) ?? [];
  }, [sessionsByDate, selectedDate]);

  // Date navigation handlers
  const handlePrevDay = () => {
    const prev = addDays(parseDateKey(selectedDate), -1);
    setSelectedDate(formatDateKey(prev));
  };

  const handleNextDay = () => {
    const next = addDays(parseDateKey(selectedDate), 1);
    setSelectedDate(formatDateKey(next));
  };

  const handlePrevWeek = () => {
    const prev = addDays(parseDateKey(selectedDate), -7);
    setSelectedDate(formatDateKey(prev));
  };

  const handleNextWeek = () => {
    const next = addDays(parseDateKey(selectedDate), 7);
    setSelectedDate(formatDateKey(next));
  };

  const handleToday = () => {
    setSelectedDate(formatDateKey(new Date()));
  };

  const timezoneLabel = context.data?.timezone || 'Centre Time';

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={calendarSessions.loading}
          onRefresh={() => void calendarSessions.reload()}
          tintColor={color.primary}
        />
      }
    >
      <AppHeader
        title="Appointment Calendar"
        subtitle={`Clinical Schedule · ${timezoneLabel}`}
        onBack={goBack}
      />

      {/* View Switcher Bar */}
      <View style={calStyles.tabBar}>
        <Pressable
          accessibilityRole="tab"
          accessibilityState={{ selected: activeTab === 'day' }}
          onPress={() => setActiveTab('day')}
          style={[calStyles.tabButton, activeTab === 'day' && calStyles.tabButtonActive]}
        >
          <Icon name="calendar" size={16} color={activeTab === 'day' ? color.primary : color.inkSubtle} />
          <Text style={[calStyles.tabText, activeTab === 'day' && calStyles.tabTextActive]}>
            Day Agenda
          </Text>
        </Pressable>

        <Pressable
          accessibilityRole="tab"
          accessibilityState={{ selected: activeTab === 'week' }}
          onPress={() => setActiveTab('week')}
          style={[calStyles.tabButton, activeTab === 'week' && calStyles.tabButtonActive]}
        >
          <Icon name="clock" size={16} color={activeTab === 'week' ? color.primary : color.inkSubtle} />
          <Text style={[calStyles.tabText, activeTab === 'week' && calStyles.tabTextActive]}>
            7-Day Agenda
          </Text>
        </Pressable>

        <Pressable
          accessibilityRole="tab"
          accessibilityState={{ selected: activeTab === 'sync' }}
          onPress={() => setActiveTab('sync')}
          style={[calStyles.tabButton, activeTab === 'sync' && calStyles.tabButtonActive]}
        >
          <Icon name="refresh" size={16} color={activeTab === 'sync' ? color.primary : color.inkSubtle} />
          <Text style={[calStyles.tabText, activeTab === 'sync' && calStyles.tabTextActive]}>
            Google Sync
          </Text>
        </Pressable>
      </View>

      {/* Render Google Calendar Sync Tab */}
      {activeTab === 'sync' ? (
        <View style={{ marginTop: space.sm }}>
          <GoogleCalendarCard />
        </View>
      ) : (
        <>
          {/* Calendar Navigation & 7-Day Strip */}
          <Panel style={calStyles.navPanel}>
            <View style={calStyles.navHeader}>
              <View>
                <Text style={calStyles.monthTitle}>
                  {currentDate.toLocaleString('default', { month: 'long', year: 'numeric' })}
                </Text>
                <Text style={calStyles.timezoneNote}>Timezone: {timezoneLabel}</Text>
              </View>

              <View style={calStyles.navControls}>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="Jump to today"
                  onPress={handleToday}
                  style={calStyles.todayBtn}
                >
                  <Text style={calStyles.todayBtnText}>Today</Text>
                </Pressable>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel={activeTab === 'week' ? 'Previous week' : 'Previous day'}
                  onPress={activeTab === 'week' ? handlePrevWeek : handlePrevDay}
                  style={calStyles.navArrow}
                >
                  <Icon name="chevron-left" size={18} color={color.ink} />
                </Pressable>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel={activeTab === 'week' ? 'Next week' : 'Next day'}
                  onPress={activeTab === 'week' ? handleNextWeek : handleNextDay}
                  style={calStyles.navArrow}
                >
                  <Icon name="chevron-right" size={18} color={color.ink} />
                </Pressable>
              </View>
            </View>

            {/* Horizontal 7-Day Strip */}
            <View style={calStyles.weekStrip}>
              {weekDays.map((d) => {
                const count = (sessionsByDate.get(d.key) ?? []).length;
                return (
                  <Pressable
                    key={d.key}
                    accessibilityRole="button"
                    accessibilityLabel={`${d.dayName} ${d.dayNum}`}
                    onPress={() => setSelectedDate(d.key)}
                    style={[
                      calStyles.dayCol,
                      d.isSelected && calStyles.dayColSelected,
                      d.isToday && !d.isSelected && calStyles.dayColToday,
                    ]}
                  >
                    <Text
                      style={[
                        calStyles.dayColName,
                        d.isSelected && calStyles.dayColNameSelected,
                      ]}
                    >
                      {d.dayName}
                    </Text>
                    <Text
                      style={[
                        calStyles.dayColNum,
                        d.isSelected && calStyles.dayColNumSelected,
                      ]}
                    >
                      {d.dayNum}
                    </Text>
                    {count > 0 ? (
                      <View
                        style={[
                          calStyles.countDot,
                          d.isSelected && calStyles.countDotSelected,
                        ]}
                      >
                        <Text style={calStyles.countDotText}>{count}</Text>
                      </View>
                    ) : (
                      <View style={{ height: 16 }} />
                    )}
                  </Pressable>
                );
              })}
            </View>
          </Panel>

          {/* Filter Bar (Scrollable chips) */}
          <ScrollView
            horizontal
            showsHorizontalScrollIndicator={false}
            contentContainerStyle={calStyles.filterRow}
          >
            {/* Status Filter */}
            <View style={calStyles.filterGroup}>
              {(['all', 'scheduled', 'completed', 'cancelled'] as const).map((st) => (
                <Pressable
                  key={st}
                  accessibilityRole="button"
                  onPress={() => setFilterStatus(st)}
                  style={[
                    calStyles.filterChip,
                    filterStatus === st && calStyles.filterChipActive,
                  ]}
                >
                  <Text
                    style={[
                      calStyles.filterChipText,
                      filterStatus === st && calStyles.filterChipTextActive,
                    ]}
                  >
                    {st === 'all' ? 'All Status' : st.charAt(0).toUpperCase() + st.slice(1)}
                  </Text>
                </Pressable>
              ))}
            </View>

            {/* Mode Filter */}
            <View style={calStyles.filterGroup}>
              {(['all', 'online', 'offline'] as const).map((m) => (
                <Pressable
                  key={m}
                  accessibilityRole="button"
                  onPress={() => setFilterMode(m)}
                  style={[
                    calStyles.filterChip,
                    filterMode === m && calStyles.filterChipActive,
                  ]}
                >
                  <Text
                    style={[
                      calStyles.filterChipText,
                      filterMode === m && calStyles.filterChipTextActive,
                    ]}
                  >
                    {m === 'all' ? 'All Modes' : m === 'online' ? 'Online (Meet)' : 'In-Centre'}
                  </Text>
                </Pressable>
              ))}
            </View>

            {/* Child Filter (if centre head / therapist) */}
            {!isParent && (children.data ?? []).length > 0 && (
              <View style={calStyles.filterGroup}>
                <Pressable
                  accessibilityRole="button"
                  onPress={() => setFilterChildId('')}
                  style={[
                    calStyles.filterChip,
                    !filterChildId && calStyles.filterChipActive,
                  ]}
                >
                  <Text
                    style={[
                      calStyles.filterChipText,
                      !filterChildId && calStyles.filterChipTextActive,
                    ]}
                  >
                    All Children
                  </Text>
                </Pressable>
                {(children.data ?? []).slice(0, 5).map((c) => (
                  <Pressable
                    key={c._id}
                    accessibilityRole="button"
                    onPress={() => setFilterChildId(c._id)}
                    style={[
                      calStyles.filterChip,
                      filterChildId === c._id && calStyles.filterChipActive,
                    ]}
                  >
                    <Text
                      style={[
                        calStyles.filterChipText,
                        filterChildId === c._id && calStyles.filterChipTextActive,
                      ]}
                    >
                      {c.name}
                    </Text>
                  </Pressable>
                ))}
              </View>
            )}
          </ScrollView>

          {/* Action Header with Appointment Creation */}
          <View style={calStyles.scheduleHeader}>
            <SectionHeading count={activeTab === 'day' ? daySessions.length : calendarSessions.data?.length}>
              {activeTab === 'day'
                ? `Appointments for ${selectedDate}`
                : `Week of ${formatDateKey(weekStart)} – ${formatDateKey(addDays(weekStart, 6))}`}
            </SectionHeading>

            {!isParent && (
              <Action
                label="Book Appointment"
                icon="plus"
                compact
                onPress={() =>
                  router.push({
                    pathname: '/(app)/session/new',
                    params: { date: selectedDate },
                  })
                }
              />
            )}
          </View>

          {/* Appointment List / Agenda Views */}
          <LoadState
            loading={calendarSessions.loading}
            error={calendarSessions.error}
            retry={() => void calendarSessions.reload()}
          >
            {activeTab === 'day' ? (
              daySessions.length > 0 ? (
                daySessions.map((s) => (
                  <AppointmentCard
                    key={s._id}
                    session={s}
                    onOpen={() =>
                      router.push({
                        pathname: '/(app)/session/[id]',
                        params: { id: s._id },
                      })
                    }
                  />
                ))
              ) : (
                <Empty
                  title="No appointments scheduled"
                  detail={`No clinical appointments found for ${selectedDate}. Tap "+ Book Appointment" to schedule.`}
                  actionLabel={!isParent ? 'Schedule an Appointment' : undefined}
                  onAction={
                    !isParent
                      ? () =>
                          router.push({
                            pathname: '/(app)/session/new',
                            params: { date: selectedDate },
                          })
                      : undefined
                  }
                />
              )
            ) : (
              /* Seven-day Agenda View */
              weekDays.map((d) => {
                const dayItems = sessionsByDate.get(d.key) ?? [];
                return (
                  <View key={d.key} style={calStyles.weekDaySection}>
                    <View style={calStyles.weekDayHeader}>
                      <Text style={calStyles.weekDayTitle}>
                        {d.dayName}, {d.month} {d.dayNum}
                      </Text>
                      {d.isToday && <Tag tone="blue" size="compact">Today</Tag>}
                    </View>

                    {dayItems.length > 0 ? (
                      dayItems.map((s) => (
                        <AppointmentCard
                          key={s._id}
                          session={s}
                          onOpen={() =>
                            router.push({
                              pathname: '/(app)/session/[id]',
                              params: { id: s._id },
                            })
                          }
                        />
                      ))
                    ) : (
                      <View style={calStyles.emptyDayRow}>
                        <Text style={calStyles.emptyDayText}>No sessions scheduled</Text>
                      </View>
                    )}
                  </View>
                );
              })
            )}
          </LoadState>
        </>
      )}
    </Screen>
  );
}

function AppointmentCard({
  session,
  onOpen,
}: {
  session: Session;
  onOpen: () => void;
}) {
  const child = personName(session.child_id);
  const therapist = personName(session.therapist_id);
  const status = session.status || 'scheduled';
  const isOnline = session.mode === 'online';

  let statusTone: 'teal' | 'amber' | 'red' | 'blue' = 'blue';
  if (status === 'completed') statusTone = 'teal';
  else if (status === 'cancelled') statusTone = 'red';
  else if (status === 'no_show') statusTone = 'amber';

  return (
    <Panel style={calStyles.appointmentCard}>
      <Pressable onPress={onOpen} style={calStyles.appointmentPressable}>
        <View style={calStyles.cardTop}>
          <View style={calStyles.timeBlock}>
            <Text style={calStyles.timeText}>
              {session.start_time || session.date || sessionCentreDate(session).slice(0, 16)}
            </Text>
            {session.duration_min ? (
              <Text style={calStyles.durationText}>{session.duration_min} mins</Text>
            ) : null}
          </View>

          <View style={calStyles.badgeGroup}>
            <Tag tone={isOnline ? 'blue' : 'neutral'} size="compact">
              {isOnline ? 'Online (Meet)' : 'In-Centre'}
            </Tag>
            <Tag tone={statusTone} size="compact">
              {status.replace(/_/g, ' ')}
            </Tag>
          </View>
        </View>

        <View style={calStyles.cardBody}>
          <Text style={calStyles.childName}>{child || 'Assigned Child'}</Text>
          <Text style={calStyles.metaText}>
            {session.type || session.therapy_type || 'Therapy Session'}
            {therapist ? ` · Clinician: ${therapist}` : ''}
          </Text>
        </View>

        {session.hasPendingAttendance && (
          <View style={calStyles.attendanceNotice}>
            <Icon name="clock" size={14} color={color.warning} />
            <Text style={calStyles.attendanceNoticeText}>
              Attendance check-in pending confirmation
            </Text>
          </View>
        )}
      </Pressable>
    </Panel>
  );
}

const calStyles = StyleSheet.create({
  tabBar: {
    flexDirection: 'row',
    backgroundColor: color.bgSubtle,
    borderRadius: round.md,
    padding: 3,
    marginBottom: space.sm,
  },
  tabButton: {
    flex: 1,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: space.xs,
    paddingVertical: 10,
    borderRadius: round.sm,
  },
  tabButtonActive: {
    backgroundColor: color.surface,
    ...shadow.sm,
  },
  tabText: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.medium,
    color: color.inkSubtle,
  },
  tabTextActive: {
    color: color.primary,
    fontWeight: typography.weight.bold,
  },
  navPanel: {
    padding: space.sm,
    gap: space.sm,
    marginBottom: space.sm,
  },
  navHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  monthTitle: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  timezoneNote: {
    fontSize: typography.size.small,
    color: color.inkSubtle,
    marginTop: 2,
  },
  navControls: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  todayBtn: {
    backgroundColor: color.primaryPale,
    paddingHorizontal: 10,
    paddingVertical: 5,
    borderRadius: round.sm,
    marginRight: 4,
  },
  todayBtnText: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
    color: color.primary,
  },
  navArrow: {
    width: 32,
    height: 32,
    borderRadius: round.sm,
    backgroundColor: color.bgSubtle,
    alignItems: 'center',
    justifyContent: 'center',
  },
  weekStrip: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    gap: 4,
  },
  dayCol: {
    flex: 1,
    alignItems: 'center',
    paddingVertical: 8,
    borderRadius: round.md,
    backgroundColor: color.bgSubtle,
  },
  dayColSelected: {
    backgroundColor: color.primary,
  },
  dayColToday: {
    borderWidth: 1.5,
    borderColor: color.primary,
  },
  dayColName: {
    fontSize: typography.size.small,
    color: color.inkSubtle,
    fontWeight: typography.weight.medium,
  },
  dayColNameSelected: {
    color: '#FFFFFF',
    fontWeight: typography.weight.bold,
  },
  dayColNum: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
    marginVertical: 4,
  },
  dayColNumSelected: {
    color: '#FFFFFF',
  },
  countDot: {
    width: 18,
    height: 18,
    borderRadius: round.full,
    backgroundColor: color.primaryPale,
    alignItems: 'center',
    justifyContent: 'center',
  },
  countDotSelected: {
    backgroundColor: 'rgba(255, 255, 255, 0.3)',
  },
  countDotText: {
    fontSize: 10,
    fontWeight: typography.weight.bold,
    color: color.primary,
  },
  filterRow: {
    flexDirection: 'row',
    gap: space.sm,
    paddingVertical: space.xs,
    marginBottom: space.sm,
  },
  filterGroup: {
    flexDirection: 'row',
    gap: space.xs,
  },
  filterChip: {
    paddingHorizontal: 12,
    paddingVertical: 6,
    borderRadius: round.full,
    backgroundColor: color.bgSubtle,
    borderWidth: 1,
    borderColor: color.divider,
  },
  filterChipActive: {
    backgroundColor: color.primaryPale,
    borderColor: color.primaryBorder,
  },
  filterChipText: {
    fontSize: typography.size.small,
    color: color.inkSubtle,
  },
  filterChipTextActive: {
    color: color.primary,
    fontWeight: typography.weight.bold,
  },
  scheduleHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: space.xs,
  },
  appointmentCard: {
    marginBottom: space.xs,
    padding: space.sm,
  },
  appointmentPressable: {
    gap: space.xs,
  },
  cardTop: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  timeBlock: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  timeText: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  durationText: {
    fontSize: typography.size.small,
    color: color.inkSubtle,
  },
  badgeGroup: {
    flexDirection: 'row',
    gap: space.xs,
  },
  cardBody: {
    marginTop: 2,
  },
  childName: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  metaText: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    marginTop: 2,
  },
  attendanceNotice: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    marginTop: space.xs,
    paddingTop: space.xs,
    borderTopWidth: 1,
    borderTopColor: color.divider,
  },
  attendanceNoticeText: {
    fontSize: typography.size.small,
    color: color.warning,
    fontWeight: typography.weight.medium,
  },
  weekDaySection: {
    marginBottom: space.sm,
  },
  weekDayHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingVertical: space.xs,
    marginBottom: 4,
  },
  weekDayTitle: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
    color: color.inkMuted,
    textTransform: 'uppercase',
  },
  emptyDayRow: {
    padding: space.sm,
    backgroundColor: color.bgSubtle,
    borderRadius: round.sm,
  },
  emptyDayText: {
    fontSize: typography.size.small,
    color: color.inkSubtle,
    fontStyle: 'italic',
  },
});
