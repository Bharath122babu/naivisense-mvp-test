import React from 'react';
import { StyleSheet, Text, View, useWindowDimensions } from 'react-native';
import { useAnimatedCount } from '../../motion/hooks';
import { Card } from '../Ui';
import { Icon, type IconName } from '../Icons';
import { colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { chunkArray, resolveMetricGridCols, type DashboardTone } from '../dashboards/helpers';

export interface DashboardMetricItem {
  key: string;
  label: string;
  value: string | number;
  icon: IconName;
  tone?: DashboardTone;
  hint?: string;
  onPress?: () => void;
}

const TONE_PALETTE: Record<DashboardTone, { fg: string; bg: string }> = {
  blue: { fg: colors.primary, bg: colors.primaryPale },
  teal: { fg: colors.accent, bg: colors.accentPale },
  green: { fg: colors.success, bg: colors.successPale },
  amber: { fg: colors.warning, bg: colors.warningPale },
  red: { fg: colors.error, bg: colors.errorPale },
  purple: { fg: colors.clinicalCategory, bg: colors.clinicalCategoryPale },
  neutral: { fg: colors.textSecondary, bg: colors.surfaceSecondary },
};

function MetricCell({
  item,
  loading,
}: {
  item: DashboardMetricItem;
  loading: boolean;
}) {
  const palette = TONE_PALETTE[item.tone ?? 'blue'];
  const isIntegerCount =
    !loading && typeof item.value === 'number' && Number.isInteger(item.value);
  const animatedCount = useAnimatedCount(isIntegerCount ? Number(item.value) : null, isIntegerCount);
  const displayValue = loading
    ? '—'
    : isIntegerCount && animatedCount !== null
      ? animatedCount
      : item.value;

  return (
    <View style={localStyles.cell}>
      <Card
        variant={item.onPress ? 'interactive' : 'metric'}
        padding="compact"
        onPress={item.onPress}
        accessibilityLabel={`${item.label}: ${loading ? 'loading' : item.value}`}
        style={localStyles.card}
      >
        <View style={localStyles.cardTop}>
          <View style={[localStyles.iconBox, { backgroundColor: palette.bg }]}>
            <Icon name={item.icon} size={17} color={palette.fg} />
          </View>
          {item.hint ? (
            <Text style={localStyles.hint} numberOfLines={1}>
              {item.hint}
            </Text>
          ) : null}
        </View>
        <Text style={localStyles.value} numberOfLines={1}>
          {displayValue}
        </Text>
        <Text style={localStyles.label} numberOfLines={2}>
          {item.label}
        </Text>
      </Card>
    </View>
  );
}

/**
 * Responsive row-chunked KPI grid using Step 02 Cards.
 * Avoids awkward orphan widths, smoothly transitions aggregate integer counts,
 * and prevents horizontal overflow down to 320px viewports.
 */
export function DashboardMetricGrid({
  items,
  loading = false,
}: {
  items: DashboardMetricItem[];
  loading?: boolean;
}) {
  const { width } = useWindowDimensions();
  const cols = resolveMetricGridCols(width, items.length);
  const rows = chunkArray(items, cols);

  return (
    <View style={localStyles.grid}>
      {rows.map((row, rowIndex) => (
        <View key={rowIndex} style={localStyles.row}>
          {row.map((item) => (
            <MetricCell key={item.key} item={item} loading={loading} />
          ))}
          {row.length < cols
            ? Array.from({ length: cols - row.length }).map((_, fillerIdx) => (
                <View key={`filler-${fillerIdx}`} style={localStyles.cell} />
              ))
            : null}
        </View>
      ))}
    </View>
  );
}

const localStyles = StyleSheet.create({
  grid: {
    gap: space.md,
    marginBottom: space.md,
  },
  row: {
    flexDirection: 'row',
    gap: space.md,
  },
  cell: {
    flex: 1,
    minWidth: 0,
  },
  card: {
    marginBottom: 0,
    flex: 1,
    justifyContent: 'space-between',
  },
  cardTop: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.xs,
    marginBottom: space.sm,
  },
  iconBox: {
    width: 34,
    height: 34,
    borderRadius: radius.sm,
    justifyContent: 'center',
    alignItems: 'center',
  },
  hint: {
    ...typographyStyles.caption,
    fontSize: 11,
    color: colors.textMuted,
    flexShrink: 1,
    textAlign: 'right',
  },
  value: {
    ...typographyStyles.numericData,
    fontSize: 22,
    lineHeight: 28,
    color: colors.primary,
  },
  label: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    fontWeight: typography.weight.medium,
    marginTop: 2,
  },
});
