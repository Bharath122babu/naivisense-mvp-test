import React from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import type { Notice, Role } from '../../data/domain';
import { prettyDate } from '../../data/domain';
import { borders, colors, space, typography, typographyStyles } from '../../theme/tokens';
import { Button, Card, Tag } from '../Ui';
import { NotificationCategory } from './NotificationCategory';
import { UnreadIndicator } from './UnreadIndicator';
import {
  isNotificationRead,
  resolveNotificationTarget,
  type NotificationDeepLinkTarget,
} from './notificationSpecs';

export interface NotificationItemProps {
  notice: Notice;
  role?: Role | string;
  marking?: boolean;
  onMarkRead: (id: string) => void;
  onOpenTarget?: (notice: Notice, target: NotificationDeepLinkTarget) => void;
}

export function NotificationItem({
  notice,
  role,
  marking = false,
  onMarkRead,
  onOpenTarget,
}: NotificationItemProps) {
  const isRead = isNotificationRead(notice);
  const unread = !isRead;
  const target = resolveNotificationTarget(notice, role);

  const summaryContent = (
    <View style={localStyles.summaryBlock}>
      <View style={localStyles.headerRow}>
        <View style={localStyles.categoryGroup}>
          <UnreadIndicator unread={unread} />
          <NotificationCategory notice={notice} />
        </View>
        <Tag tone={unread ? 'teal' : 'neutral'} size="compact">
          {unread ? 'Unread' : 'Read'}
        </Tag>
      </View>

      <Text style={[localStyles.title, isRead && localStyles.titleRead]}>
        {notice.title || 'Centre Update'}
      </Text>

      {notice.body || notice.message ? (
        <Text style={localStyles.body}>{notice.body || notice.message}</Text>
      ) : null}
    </View>
  );

  return (
    <Card variant="standard" style={[localStyles.card, unread && localStyles.cardUnread]}>
      {target && onOpenTarget ? (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={notice.title || 'Open notification'}
          onPress={() => onOpenTarget(notice, target)}
          style={({ pressed }) => [pressed && localStyles.pressed]}
        >
          {summaryContent}
        </Pressable>
      ) : (
        summaryContent
      )}

      <View style={localStyles.footerRow}>
        <Text style={localStyles.timestamp}>{prettyDate(notice.created_at)}</Text>
        <View style={localStyles.actionsRow}>
          {unread ? (
            <Button
              label="Mark Read"
              variant="outline"
              size="small"
              leadingIcon="check"
              fullWidth={false}
              loading={marking}
              onPress={() => onMarkRead(notice._id)}
            />
          ) : null}
          {target && onOpenTarget ? (
            <Button
              label={target.actionLabel}
              variant="secondary"
              size="small"
              leadingIcon="chevron-right"
              fullWidth={false}
              onPress={() => onOpenTarget(notice, target)}
            />
          ) : null}
        </View>
      </View>
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    gap: space.sm,
  },
  summaryBlock: {
    gap: space.xs,
  },
  pressed: {
    opacity: 0.78,
  },
  cardUnread: {
    borderLeftWidth: borders.thick + 1,
    borderLeftColor: colors.accent,
  },
  headerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
  },
  categoryGroup: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    flex: 1,
    minWidth: 0,
  },
  title: {
    ...typographyStyles.cardTitle,
    color: colors.textPrimary,
  },
  titleRead: {
    color: colors.textSecondary,
  },
  body: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
  },
  footerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    flexWrap: 'wrap',
    gap: space.sm,
    paddingTop: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
  timestamp: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textSubtle,
  },
  actionsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
});
