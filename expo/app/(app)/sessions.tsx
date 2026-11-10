import React, { useMemo, useState } from 'react';
import { Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { SessionCard } from '../../src/components/DomainCard';
import { Action, Empty, Heading, LoadState, Screen, SearchField, SectionHeading, Tag } from '../../src/components/Ui';
import { data } from '../../src/data/repositories';
import { recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import { color, round, space, typography } from '../../src/theme/tokens';

type FilterStatus = 'all' | 'scheduled' | 'in_progress' | 'completed' | 'cancelled';

export default function Sessions() {
  const router = useRouter();
  const { state } = useAuth();
  const role = state.user?.role ?? '';
  const list = useRemote(() => data.sessions.list(), [recordId(state.user)]);
  const [search, setSearch] = useState('');
  const [filter, setFilter] = useState<FilterStatus>('all');

  const visible = useMemo(() => {
    return (list.data ?? []).filter((item) => {
      const statusLower = (item.status || '').toLowerCase();
      if (filter !== 'all') {
        if (filter === 'scheduled' && statusLower !== 'scheduled') return false;
        if (filter === 'in_progress' && statusLower !== 'in_progress' && statusLower !== 'in-progress') return false;
        if (filter === 'completed' && statusLower !== 'completed') return false;
        if (filter === 'cancelled' && statusLower !== 'cancelled') return false;
      }
      if (!search.trim()) return true;
      const q = search.trim().toLowerCase();
      return [item.status, item.session_type, item.therapy_type, item.type].some(
        (x) => x && x.toLowerCase().includes(q)
      );
    });
  }, [list.data, search, filter]);

  const canSchedule = ['therapist', 'lead_therapist', 'center_head'].includes(role);

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={list.loading}
          onRefresh={() => void list.reload()}
          tintColor={color.primary}
        />
      }
    >
      <Heading
        eyebrow="Appointments"
        title="Clinical Sessions"
        description="Authorized therapy appointments, schedules, and clinical attendance records."
        badge={
          list.data ? (
            <Tag tone="blue" size="compact">
              {list.data.length} Total
            </Tag>
          ) : undefined
        }
      />

      {canSchedule ? (
        <View style={{ marginBottom: space.md }}>
          <Action
            label="Schedule new session"
            icon="plus"
            onPress={() => router.push('/(app)/session/new')}
          />
        </View>
      ) : null}

      <SearchField
        value={search}
        onChange={setSearch}
        placeholder="Search session type or location…"
      />

      {/* Filter Chips */}
      <View style={styles.filterRow}>
        {(
          [
            { label: 'All', id: 'all' },
            { label: 'Scheduled', id: 'scheduled' },
            { label: 'In Progress', id: 'in_progress' },
            { label: 'Completed', id: 'completed' },
            { label: 'Cancelled', id: 'cancelled' },
          ] as const
        ).map((chip) => {
          const isActive = filter === chip.id;
          return (
            <Pressable
              key={chip.id}
              accessibilityRole="button"
              onPress={() => setFilter(chip.id)}
              style={[styles.filterChip, isActive && styles.filterChipActive]}
            >
              <Text
                style={[styles.filterChipText, isActive && styles.filterChipTextActive]}
              >
                {chip.label}
              </Text>
            </Pressable>
          );
        })}
      </View>

      <SectionHeading count={visible.length}>
        {filter !== 'all' || search ? 'Filtered Sessions' : 'All Sessions'}
      </SectionHeading>

      <LoadState loading={list.loading} error={list.error} retry={() => void list.reload()}>
        {visible.length ? (
          visible.map((item) => (
            <SessionCard
              key={item._id}
              session={item}
              onPress={() =>
                router.push({ pathname: '/(app)/session/[id]', params: { id: item._id } })
              }
            />
          ))
        ) : (
          <Empty
            title={search || filter !== 'all' ? 'No sessions match your filter' : 'No sessions recorded'}
            detail={
              search || filter !== 'all'
                ? 'Try resetting your search query or selecting "All".'
                : 'Appointments scheduled by your centre will appear here.'
            }
            icon="calendar"
            actionLabel={search || filter !== 'all' ? 'Reset filters' : undefined}
            onAction={
              search || filter !== 'all'
                ? () => {
                    setSearch('');
                    setFilter('all');
                  }
                : undefined
            }
          />
        )}
      </LoadState>
    </Screen>
  );
}

const styles = StyleSheet.create({
  filterRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.md,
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
    borderColor: color.primary,
  },
  filterChipText: {
    color: color.inkSecondary,
    fontSize: typography.size.small,
    fontWeight: typography.weight.medium,
  },
  filterChipTextActive: {
    color: color.primary,
    fontWeight: typography.weight.bold,
  },
});
