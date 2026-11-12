import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { data } from '../../src/data/repositories';
import type { Notice } from '../../src/data/domain';
import { socketService } from '../../src/services/SocketService';
import {
  Button,
  Card,
  ConfirmationDialog,
  EmptyState,
  InlineError,
  LoadState,
  NoticeBanner,
  PageHeader,
  Screen,
  SectionHeader,
  Tag,
} from '../../src/components/Ui';
import {
  NotificationFilter,
  NotificationItem,
  countUnreadNotifications,
  filterNotifications,
  isNotificationRead,
  type NotificationCategoryKey,
  type NotificationDeepLinkTarget,
  type NotificationReadFilter,
} from '../../src/components/notifications';
import { colors, space, typographyStyles } from '../../src/theme/tokens';
import { useSafeBack } from '../../src/navigation/back';

const PAGE_SIZE = 25;

export default function Notifications() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const role = state.user?.role;

  const [items, setItems] = useState<Notice[]>([]);
  const [nextOffset, setNextOffset] = useState<number | null>(null);
  const [loading, setLoading] = useState(true);
  const [loadingMore, setLoadingMore] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [feedback, setFeedback] = useState<string | null>(null);

  const [readFilter, setReadFilter] = useState<NotificationReadFilter>('all');
  const [categoryFilter, setCategoryFilter] = useState<NotificationCategoryKey>('all');
  const [busyId, setBusyId] = useState('');
  const [markingAll, setMarkingAll] = useState(false);
  const [confirmMarkAllOpen, setConfirmMarkAllOpen] = useState(false);
  const [liveConnected, setLiveConnected] = useState(() => socketService.isConnected);

  const loadNotifications = useCallback(async (offset = 0, append = false) => {
    if (append) {
      setLoadingMore(true);
    } else {
      setLoading(true);
      setError(null);
    }
    try {
      const res = await data.utility.notificationsPage(PAGE_SIZE, offset);
      const rows = Array.isArray(res.data) ? res.data : [];
      const rawNext = res.headers.get('x-next-offset');
      const parsedNext = rawNext !== null && /^\d+$/.test(rawNext) ? Number(rawNext) : null;
      setItems((prev) => {
        if (!append) return rows;
        const seen = new Set(prev.map((n) => n._id));
        const merged = [...prev];
        for (const r of rows) {
          if (r._id && !seen.has(r._id)) merged.push(r);
        }
        return merged;
      });
      setNextOffset(parsedNext);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setLoading(false);
      setLoadingMore(false);
    }
  }, []);

  useEffect(() => {
    void loadNotifications(0, false);
  }, [loadNotifications]);

  useEffect(() => {
    const unsubNotice = socketService.on('notification', () => {
      setLiveConnected(socketService.isConnected);
      void loadNotifications(0, false);
    });
    const unsubReconnect = socketService.on('connectionRestored', () => {
      setLiveConnected(true);
      void loadNotifications(0, false);
    });
    return () => {
      unsubNotice();
      unsubReconnect();
    };
  }, [loadNotifications]);

  const markRead = useCallback(async (id: string) => {
    setBusyId(id);
    setError(null);
    setFeedback(null);
    try {
      await data.utility.markNotificationRead(id);
      setItems((prev) =>
        prev.map((item) =>
          item._id === id ? { ...item, read: true, is_read: true } : item
        )
      );
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusyId('');
    }
  }, []);

  const markAllRead = async () => {
    setConfirmMarkAllOpen(false);
    const unread = items.filter((item) => !isNotificationRead(item));
    if (!unread.length || markingAll) return;
    setMarkingAll(true);
    setError(null);
    setFeedback(null);
    try {
      for (const item of unread) {
        await data.utility.markNotificationRead(item._id);
      }
      setItems((prev) => prev.map((item) => ({ ...item, read: true, is_read: true })));
      setFeedback(`Marked ${unread.length} notification${unread.length === 1 ? '' : 's'} as read.`);
    } catch (e) {
      setError(asMessage(e));
      await loadNotifications(0, false);
    } finally {
      setMarkingAll(false);
    }
  };

  const handleOpenTarget = async (notice: Notice, target: NotificationDeepLinkTarget) => {
    if (!isNotificationRead(notice)) {
      void data.utility
        .markNotificationRead(notice._id)
        .then(() => {
          setItems((prev) =>
            prev.map((item) =>
              item._id === notice._id ? { ...item, read: true, is_read: true } : item
            )
          );
        })
        .catch(() => {
          // Non-blocking mark-read on deep link tap
        });
    }
    if (target.pathname === '/(app)/session/[id]') {
      router.push({ pathname: target.pathname, params: target.params });
    } else if (target.pathname === '/(app)/child/[id]') {
      router.push({ pathname: target.pathname, params: target.params });
    } else {
      router.push(target.pathname);
    }
  };

  const unreadCount = useMemo(() => countUnreadNotifications(items), [items]);
  const visibleItems = useMemo(
    () =>
      filterNotifications(items, {
        status: readFilter,
        category: categoryFilter,
      }),
    [items, readFilter, categoryFilter]
  );

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={loading && items.length > 0}
          onRefresh={() => void loadNotifications(0, false)}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <PageHeader
        eyebrow="Communications"
        title="Notifications"
        subtitle={unreadCount > 0 ? `${unreadCount} unread notices` : 'All caught up'}
        onBack={goBack}
        rightAction={
          unreadCount > 0 ? (
            <Button
              label="Mark All Read"
              variant="outline"
              size="small"
              leadingIcon="check"
              fullWidth={false}
              loading={markingAll}
              onPress={() => setConfirmMarkAllOpen(true)}
            />
          ) : undefined
        }
      />

      <Card variant="standard" padding="compact">
        <View style={localStyles.statusRow}>
          <Tag tone={liveConnected ? 'teal' : 'neutral'} size="compact" icon="bell">
            {liveConnected ? 'Live Sync Active' : 'Manual & Pull Refresh'}
          </Tag>
          <Text style={localStyles.syncHint}>
            Appointment reminders, clinical alerts, and centre announcements synced with server read status.
          </Text>
        </View>
      </Card>

      {feedback ? <NoticeBanner tone="teal" title="Inbox Updated" message={feedback} /> : null}
      <InlineError message={error} />

      <NotificationFilter
        readFilter={readFilter}
        categoryFilter={categoryFilter}
        totalCount={items.length}
        unreadCount={unreadCount}
        onChangeReadFilter={setReadFilter}
        onChangeCategoryFilter={setCategoryFilter}
      />

      <SectionHeader title="Centre Notices" count={visibleItems.length} />

      <LoadState loading={loading && items.length === 0} error={error} retry={() => void loadNotifications(0, false)}>
        {visibleItems.length > 0 ? (
          <View style={localStyles.listStack}>
            {visibleItems.map((item) => (
              <NotificationItem
                key={item._id}
                notice={item}
                role={role}
                marking={busyId === item._id}
                onMarkRead={(id) => void markRead(id)}
                onOpenTarget={(notice, target) => void handleOpenTarget(notice, target)}
              />
            ))}

            {nextOffset !== null ? (
              <Button
                label={loadingMore ? 'Loading Older Notices…' : 'Load Older Notices'}
                variant="outline"
                loading={loadingMore}
                onPress={() => void loadNotifications(nextOffset, true)}
              />
            ) : null}
          </View>
        ) : (
          <EmptyState
            title={unreadCount === 0 && readFilter === 'unread' ? 'No Unread Notifications' : 'No Matching Notices'}
            detail="New appointment reminders, clinical alerts, and review updates will appear here."
            icon="bell"
          />
        )}
      </LoadState>

      <ConfirmationDialog
        visible={confirmMarkAllOpen}
        title="Mark All Notifications as Read?"
        message={`Marks ${unreadCount} loaded unread notice${unreadCount === 1 ? '' : 's'} as read across your account.`}
        confirmLabel="Mark All Read"
        loading={markingAll}
        onConfirm={() => void markAllRead()}
        onCancel={() => setConfirmMarkAllOpen(false)}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  statusRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
    gap: space.sm,
  },
  syncHint: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    flex: 1,
    minWidth: 200,
  },
  listStack: {
    gap: space.sm,
  },
});
