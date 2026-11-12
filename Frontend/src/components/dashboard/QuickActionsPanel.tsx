import React from 'react';
import { StyleSheet, View } from 'react-native';
import { Card, RecordRow } from '../Ui';
import type { IconName } from '../Icons';
import { layout } from '../../theme/tokens';

export interface QuickActionItem {
  key: string;
  title: string;
  description?: string;
  right?: string;
  icon: IconName;
  onPress: () => void;
}

/**
 * Clean grouped navigation & workflow launchpad inside a bordered surface card.
 */
export function QuickActionsPanel({ actions }: { actions: QuickActionItem[] }) {
  if (!actions.length) return null;

  return (
    <Card padding="none" style={localStyles.card}>
      <View style={localStyles.inner}>
        {actions.map((action) => (
          <RecordRow
            key={action.key}
            title={action.title}
            description={action.description}
            right={action.right}
            icon={action.icon}
            onPress={action.onPress}
          />
        ))}
      </View>
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    overflow: 'hidden',
  },
  inner: {
    paddingHorizontal: layout.cardPaddingCompact,
  },
});
