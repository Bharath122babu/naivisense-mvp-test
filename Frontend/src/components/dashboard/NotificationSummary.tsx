import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { Card, Tag } from '../Ui';
import type { Notice } from '../../data/domain';
import { colors, space, typographyStyles } from '../../theme/tokens';
import { unreadNotifications } from '../dashboards/helpers';

/**
 * Calm unread alerts summary card linking directly to the Notifications inbox.
 */
export function NotificationSummary({
  notices,
  onOpenInbox,
}: {
  notices: Notice[] | null | undefined;
  onOpenInbox: () => void;
}) {
  const unread = unreadNotifications(notices);
  if (!unread.length) return null;

  const latest = unread[0]!;
  const latestText = latest.title || latest.message || latest.body || 'New clinical update received.';

  return (
    <Card
      variant="information"
      leadingIcon="bell"
      eyebrow="Notifications"
      title={`${unread.length} Unread Update${unread.length > 1 ? 's' : ''}`}
      trailing={
        <Tag tone="blue" size="compact">
          Open Inbox
        </Tag>
      }
      onPress={onOpenInbox}
      padding="compact"
      style={localStyles.card}
    >
      <View style={localStyles.previewWrap}>
        <Text style={localStyles.previewText} numberOfLines={2}>
          {latestText}
        </Text>
      </View>
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    marginBottom: space.md,
  },
  previewWrap: {
    marginTop: 2,
  },
  previewText: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
  },
});
