import React, { useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { asMessage } from '../../src/api/client';
import { data } from '../../src/data/repositories';
import { prettyDate } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import {
  Action,
  AppHeader,
  Empty,
  Heading,
  InlineError,
  LoadState,
  Panel,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../src/components/Ui';
import { color, radius, typography } from '../../src/theme/tokens';
import { Icon } from '../../src/components/Icons';
import { useSafeBack } from '../../src/navigation/back';

export default function Notifications() {
  const router = useRouter();
  const goBack = useSafeBack();
  const list = useRemote(() => data.utility.notifications(), []);
  const [busy, setBusy] = useState('');
  const [error, setError] = useState<string | null>(null);

  async function markRead(id: string) {
    setBusy(id);
    setError(null);
    try {
      await data.utility.markNotificationRead(id);
      await list.reload();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy('');
    }
  }

  const unreadCount = (list.data ?? []).filter((item) => !(item.is_read || item.read_at)).length;

  return (
    <Screen>
      <AppHeader
        title="Notifications & Alerts"
        subtitle={unreadCount > 0 ? `${unreadCount} unread notices` : 'All caught up'}
        onBack={goBack}
      />

      <Heading
        eyebrow="Communications"
        title="Centre Alerts & Notices"
        description="Official updates, appointment reminders, clinical verifications and care coordination notices from your centre."
      />

      <SectionHeading count={list.data?.length}>Recent Notices</SectionHeading>

      <LoadState loading={list.loading} error={list.error} retry={() => void list.reload()}>
        {list.data?.length ? (
          <View style={{ gap: 8 }}>
            {list.data.map((item) => {
              const isRead = item.is_read || !!item.read_at;
              return (
                <Panel key={item._id} style={localStyles.noticeCard}>
                  <View style={localStyles.noticeHeader}>
                    <View style={localStyles.titleRow}>
                      <View
                        style={[
                          localStyles.unreadIndicator,
                          { backgroundColor: isRead ? 'transparent' : color.primary },
                        ]}
                      />
                      <Text style={localStyles.noticeTitle}>
                        {item.title || 'Centre Operational Update'}
                      </Text>
                    </View>
                    <Tag tone={isRead ? 'neutral' : 'amber'}>
                      {isRead ? 'READ' : 'NEW'}
                    </Tag>
                  </View>

                  <Text style={localStyles.noticeBody}>{item.body || item.message || ''}</Text>

                  <View style={localStyles.noticeFooter}>
                    <Text style={localStyles.noticeTimestamp}>{prettyDate(item.created_at)}</Text>
                    {!isRead && (
                      <Action
                        label="Mark as Read"
                        compact
                        secondary
                        busy={busy === item._id}
                        onPress={() => void markRead(item._id)}
                      />
                    )}
                  </View>
                </Panel>
              );
            })}
          </View>
        ) : (
          <Empty
            title="No Notifications"
            detail="Your inbox is clear. New clinical updates and appointment alerts will appear here."
          />
        )}
      </LoadState>

      <InlineError message={error} />
      <Action label="Refresh Inbox" secondary onPress={() => void list.reload()} />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  noticeCard: {
    padding: 16,
    gap: 8,
  },
  noticeHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  titleRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 8,
    flex: 1,
  },
  unreadIndicator: {
    width: 8,
    height: 8,
    borderRadius: radius.full,
  },
  noticeTitle: {
    fontFamily: typography.font,
    fontSize: 15,
    fontWeight: '700',
    color: color.ink,
    flex: 1,
  },
  noticeBody: {
    fontFamily: typography.font,
    fontSize: 14,
    color: color.inkSecondary,
    lineHeight: 20,
    marginTop: 2,
  },
  noticeFooter: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingTop: 8,
    borderTopWidth: 1,
    borderTopColor: color.divider,
    marginTop: 4,
  },
  noticeTimestamp: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
  },
});
