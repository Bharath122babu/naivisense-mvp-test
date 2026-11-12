import React from 'react';
import { StyleSheet, View } from 'react-native';
import { SkeletonPlaceholder } from '../Ui';
import { space } from '../../theme/tokens';

/**
 * Calm layout-matched loading placeholder displayed during initial dashboard fetch.
 */
export function DashboardSkeleton() {
  return (
    <View style={localStyles.container}>
      <View style={localStyles.headerBlock}>
        <SkeletonPlaceholder width="38%" height={12} />
        <SkeletonPlaceholder width="64%" height={24} />
        <SkeletonPlaceholder width="82%" height={14} />
      </View>

      <View style={localStyles.metricsRow}>
        <View style={localStyles.metricBox}>
          <SkeletonPlaceholder variant="card" />
        </View>
        <View style={localStyles.metricBox}>
          <SkeletonPlaceholder variant="card" />
        </View>
      </View>

      <View style={localStyles.stack}>
        <SkeletonPlaceholder variant="card" />
        <SkeletonPlaceholder variant="card" />
        <SkeletonPlaceholder variant="card" />
      </View>
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    paddingVertical: space.xs,
    gap: space.md,
  },
  headerBlock: {
    gap: space.xs,
    paddingBottom: space.md,
  },
  metricsRow: {
    flexDirection: 'row',
    gap: space.md,
  },
  metricBox: {
    flex: 1,
  },
  stack: {
    gap: space.md,
  },
});
