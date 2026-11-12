import React from 'react';
import { StyleSheet, View } from 'react-native';
import { space } from '../../theme/tokens';
import { Button, EmptyState } from '../Ui';
import type { IconName } from '../iconNames';

export interface MediaEmptyStateProps {
  title: string;
  detail: string;
  icon?: IconName;
  actionLabel?: string;
  onAction?: () => void;
}

export function MediaEmptyState({
  title,
  detail,
  icon = 'video',
  actionLabel,
  onAction,
}: MediaEmptyStateProps) {
  return (
    <View style={localStyles.wrap}>
      <EmptyState title={title} detail={detail} icon={icon} />
      {actionLabel && onAction ? (
        <View style={localStyles.ctaRow}>
          <Button
            label={actionLabel}
            variant="primary"
            size="small"
            leadingIcon="plus"
            fullWidth={false}
            onPress={onAction}
          />
        </View>
      ) : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  wrap: {
    gap: space.sm,
  },
  ctaRow: {
    alignItems: 'center',
  },
});
