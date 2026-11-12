import React, { useState } from 'react';
import { StyleSheet, View, useWindowDimensions } from 'react-native';
import { layout, space } from '../../theme/tokens';

/**
 * Adaptive two-column clinical dashboard container.
 * Stacks vertically on phones/compact panes and switches to a calm 58/42 split
 * only when the actual inner content width is at least `680px` so tablet sidebars never cramp cards.
 */
export function DashboardTwoColumn({
  primary,
  secondary,
}: {
  primary: React.ReactNode;
  secondary?: React.ReactNode;
}) {
  const { width } = useWindowDimensions();
  const [measuredWidth, setMeasuredWidth] = useState<number | null>(null);

  if (!secondary) {
    return <View style={localStyles.column}>{primary}</View>;
  }

  const estimatedContentWidth =
    width >= layout.tabletBreakpoint
      ? Math.max(0, width - layout.sidebarWidth - layout.screenPaddingHorizontal * 2)
      : width;
  const effectiveWidth = measuredWidth ?? estimatedContentWidth;
  const isTwoCol = effectiveWidth >= 680;

  return (
    <View
      onLayout={(e) => {
        const w = Math.round(e.nativeEvent.layout.width);
        if (w > 0 && w !== measuredWidth) {
          setMeasuredWidth(w);
        }
      }}
      style={isTwoCol ? localStyles.twoColRow : localStyles.singleColStack}
    >
      <View style={isTwoCol ? localStyles.primaryCol : localStyles.column}>{primary}</View>
      <View style={isTwoCol ? localStyles.secondaryCol : localStyles.column}>{secondary}</View>
    </View>
  );
}

const localStyles = StyleSheet.create({
  singleColStack: {
    gap: space.sm,
  },
  twoColRow: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: space.xl,
  },
  column: {
    minWidth: 0,
  },
  primaryCol: {
    flex: 7,
    minWidth: 0,
  },
  secondaryCol: {
    flex: 5,
    minWidth: 0,
  },
});
