import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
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
import { personName, recordId } from '../../src/data/domain';
import {
  Button,
  Card,
  EmptyState,
  LoadState,
  PageHeader,
  Screen,
  SectionHeader,
  SelectField,
  StatusBadge,
  Tag,
} from '../../src/components/Ui';
import { Icon } from '../../src/components/Icons';
import { formatSessionWallClock } from '../../src/components/dashboards/helpers';
import { GoogleCalendarCard } from '../../src/components/GoogleCalendarCard';
import {
  buildWeekDaysStrip,
  extractCentreDateKey,
  formatDateKeyHeader,
  formatMonthYearFromKey,
  getClinicalWorkflowCapabilities,
  isValidIsoDateKey,
  shiftDateKey,
  sortSessionsChronological,
} from '../../src/components/clinical/workflowSpecs';
import { borders, colors, radius, shadow, space, typography, typographyStyles } from '../../src/theme/tokens';
import { useSafeBack } from '../../src/navigation/back';

export default function AppointmentCalendar() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const role = state.user?.role ?? '';
  const caps = getClinicalWorkflowCapabilities(role);
  const isParent = role === 'parent';

  const context = useRemote<CalendarContext>(() => data.sessions.calendarContext(), [recordId(state.user)]);
  const serverTodayKey = useMemo(() => {
    const raw = context.data?.center_now?.slice(0, 10) ?? '';
    return isValidIsoDateKey(raw) ? raw : new Date().toISOString().slice(0, 10);
  }, [context.data?.center_now]);

  const [activeTab, setActiveTab] = useState<'day' | 'week' | 'sync'>('day');
  const [selectedDate, setSelectedDate] = useState<string>(() => new Date().toISOString().slice(0, 10));
  const userPickedDateRef = useRef(false);

  // Align selectedDate to server centre today once context arrives (unless user already navigated)
  useEffect(() => {
    const serverKey = context.data?.center_now?.slice(0, 10) ?? '';
    if (!userPickedDateRef.current && isValidIsoDateKey(serverKey)) {
      setSelectedDate(serverKey);
    }
  }, [context.data?.center_now]);

  // Ensure Google Sync tab cannot linger active if role lacks permission
  useEffect(() => {
    if (activeTab === 'sync' && !caps.canViewWorkspaceGoogleSync) {
      setActiveTab('day');
    }
  }, [activeTab, caps.canViewWorkspaceGoogleSync]);

  const [filterTherapistId, setFilterTherapistId] = useState<string>('all');
  const [filterChildId, setFilterChildId] = useState<string>('all');
  const [filterStatus, setFilterStatus] = useState<string>('all');
  const [filterMode, setFilterMode] = useState<string>('all');

  const weekDays = useMemo(
    () => buildWeekDaysStrip(selectedDate, serverTodayKey),
    [selectedDate, serverTodayKey]
  );

  const queryFrom = weekDays[0]?.key ?? selectedDate;
  const queryTo = weekDays[6]?.key ?? selectedDate;

  const calendarSessions = useRemote<Session[]>(
    () =>
      data.sessions.calendar({
        from_date: queryFrom,
        to_date: queryTo,
        child_id: filterChildId !== 'all' ? filterChildId : undefined,
        therapist_id: filterTherapistId !== 'all' ? filterTherapistId : undefined,
        status: filterStatus !== 'all' ? filterStatus : undefined,
        mode: filterMode !== 'all' ? filterMode : undefined,
      }),
    [queryFrom, queryTo, filterChildId, filterTherapistId, filterStatus, filterMode, recordId(state.user)]
  );

  const children = useRemote<Child[]>(() => data.children.list(), [recordId(state.user)]);
  // Only centre heads can query GET /users/staff without receiving 403
  const therapists = useRemote<User[]>(
    () => (caps.canViewWorkspaceGoogleSync ? data.users.staff('therapist') : Promise.resolve([])),
    [caps.canViewWorkspaceGoogleSync, recordId(state.user)]
  );

  const sessionsByDate = useMemo(() => {
    const map = new Map<string, Session[]>();
    for (const session of calendarSessions.data ?? []) {
      const dateKey = extractCentreDateKey(session);
      if (dateKey) {
        const list = map.get(dateKey) ?? [];
        list.push(session);
        map.set(dateKey, list);
      }
    }
    for (const [k, list] of map.entries()) {
      map.set(k, sortSessionsChronological(list));
    }
    return map;
  }, [calendarSessions.data]);

  const daySessions = useMemo(
    () => sessionsByDate.get(selectedDate) ?? [],
    [sessionsByDate, selectedDate]
  );

  const selectDate = (nextKey: string) => {
    userPickedDateRef.current = true;
    setSelectedDate(nextKey);
  };

  const handleToday = () => {
    userPickedDateRef.current = true;
    setSelectedDate(serverTodayKey);
  };

  const timezoneLabel = context.data?.timezone || 'Centre Time';

  const childFilterOptions = useMemo(
    () => [
      { value: 'all', label: 'All Children' },
      ...(children.data ?? []).map((c) => ({
        value: recordId(c),
        label: c.name,
      })),
    ],
    [children.data]
  );

  const therapistFilterOptions = useMemo(
    () => [
      { value: 'all', label: 'All Clinicians' },
      ...(therapists.data ?? []).map((t) => ({
        value: recordId(t),
        label: t.name,
      })),
    ],
    [therapists.data]
  );

  const hasActiveFilters =
    filterStatus !== 'all' ||
    filterMode !== 'all' ||
    filterChildId !== 'all' ||
    filterTherapistId !== 'all';

  const openBookSession = (dateKey: string) => {
    router.push({
      pathname: '/(app)/session/new',
      params: {
        date: dateKey,
        ...(filterChildId !== 'all' ? { childId: filterChildId } : {}),
      },
    });
  };

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={calendarSessions.loading}
          onRefresh={() => void Promise.allSettled([calendarSessions.reload(), context.reload()])}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <PageHeader
        eyebrow="Schedule"
        title="Appointment Calendar"
        subtitle={`Centre Clock · ${timezoneLabel}`}
        onBack={goBack}
        rightAction={
          caps.canScheduleSession ? (
            <Button
              label="Book"
              variant="primary"
              size="small"
              leadingIcon="plus"
              fullWidth={false}
              onPress={() => openBookSession(selectedDate)}
            />
          ) : undefined
        }
      />

      {/* Segmented View Switcher */}
      <View style={calStyles.tabBar}>
        <Pressable
          accessibilityRole="tab"
          accessibilityState={{ selected: activeTab === 'day' }}
          onPress={() => setActiveTab('day')}
          style={[calStyles.tabButton, activeTab === 'day' && calStyles.tabButtonActive]}
        >
          <Icon name="calendar" size={16} color={activeTab === 'day' ? colors.primary : colors.textSecondary} />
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
          <Icon name="clock" size={16} color={activeTab === 'week' ? colors.primary : colors.textSecondary} />
          <Text style={[calStyles.tabText, activeTab === 'week' && calStyles.tabTextActive]}>
            7-Day Agenda
          </Text>
        </Pressable>

        {caps.canViewWorkspaceGoogleSync ? (
          <Pressable
            accessibilityRole="tab"
            accessibilityState={{ selected: activeTab === 'sync' }}
            onPress={() => setActiveTab('sync')}
            style={[calStyles.tabButton, activeTab === 'sync' && calStyles.tabButtonActive]}
          >
            <Icon name="refresh" size={16} color={activeTab === 'sync' ? colors.primary : colors.textSecondary} />
            <Text style={[calStyles.tabText, activeTab === 'sync' && calStyles.tabTextActive]}>
              Google Sync
            </Text>
          </Pressable>
        ) : null}
      </View>

      {activeTab === 'sync' && caps.canViewWorkspaceGoogleSync ? (
        <View style={{ marginTop: space.sm }}>
          <GoogleCalendarCard />
        </View>
      ) : (
        <>
          {/* Week Strip & Navigation Card */}
          <Card variant="standard" style={calStyles.navPanel}>
            <View style={calStyles.navHeader}>
              <View style={{ flex: 1 }}>
                <Text style={calStyles.monthTitle}>{formatMonthYearFromKey(selectedDate)}</Text>
                <Text style={calStyles.timezoneNote}>
                  Selected: {formatDateKeyHeader(selectedDate)} · {timezoneLabel}
                </Text>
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
                  onPress={() => selectDate(shiftDateKey(selectedDate, activeTab === 'week' ? -7 : -1))}
                  style={calStyles.navArrow}
                >
                  <Icon name="chevron-left" size={18} color={colors.textPrimary} />
                </Pressable>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel={activeTab === 'week' ? 'Next week' : 'Next day'}
                  onPress={() => selectDate(shiftDateKey(selectedDate, activeTab === 'week' ? 7 : 1))}
                  style={calStyles.navArrow}
                >
                  <Icon name="chevron-right" size={18} color={colors.textPrimary} />
                </Pressable>
              </View>
            </View>

            <View style={calStyles.weekStrip}>
              {weekDays.map((d) => {
                const count = (sessionsByDate.get(d.key) ?? []).length;
                return (
                  <Pressable
                    key={d.key}
                    accessibilityRole="button"
                    accessibilityState={{ selected: d.isSelected }}
                    accessibilityLabel={`${d.dayName} ${d.monthLabel} ${d.dayNum}, ${count} sessions`}
                    onPress={() => selectDate(d.key)}
                    style={[
                      calStyles.dayCol,
                      d.isSelected && calStyles.dayColSelected,
                      d.isToday && !d.isSelected && calStyles.dayColToday,
                    ]}
                  >
                    <Text style={[calStyles.dayColName, d.isSelected && calStyles.dayColNameSelected]}>
                      {d.dayName}
                    </Text>
                    <Text style={[calStyles.dayColNum, d.isSelected && calStyles.dayColNumSelected]}>
                      {d.dayNum}
                    </Text>
                    {count > 0 ? (
                      <View style={[calStyles.countDot, d.isSelected && calStyles.countDotSelected]}>
                        <Text
                          style={[
                            calStyles.countDotText,
                            d.isSelected && calStyles.countDotTextSelected,
                          ]}
                        >
                          {count}
                        </Text>
                      </View>
                    ) : (
                      <View style={{ height: 18 }} />
                    )}
                  </Pressable>
                );
              })}
            </View>
          </Card>

          {/* Status & Delivery Mode Chips */}
          <ScrollView
            horizontal
            showsHorizontalScrollIndicator={false}
            contentContainerStyle={calStyles.filterRow}
          >
            {(
              [
                { id: 'all', label: 'All Status' },
                { id: 'scheduled', label: 'Scheduled' },
                { id: 'completed', label: 'Completed' },
                { id: 'no_show', label: 'No-Show' },
                { id: 'cancelled', label: 'Cancelled' },
              ] as const
            ).map((st) => {
              const active = filterStatus === st.id;
              return (
                <Pressable
                  key={st.id}
                  accessibilityRole="button"
                  accessibilityState={{ selected: active }}
                  onPress={() => setFilterStatus(st.id)}
                  style={[calStyles.filterChip, active && calStyles.filterChipActive]}
                >
                  <Text style={[calStyles.filterChipText, active && calStyles.filterChipTextActive]}>
                    {st.label}
                  </Text>
                </Pressable>
              );
            })}

            {(
              [
                { id: 'all', label: 'All Formats' },
                { id: 'online', label: 'Online (Meet)' },
                { id: 'offline', label: 'In-Centre' },
              ] as const
            ).map((m) => {
              const active = filterMode === m.id;
              return (
                <Pressable
                  key={m.id}
                  accessibilityRole="button"
                  accessibilityState={{ selected: active }}
                  onPress={() => setFilterMode(m.id)}
                  style={[calStyles.filterChip, active && calStyles.filterChipActive]}
                >
                  <Text style={[calStyles.filterChipText, active && calStyles.filterChipTextActive]}>
                    {m.label}
                  </Text>
                </Pressable>
              );
            })}
          </ScrollView>

          {/* Child & Clinician Filter Pickers */}
          {!isParent && (childFilterOptions.length > 2 || therapistFilterOptions.length > 2) ? (
            <View style={calStyles.selectFiltersRow}>
              {childFilterOptions.length > 2 ? (
                <View style={calStyles.selectFilterCol}>
                  <SelectField
                    label="Child"
                    value={filterChildId}
                    options={childFilterOptions}
                    onSelect={(val) => setFilterChildId(val)}
                    leadingIcon="users"
                  />
                </View>
              ) : null}
              {caps.canViewWorkspaceGoogleSync && therapistFilterOptions.length > 2 ? (
                <View style={calStyles.selectFilterCol}>
                  <SelectField
                    label="Clinician"
                    value={filterTherapistId}
                    options={therapistFilterOptions}
                    onSelect={(val) => setFilterTherapistId(val)}
                    leadingIcon="user"
                  />
                </View>
              ) : null}
            </View>
          ) : null}

          <SectionHeader
            title={
              activeTab === 'day'
                ? `Schedule · ${formatDateKeyHeader(selectedDate)}`
                : `Week · ${formatDateKeyHeader(queryFrom)} – ${formatDateKeyHeader(queryTo)}`
            }
            count={activeTab === 'day' ? daySessions.length : (calendarSessions.data ?? []).length}
            actionLabel={
              hasActiveFilters
                ? 'Reset Filters'
                : caps.canScheduleSession
                  ? 'Book Appointment'
                  : undefined
            }
            onAction={
              hasActiveFilters
                ? () => {
                    setFilterStatus('all');
                    setFilterMode('all');
                    setFilterChildId('all');
                    setFilterTherapistId('all');
                  }
                : caps.canScheduleSession
                  ? () => openBookSession(selectedDate)
                  : undefined
            }
          />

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
                      router.push({ pathname: '/(app)/session/[id]', params: { id: s._id } })
                    }
                  />
                ))
              ) : (
                <EmptyState
                  title="No appointments scheduled"
                  detail={`No sessions found for ${formatDateKeyHeader(selectedDate)}${hasActiveFilters ? ' with the current filters' : ''}.`}
                  icon="calendar"
                  actionLabel={caps.canScheduleSession ? 'Schedule Appointment' : undefined}
                  onAction={caps.canScheduleSession ? () => openBookSession(selectedDate) : undefined}
                />
              )
            ) : (
              weekDays.map((d) => {
                const dayItems = sessionsByDate.get(d.key) ?? [];
                return (
                  <View key={d.key} style={calStyles.weekDaySection}>
                    <View style={calStyles.weekDayHeader}>
                      <Text style={calStyles.weekDayTitle}>
                        {d.dayName}, {d.monthLabel} {d.dayNum}
                      </Text>
                      <View style={calStyles.weekDayHeaderRight}>
                        {d.isToday ? <Tag tone="teal" size="compact">Today</Tag> : null}
                        {caps.canScheduleSession ? (
                          <Pressable
                            accessibilityRole="button"
                            accessibilityLabel={`Book session for ${d.key}`}
                            onPress={() => openBookSession(d.key)}
                            style={calStyles.inlineBookBtn}
                          >
                            <Icon name="plus" size={14} color={colors.primary} />
                            <Text style={calStyles.inlineBookText}>Book</Text>
                          </Pressable>
                        ) : null}
                      </View>
                    </View>

                    {dayItems.length > 0 ? (
                      dayItems.map((s) => (
                        <AppointmentCard
                          key={s._id}
                          session={s}
                          onOpen={() =>
                            router.push({ pathname: '/(app)/session/[id]', params: { id: s._id } })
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
  const child = session.child_name || personName(session.child_id) || 'Child Record';
  const therapist = session.therapist_name || personName(session.therapist_id);
  const status = session.status || 'scheduled';
  const isOnline = session.mode === 'online';
  const wall = formatSessionWallClock(session);
  const therapyLabel = (
    session.type ||
    session.therapy_type ||
    session.session_type ||
    'Therapy Session'
  ).replace(/_/g, ' ');

  return (
    <Card
      variant="interactive"
      onPress={onOpen}
      style={calStyles.appointmentCard}
    >
      <View style={calStyles.cardTop}>
        <View style={calStyles.timeBlock}>
          <Tag tone="blue" size="compact" icon="clock">
            {wall.timeLabel}
          </Tag>
          {session.duration_min ? (
            <Text style={calStyles.durationText}>{session.duration_min} mins</Text>
          ) : null}
        </View>

        <View style={calStyles.badgeGroup}>
          <Tag tone={isOnline ? 'teal' : 'neutral'} size="compact">
            {isOnline ? 'Online' : 'In-Centre'}
          </Tag>
          <StatusBadge status={status} label={status.replace(/_/g, ' ')} size="compact" />
        </View>
      </View>

      <View style={calStyles.cardBody}>
        <Text style={calStyles.childName}>{child}</Text>
        <Text style={calStyles.metaText}>
          {therapyLabel}
          {therapist ? ` · Clinician: ${therapist}` : ''}
          {session.offline_location && !isOnline ? ` · ${session.offline_location}` : ''}
        </Text>
      </View>

      {session.hasPendingAttendance ? (
        <View style={calStyles.attendanceNotice}>
          <Icon name="clock" size={14} color={colors.warning} />
          <Text style={calStyles.attendanceNoticeText}>Attendance check-in open</Text>
        </View>
      ) : null}
    </Card>
  );
}

const calStyles = StyleSheet.create({
  tabBar: {
    flexDirection: 'row',
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    padding: 3,
    marginBottom: space.md,
  },
  tabButton: {
    flex: 1,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: space.xs,
    paddingVertical: space.sm,
    borderRadius: radius.sm,
    minHeight: 40,
  },
  tabButtonActive: {
    backgroundColor: colors.surface,
    ...shadow.sm,
  },
  tabText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  tabTextActive: {
    color: colors.primary,
    fontWeight: typography.weight.semibold,
  },
  navPanel: {
    marginBottom: space.md,
    gap: space.md,
  },
  navHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.sm,
  },
  monthTitle: {
    ...typographyStyles.sectionTitle,
  },
  timezoneNote: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  navControls: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  todayBtn: {
    backgroundColor: colors.primaryPale,
    borderWidth: borders.thin,
    borderColor: colors.primaryBorder,
    paddingHorizontal: space.md,
    paddingVertical: 6,
    borderRadius: radius.chip,
    minHeight: 34,
    justifyContent: 'center',
  },
  todayBtnText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.primary,
  },
  navArrow: {
    width: 36,
    height: 36,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    backgroundColor: colors.surfaceSecondary,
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
    paddingVertical: space.sm,
    borderRadius: radius.md,
    backgroundColor: colors.surfaceSecondary,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
  },
  dayColSelected: {
    backgroundColor: colors.primary,
    borderColor: colors.primary,
  },
  dayColToday: {
    borderWidth: 1.5,
    borderColor: colors.accent,
    backgroundColor: colors.surfaceSoftTeal,
  },
  dayColName: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  dayColNameSelected: {
    color: colors.textInverse,
    fontWeight: typography.weight.semibold,
  },
  dayColNum: {
    ...typographyStyles.cardTitle,
    marginVertical: 4,
  },
  dayColNumSelected: {
    color: colors.textInverse,
  },
  countDot: {
    minWidth: 20,
    height: 18,
    paddingHorizontal: 5,
    borderRadius: radius.full,
    backgroundColor: colors.primaryPale,
    alignItems: 'center',
    justifyContent: 'center',
  },
  countDotSelected: {
    backgroundColor: colors.surface,
  },
  countDotText: {
    fontFamily: typography.fontFamily.semibold,
    fontSize: 10,
    fontWeight: typography.weight.semibold,
    color: colors.primary,
  },
  countDotTextSelected: {
    color: colors.primary,
  },
  filterRow: {
    flexDirection: 'row',
    gap: space.xs,
    paddingVertical: space.xs,
    marginBottom: space.sm,
  },
  filterChip: {
    paddingHorizontal: space.md,
    paddingVertical: space.xs + 2,
    borderRadius: radius.chip,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
    minHeight: 36,
    justifyContent: 'center',
  },
  filterChipActive: {
    backgroundColor: colors.primaryPale,
    borderColor: colors.primary,
  },
  filterChipText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  filterChipTextActive: {
    color: colors.primary,
    fontWeight: typography.weight.semibold,
  },
  selectFiltersRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginBottom: space.xs,
  },
  selectFilterCol: {
    flex: 1,
    minWidth: 160,
  },
  appointmentCard: {
    marginBottom: space.sm,
    gap: space.xs,
  },
  cardTop: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  timeBlock: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  durationText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  badgeGroup: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  cardBody: {
    marginTop: 2,
  },
  childName: {
    ...typographyStyles.cardTitle,
  },
  metaText: {
    ...typographyStyles.caption,
    textTransform: 'capitalize',
    marginTop: 2,
  },
  attendanceNotice: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    marginTop: space.xs,
    padding: space.sm,
    backgroundColor: colors.warningPale,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.warningBorder,
  },
  attendanceNoticeText: {
    ...typographyStyles.caption,
    color: colors.warning,
    fontWeight: typography.weight.medium,
  },
  weekDaySection: {
    marginBottom: space.lg,
  },
  weekDayHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingVertical: space.xs,
    marginBottom: space.xs,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  weekDayHeaderRight: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  weekDayTitle: {
    ...typographyStyles.cardTitle,
  },
  inlineBookBtn: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 4,
    paddingHorizontal: space.sm,
    paddingVertical: 4,
    borderRadius: radius.chip,
    backgroundColor: colors.primaryPale,
    borderWidth: borders.thin,
    borderColor: colors.primaryBorder,
  },
  inlineBookText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.primary,
  },
  emptyDayRow: {
    paddingVertical: space.md,
    paddingHorizontal: space.md,
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
  },
  emptyDayText: {
    ...typographyStyles.caption,
    fontStyle: 'italic',
  },
});
