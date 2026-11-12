import React from 'react';
import { StyleSheet, View } from 'react-native';
import { colors, radius } from '../../theme/tokens';

export interface UnreadIndicatorProps {
  unread: boolean;
}

export function UnreadIndicator({ unread }: UnreadIndicatorProps) {
  return (
    <View
      accessibilityLabel={unread ? 'Unread notification' : 'Read notification'}
      style={[localStyles.dot, unread ? localStyles.dotUnread : localStyles.dotRead]}
    />
  );
}

const localStyles = StyleSheet.create({
  dot: {
    width: 10,
    height: 10,
    borderRadius: radius.full,
    flexShrink: 0,
  },
  dotUnread: {
    backgroundColor: colors.accent,
  },
  dotRead: {
    backgroundColor: colors.borderSubtle,
  },
});
