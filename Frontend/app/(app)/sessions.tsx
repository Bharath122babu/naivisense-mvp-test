import React, { useMemo, useState } from 'react';
import { Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { SessionCard } from '../../src/components/DomainCard';
import {
  Button,
  EmptyState,
  LoadState,
  NoticeBanner,
  PageHeader,
  Screen,
  SearchField,
  SectionHeader,
  SelectField,
  Tag,
} from '../../src/components/Ui';
import {
  getClinicalWorkflowCapabilities,
  isSessionPendingDocumentation,
  summarizeSessionCategories,
} from '../../src/components/clinical/workflowSpecs';
import { data } from '../../src/data/repositories';
import { personName, recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { borders, colors, radius, space, typography, typographyStyles } from '../../src/theme/tokens';

type SessionFilterTab = 'upcoming' | 'pending_docs' | 'completed' | 'missed' | 'all';

export default function SessionsScreen() {
  const router = useRouter();
  const { state } = useAuth();
  const role = state.user?.role ?? '';
  const caps = getClinicalWorkflowCapabilities(role);
  const canQueryNotesOwed = role === 'therapist' || role === 'lead_therapist';

  const list = useRemote(() => data.sessions.list(), [recordId(state.user)]);
  const children = useRemote(() => data.children.list(), [recordId(state.user)]);
  const context = useRemote(() => data.sessions.calendarContext(), [recordId(state.user)]);
  const notesOwed = useRemote(
    () => (canQueryNotesOwed ? data.sessions.notesOwedCount() : Promise.resolve({ count: 0 })),
    [recordId(state.user), canQueryNotesOwed]
  );

  const [search, setSearch] = useState('');
  const [filterTab, setFilterTab] = useState<SessionFilterTab>('all');
  const [filterChildId, setFilterChildId] = useState<string>('all');

  const centerNowIso = context.data?.center_now;
  const isStaff = role !== 'parent';

  const summary = useMemo(
    () => summarizeSessionCategories(list.data ?? [], centerNowIso),
    [list.data, centerNowIso]
  );

  const childMap = useMemo(() => {
    const map = new Map<string, string>();
    for (const c of children.data ?? []) {
      map.set(recordId(c), c.name);
    }
    return map;
  }, [children.data]);

  const enrichedSessions = useMemo(
    () =>
      (list.data ?? []).map((item) => {
        const cid = recordId(item.child_id);
        return {
          ...item,
          child_name: item.child_name || personName(item.child_id) || childMap.get(cid) || undefined,
          therapist_name: item.therapist_name || personName(item.therapist_id) || undefined,
        };
      }),
    [list.data, childMap]
  );

  const visible = useMemo(() => {
    return enrichedSessions.filter((item) => {
      if (filterChildId !== 'all' && recordId(item.child_id) !== filterChildId) {
        return false;
      }
      const st = (item.status || '').toLowerCase();
      if (filterTab === 'upcoming' && st !== 'scheduled') return false;
      if (filterTab === 'pending_docs' && !isSessionPendingDocumentation(item, centerNowIso)) return false;
      if (filterTab === 'completed' && st !== 'completed') return false;
      if (filterTab === 'missed' && st !== 'cancelled' && st !== 'no_show') return false;

      if (!search.trim()) return true;
      const q = search.trim().toLowerCase();
      return [
        item.child_name,
        item.therapist_name,
        item.status,
        item.session_type,
        item.therapy_type,
        item.type,
        item.offline_location,
        item.mode,
      ].some((x) => x && String(x).toLowerCase().includes(q));
    });
  }, [enrichedSessions, filterChildId, filterTab, search, centerNowIso]);

  const tabOptions = useMemo(() => {
    const base: { id: SessionFilterTab; label: string; count: number }[] = [
      { id: 'all', label: 'All', count: summary.all },
      { id: 'upcoming', label: 'Scheduled', count: summary.upcoming },
    ];
    if (isStaff && caps.canDocumentSessionNotes) {
      base.push({ id: 'pending_docs', label: 'Needs Notes', count: summary.pendingDocs });
    }
    base.push(
      { id: 'completed', label: 'Completed', count: summary.completed },
      { id: 'missed', label: 'Cancelled / Missed', count: summary.missedOrCancelled }
    );
    return base;
  }, [summary, isStaff, caps.canDocumentSessionNotes]);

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

  const handleRefresh = async () => {
    await Promise.allSettled([list.reload(), notesOwed.reload(), context.reload()]);
  };

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={list.loading}
          onRefresh={() => void handleRefresh()}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <PageHeader
        eyebrow="Appointments"
        title="Clinical Sessions"
        subtitle={
          context.data?.timezone
            ? `Schedule & documentation · ${context.data.timezone}`
            : 'Authorized therapy appointments and documentation'
        }
        rightAction={
          caps.canScheduleSession ? (
            <Button
              label="Book Session"
              variant="primary"
              size="small"
              leadingIcon="plus"
              fullWidth={false}
              onPress={() => router.push('/(app)/session/new')}
            />
          ) : undefined
        }
      />

      {canQueryNotesOwed && (notesOwed.data?.count ?? 0) > 0 ? (
        <View style={{ marginBottom: space.md }}>
          <NoticeBanner
            tone="warning"
            title={`${notesOwed.data?.count} Session Note${notesOwed.data?.count === 1 ? '' : 's'} Pending Documentation`}
            message="Completed or ended sessions still require clinical note submission."
          />
        </View>
      ) : null}

      <SearchField
        value={search}
        onChange={setSearch}
        placeholder="Search by child, clinician, therapy type, or room…"
      />

      {childFilterOptions.length > 2 ? (
        <View style={localStyles.childSelectWrap}>
          <SelectField
            label="Filter by Child"
            value={filterChildId}
            options={childFilterOptions}
            onSelect={(val) => setFilterChildId(val)}
            leadingIcon="users"
          />
        </View>
      ) : null}

      <View style={localStyles.filterRow}>
        {tabOptions.map((tab) => {
          const isActive = filterTab === tab.id;
          return (
            <Pressable
              key={tab.id}
              accessibilityRole="button"
              accessibilityState={{ selected: isActive }}
              onPress={() => setFilterTab(tab.id)}
              style={[localStyles.filterChip, isActive && localStyles.filterChipActive]}
            >
              <Text style={[localStyles.filterChipText, isActive && localStyles.filterChipTextActive]}>
                {tab.label}
              </Text>
              <View style={[localStyles.countPill, isActive && localStyles.countPillActive]}>
                <Text style={[localStyles.countText, isActive && localStyles.countTextActive]}>
                  {tab.count}
                </Text>
              </View>
            </Pressable>
          );
        })}
      </View>

      <SectionHeader
        title={
          tabOptions.find((t) => t.id === filterTab)?.label === 'All'
            ? 'All Sessions'
            : `${tabOptions.find((t) => t.id === filterTab)?.label ?? 'Filtered'} Sessions`
        }
        count={visible.length}
        actionLabel={caps.canScheduleSession ? 'Open Calendar' : undefined}
        onAction={caps.canScheduleSession ? () => router.push('/(app)/calendar') : undefined}
      />

      <LoadState loading={list.loading} error={list.error} retry={() => void list.reload()}>
        {visible.length > 0 ? (
          visible.map((item) => {
            const pendingDoc = isStaff && isSessionPendingDocumentation(item, centerNowIso);
            return (
              <View key={item._id}>
                <SessionCard
                  session={item}
                  onPress={() =>
                    router.push({ pathname: '/(app)/session/[id]', params: { id: item._id } })
                  }
                />
                {pendingDoc ? (
                  <View style={localStyles.pendingDocRibbon}>
                    <Tag tone="amber" size="compact" icon="edit">
                      Clinical Notes Pending
                    </Tag>
                  </View>
                ) : null}
              </View>
            );
          })
        ) : (
          <EmptyState
            title={
              search || filterTab !== 'all' || filterChildId !== 'all'
                ? 'No sessions match your filters'
                : 'No sessions recorded yet'
            }
            detail={
              search || filterTab !== 'all' || filterChildId !== 'all'
                ? 'Try clearing your search or selecting "All".'
                : 'Scheduled therapy sessions for your care team will appear here.'
            }
            icon="calendar"
            actionLabel={
              search || filterTab !== 'all' || filterChildId !== 'all'
                ? 'Reset Filters'
                : caps.canScheduleSession
                  ? 'Book First Session'
                  : undefined
            }
            onAction={
              search || filterTab !== 'all' || filterChildId !== 'all'
                ? () => {
                    setSearch('');
                    setFilterTab('all');
                    setFilterChildId('all');
                  }
                : caps.canScheduleSession
                  ? () => router.push('/(app)/session/new')
                  : undefined
            }
          />
        )}
      </LoadState>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  childSelectWrap: {
    marginTop: space.xs,
  },
  filterRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginTop: space.sm,
    marginBottom: space.lg,
  },
  filterChip: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
    paddingHorizontal: space.md,
    paddingVertical: space.xs + 2,
    borderRadius: radius.chip,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
    minHeight: 38,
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
  countPill: {
    paddingHorizontal: 6,
    paddingVertical: 1,
    borderRadius: radius.full,
    backgroundColor: colors.surfaceSecondary,
  },
  countPillActive: {
    backgroundColor: colors.primary,
  },
  countText: {
    fontFamily: typography.fontFamily.semibold,
    fontSize: 11,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
  },
  countTextActive: {
    color: colors.textInverse,
  },
  pendingDocRibbon: {
    marginTop: -space.xs,
    marginBottom: space.md,
    paddingLeft: space.sm,
    alignItems: 'flex-start',
  },
});
