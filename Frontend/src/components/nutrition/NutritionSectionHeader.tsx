import React from 'react';
import { StyleSheet, View } from 'react-native';
import { SectionHeader } from '../Ui';
import type { IconName } from '../iconNames';
import { Icon } from '../Icons';
import { colors, space } from '../../theme/tokens';

export interface NutritionSectionHeaderProps {
  title: string;
  count?: number;
  icon?: IconName;
  action?: React.ReactNode;
  actionLabel?: string;
  onAction?: () => void;
}

export function NutritionSectionHeader({
  title,
  count,
  icon = 'diet',
  action,
  actionLabel,
  onAction,
}: NutritionSectionHeaderProps) {
  return (
    <View style={localStyles.row}>
      <View style={localStyles.iconBadge}>
        <Icon name={icon} size={15} color={colors.accent} />
      </View>
      <View style={localStyles.headerFill}>
        <SectionHeader
          title={title}
          count={count}
          actionLabel={actionLabel}
          onAction={onAction}
          style={{ marginBottom: 0 }}
        />
      </View>
      {action ? <View style={localStyles.actionSlot}>{action}</View> : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    marginBottom: space.xs,
  },
  iconBadge: {
    width: 26,
    height: 26,
    borderRadius: space.sm,
    backgroundColor: colors.surfaceSoftTeal,
    alignItems: 'center',
    justifyContent: 'center',
  },
  headerFill: {
    flex: 1,
    minWidth: 0,
  },
  actionSlot: {
    flexShrink: 0,
  },
});
