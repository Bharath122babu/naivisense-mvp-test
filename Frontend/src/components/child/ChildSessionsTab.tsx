import React, { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import {
  Button,
  Card,
  EmptyState,
  LoadState,
  NoticeBanner,
  SectionHeader,
  Tag,
} from '../Ui';
import { TimelineItem } from '../dashboard';
import type { Role, Session } from '../../data/domain';
import { recordId } from '../../data/domain';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { partitionChildSessions, type ChildProfileCapabilities } from './helpers';

type SessionFilter = 'all' | 'upcoming' | 'completed' | 'cancelled';

export interface ChildSessionsTabProps {
  sessions: Session[] | null | undefined;
  pendingAttendance?: Session[] | null;
  loading: boolean;
  error: string | null;
  caps: ChildProfileCapabilities;
  role?: Role | string;
  onRetry: () => void;
  onScheduleSession: () => void;
  onOpenSession: (sessionId: string) => void;
  onGoToToday?: () => void;
}

/**
 * Child therapy appointment timeline filtered by status (`All`, `Upcoming`, `Completed`, `Cancelled`),
 * enforcing parent note publication gates (`notes_published === true`) and authorized booking access.
 */
export function ChildSessionsTab({
  sessions,
  pendingAttendance,
  loading,
  error,
  caps,
  role,
  onRetry,
  onScheduleSession,
  onOpenSession,
  onGoToToday,
}: ChildSessionsTabProps) {
  const [filter, setFilter] = useState<SessionFilter>('all');

  const partitioned = useMemo(() => partitionChildSessions(sessions), [sessions]);
  const visibleSessions = partitioned[filter];
  const pendingCount = pendingAttendance?.length ?? 0;

  const filterPills: { key: SessionFilter; label: string; count: number }[] = [
    { key: 'all', label: 'All', count: partitioned.all.length },
    { key: 'upcoming', label: 'Upcoming', count: partitioned.upcoming.length },
    { key: 'completed', label: 'Completed', count: partitioned.completed.length },
    { key: 'cancelled', label: 'Cancelled', count: partitioned.cancelled.length },
  ];

  return (
    <View style={localStyles.container}>
      {caps.canScheduleSession ? (
        <View style={localStyles.ctaWrap}>
          <Button
            label="Book Therapy Session"
            variant="primary"
            leadingIcon="plus"
            onPress={onScheduleSession}
          />
        </View>
      ) : null}

      {role === 'parent' && pendingCount > 0 ? (
        <View style={localStyles.bannerWrap}>
          <NoticeBanner
            tone="warning"
            title="Attendance Check-In Available"
            message={`${pendingCount} scheduled ${pendingCount === 1 ? 'session is' : 'sessions are'} awaiting check-in.`}
          />
          {onGoToToday ? (
            <Button
              label="Complete Check-In in Today Tab"
              variant="secondary"
              size="small"
              leadingIcon="check-circle"
              fullWidth={false}
              onPress={onGoToToday}
            />
          ) : null}
        </View>
      ) : null}

      <View style={localStyles.filterRow}>
        {filterPills.map((pill) => {
          const selected = filter === pill.key;
          return (
            <Pressable
              key={pill.key}
              accessibilityRole="button"
              accessibilityState={{ selected }}
              onPress={() => setFilter(pill.key)}
              style={[localStyles.filterPill, selected && localStyles.filterPillActive]}
            >
              <Text style={[localStyles.filterText, selected && localStyles.filterTextActive]}>
                {pill.label} ({pill.count})
              </Text>
            </Pressable>
          );
        })}
      </View>

      <SectionHeader title="Session History & Schedule" count={visibleSessions.length} />

      <LoadState loading={loading && partitioned.all.length === 0} error={error} retry={onRetry}>
        {visibleSessions.length > 0 ? (
          visibleSessions.map((session) => {
            const sid = recordId(session);
            const notesVisible =
              session.status === 'completed' &&
              session.notes &&
              (role !== 'parent' || session.notes_published === true);
            const homeworkText =
              notesVisible && typeof session.notes?.homework === 'string'
                ? session.notes.homework.trim()
                : '';
            const privateObs =
              notesVisible &&
              caps.canViewPrivateSessionNotes &&
              typeof session.notes?.observations === 'string'
                ? session.notes.observations.trim()
                : '';
            const previewText = privateObs || homeworkText;

            return (
              <View key={sid} style={localStyles.sessionBlock}>
                <TimelineItem
                  session={session}
                  showDate
                  onPress={() => onOpenSession(sid)}
                />
                {previewText ? (
                  <Card variant="information" padding="compact" style={localStyles.noteStrip}>
                    <View style={localStyles.noteHeader}>
                      <Text style={localStyles.noteLabel}>
                        {session.notes_published ? 'Published Note Summary' : 'Clinician Internal Note'}
                      </Text>
                      {role !== 'parent' ? (
                        <Tag tone={session.notes_published ? 'teal' : 'amber'} size="compact">
                          {session.notes_published ? 'Shared with family' : 'Internal only'}
                        </Tag>
                      ) : null}
                    </View>
                    <Text style={localStyles.noteCopy} numberOfLines={2}>
                      {previewText}
                    </Text>
                  </Card>
                ) : null}
              </View>
            );
          })
        ) : (
          <EmptyState
            title={`No ${filter === 'all' ? '' : `${filter} `}sessions recorded`}
            detail="Sessions scheduled for this child will appear here in centre wall-clock time."
            icon="calendar"
          />
        )}
      </LoadState>
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    paddingBottom: space.xl,
  },
  ctaWrap: {
    marginBottom: space.md,
  },
  bannerWrap: {
    marginBottom: space.md,
    gap: space.xs,
  },
  filterRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.md,
  },
  filterPill: {
    paddingHorizontal: space.md,
    paddingVertical: 6,
    borderRadius: radius.full,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surface,
    minHeight: 36,
    justifyContent: 'center',
  },
  filterPillActive: {
    backgroundColor: colors.primary,
    borderColor: colors.primary,
  },
  filterText: {
    fontFamily: typography.fontFamily.medium,
    fontSize: typography.size.small,
    color: colors.textSecondary,
  },
  filterTextActive: {
    fontWeight: typography.weight.semibold,
    color: colors.primaryForeground,
  },
  sessionBlock: {
    marginBottom: space.sm,
  },
  noteStrip: {
    marginTop: -2,
    marginBottom: space.sm,
  },
  noteHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.xs,
    marginBottom: 4,
  },
  noteLabel: {
    ...typographyStyles.label,
    fontSize: 10,
    color: colors.primary,
  },
  noteCopy: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
  },
});
