import React, { useEffect, useRef, useState } from 'react';
import { Animated, Easing, Pressable, StyleSheet, Text, View } from 'react-native';
import Svg, { Circle, Line, Path, Text as SvgText } from 'react-native-svg';
import { useScreenEntrance } from '../../motion/hooks';
import { borders, colors, motion, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { Card, Tag } from '../Ui';

export interface TrendChartPoint {
  id: string;
  shortLabel: string;
  fullLabel: string;
  value: number;
  meta?: string;
}

export interface InteractiveTrendChartProps {
  title: string;
  subtitle?: string;
  points: TrendChartPoint[];
  minValue?: number;
  maxValue?: number;
  unit?: string;
  decimals?: number;
  strokeColor?: string;
  scaleNote?: string;
  highlightPointId?: string;
  emptyTitle?: string;
  emptyDetail?: string;
}

/**
 * Accessible, responsive clinical SVG trend chart scaling cleanly down to 320px viewports.
 * Supports tap-to-inspect data point chips synced with the highlighted SVG marker ring
 * and separates single-point baselines from multi-point trajectories.
 */
export function InteractiveTrendChart({
  title,
  subtitle,
  points,
  minValue = 0,
  maxValue = 100,
  unit = '%',
  decimals = 0,
  strokeColor = colors.primary,
  scaleNote,
  highlightPointId,
  emptyTitle = 'Trend Pending Second Recording',
  emptyDetail = 'At least two completed measurements are required to display a directional trend.',
}: InteractiveTrendChartProps) {
  const [selectedIndex, setSelectedIndex] = useState<number>(() => Math.max(0, points.length - 1));
  const { animatedStyle: chartRevealStyle, prefersReducedMotion } = useScreenEntrance(true);
  const inspectorOpacity = useRef(new Animated.Value(1)).current;

  useEffect(() => {
    if (points.length === 0) return;
    if (highlightPointId) {
      const idx = points.findIndex((p) => p.id === highlightPointId);
      if (idx >= 0) {
        setSelectedIndex(idx);
        return;
      }
    }
    setSelectedIndex(points.length - 1);
  }, [points, highlightPointId]);

  useEffect(() => {
    if (prefersReducedMotion || points.length < 2) {
      inspectorOpacity.setValue(1);
      return;
    }
    inspectorOpacity.setValue(0.68);
    const anim = Animated.timing(inspectorOpacity, {
      toValue: 1,
      duration: motion.duration.fast,
      easing: Easing.bezier(...motion.easing.bezier.decelerate),
      useNativeDriver: true,
    });
    anim.start();
    return () => {
      anim.stop();
    };
  }, [selectedIndex, prefersReducedMotion, points.length, inspectorOpacity]);

  const formatVal = (val: number) =>
    decimals > 0 ? val.toFixed(decimals) : String(Math.round(val));

  if (points.length < 2) {
    const single = points[0];
    return (
      <Card variant="information" style={localStyles.card}>
        <View style={localStyles.headerRow}>
          <View style={localStyles.titleCol}>
            <Text style={localStyles.title}>{title}</Text>
            {subtitle ? <Text style={localStyles.subtitle}>{subtitle}</Text> : null}
          </View>
          {single ? (
            <Tag tone="teal" size="compact">
              {formatVal(single.value)}
              {unit}
            </Tag>
          ) : null}
        </View>
        {single ? (
          <View style={localStyles.singleBaselineBox}>
            <Text style={localStyles.singleBaselineTitle}>
              Baseline recorded on {single.fullLabel}
            </Text>
            {single.meta ? (
              <Text style={localStyles.singleBaselineMeta}>{single.meta}</Text>
            ) : null}
            <Text style={localStyles.singleBaselineHint}>{emptyDetail}</Text>
          </View>
        ) : (
          <View style={localStyles.singleBaselineBox}>
            <Text style={localStyles.singleBaselineTitle}>{emptyTitle}</Text>
            <Text style={localStyles.singleBaselineHint}>{emptyDetail}</Text>
          </View>
        )}
      </Card>
    );
  }

  const safeIdx = Math.min(Math.max(0, selectedIndex), points.length - 1);
  const activePoint = points[safeIdx]!;
  const firstVal = points[0]!.value;
  const lastVal = points[points.length - 1]!.value;
  const delta = lastVal - firstVal;
  const formattedDelta =
    decimals > 0
      ? `${delta >= 0 ? '+' : ''}${delta.toFixed(decimals)}${unit.trim() === '%' ? '%' : ''}`
      : `${delta >= 0 ? '+' : ''}${Math.round(delta)}${unit.trim() === '%' ? '%' : ''}`;

  const svgWidth = 320;
  const svgHeight = 144;
  const padLeft = 32;
  const padRight = 18;
  const padTop = 18;
  const padBottom = 26;
  const plotW = svgWidth - padLeft - padRight;
  const plotH = svgHeight - padTop - padBottom;
  const span = Math.max(1, maxValue - minValue);

  const coords = points.map((pt, idx) => {
    const x =
      points.length === 1
        ? padLeft + plotW / 2
        : padLeft + (idx / (points.length - 1)) * plotW;
    const norm = (pt.value - minValue) / span;
    const y = padTop + plotH - Math.min(1, Math.max(0, norm)) * plotH;
    return { x, y, pt, idx };
  });

  let pathD = `M ${coords[0]!.x} ${coords[0]!.y}`;
  for (let i = 1; i < coords.length; i++) {
    const prev = coords[i - 1]!;
    const curr = coords[i]!;
    const midX = (prev.x + curr.x) / 2;
    pathD += ` C ${midX} ${prev.y}, ${midX} ${curr.y}, ${curr.x} ${curr.y}`;
  }

  const gridValues = [minValue, (minValue + maxValue) / 2, maxValue];
  const maxXLabels = 5;
  const labelStep = points.length <= maxXLabels ? 1 : Math.ceil(points.length / maxXLabels);

  return (
    <Card variant="standard" style={localStyles.card}>
      <View style={localStyles.headerRow}>
        <View style={localStyles.titleCol}>
          <Text style={localStyles.title}>{title}</Text>
          {subtitle ? <Text style={localStyles.subtitle}>{subtitle}</Text> : null}
        </View>
        <Tag tone={delta >= 0 ? 'green' : 'amber'} size="compact">
          {formattedDelta}
        </Tag>
      </View>

      {/* Active Point Readout Banner */}
      <Animated.View
        style={[
          localStyles.inspectorRow,
          !prefersReducedMotion && { opacity: inspectorOpacity },
        ]}
      >
        <View style={localStyles.inspectorLeft}>
          <Text style={localStyles.inspectorDate}>{activePoint.fullLabel}</Text>
          {activePoint.meta ? (
            <Text style={localStyles.inspectorMeta} numberOfLines={1}>
              {activePoint.meta}
            </Text>
          ) : null}
        </View>
        <Text style={[localStyles.inspectorValue, { color: strokeColor }]}>
          {formatVal(activePoint.value)}
          {unit}
        </Text>
      </Animated.View>

      <Animated.View style={[localStyles.chartContainer, chartRevealStyle]}>
        <Svg
          width="100%"
          height={svgHeight}
          viewBox={`0 0 ${svgWidth} ${svgHeight}`}
          accessibilityRole="image"
          accessibilityLabel={`${title} chart showing ${points.length} data points`}
        >
          {gridValues.map((gv) => {
            const y = padTop + plotH - ((gv - minValue) / span) * plotH;
            return (
              <React.Fragment key={gv}>
                <Line
                  x1={padLeft}
                  y1={y}
                  x2={svgWidth - padRight}
                  y2={y}
                  stroke={colors.borderSubtle}
                  strokeWidth={1}
                  strokeDasharray="3 3"
                />
                <SvgText
                  x={padLeft - 6}
                  y={y + 3}
                  fontSize={typography.size.tiny}
                  fill={colors.textMuted}
                  textAnchor="end"
                >
                  {decimals > 0 && gv % 1 !== 0 ? gv.toFixed(1) : String(Math.round(gv))}
                </SvgText>
              </React.Fragment>
            );
          })}

          <Path
            d={pathD}
            fill="none"
            stroke={strokeColor}
            strokeWidth={2.5}
            strokeLinecap="round"
          />

          {coords.map(({ x, y, pt, idx }) => {
            const isSelected = idx === safeIdx;
            const showLabel =
              idx === 0 || idx === coords.length - 1 || idx === safeIdx || idx % labelStep === 0;
            return (
              <React.Fragment key={pt.id}>
                {isSelected ? (
                  <Circle
                    cx={x}
                    cy={y}
                    r={8}
                    fill={colors.primaryPale}
                    stroke={strokeColor}
                    strokeWidth={1.5}
                  />
                ) : null}
                <Circle
                  cx={x}
                  cy={y}
                  r={isSelected ? 4.5 : 3.5}
                  fill={isSelected ? strokeColor : colors.surface}
                  stroke={strokeColor}
                  strokeWidth={2}
                />
                {showLabel ? (
                  <SvgText
                    x={x}
                    y={svgHeight - 6}
                    fontSize={typography.size.tiny}
                    fill={isSelected ? colors.primary : colors.textMuted}
                    fontWeight={isSelected ? typography.weight.bold : typography.weight.medium}
                    textAnchor="middle"
                  >
                    {pt.shortLabel}
                  </SvgText>
                ) : null}
              </React.Fragment>
            );
          })}
        </Svg>

        <View style={localStyles.hitOverlay} pointerEvents="box-none">
          {coords.map(({ x, pt, idx }) => {
            const leftPct = Math.max(0, Math.min(92, (x / svgWidth) * 100 - 4));
            return (
              <Pressable
                key={`hit-${pt.id}`}
                accessibilityRole="button"
                accessibilityLabel={`Select ${pt.fullLabel}: ${formatVal(pt.value)}${unit}`}
                onPress={() => setSelectedIndex(idx)}
                style={[localStyles.hitTarget, { left: `${leftPct}%` }]}
              />
            );
          })}
        </View>
      </Animated.View>

      {/* Accessible Interactive Point Selector Pills */}
      <View style={localStyles.selectorStrip}>
        {points.slice(-8).map((pt) => {
          const idx = points.findIndex((p) => p.id === pt.id);
          const isSelected = idx === safeIdx;
          return (
            <Pressable
              key={pt.id}
              accessibilityRole="button"
              accessibilityState={{ selected: isSelected }}
              accessibilityLabel={`Inspect ${pt.fullLabel}: ${formatVal(pt.value)}${unit}`}
              onPress={() => setSelectedIndex(idx)}
              style={[localStyles.pointChip, isSelected && localStyles.pointChipSelected]}
            >
              <Text
                style={[localStyles.pointChipDate, isSelected && localStyles.pointChipTextSelected]}
              >
                {pt.shortLabel}
              </Text>
              <Text
                style={[localStyles.pointChipVal, isSelected && localStyles.pointChipTextSelected]}
              >
                {formatVal(pt.value)}
              </Text>
            </Pressable>
          );
        })}
      </View>

      {scaleNote ? <Text style={localStyles.scaleNote}>{scaleNote}</Text> : null}
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    marginBottom: space.md,
    gap: space.xs,
  },
  headerRow: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    justifyContent: 'space-between',
    gap: space.sm,
  },
  titleCol: {
    flex: 1,
    minWidth: 0,
  },
  title: {
    ...typographyStyles.cardTitle,
  },
  subtitle: {
    ...typographyStyles.caption,
    color: colors.textMuted,
    marginTop: 2,
  },
  inspectorRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
  },
  inspectorLeft: {
    flex: 1,
    minWidth: 0,
  },
  inspectorDate: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
  },
  inspectorMeta: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textMuted,
  },
  inspectorValue: {
    ...typographyStyles.numericData,
    fontSize: typography.size.titleSm,
  },
  chartContainer: {
    position: 'relative',
    width: '100%',
  },
  hitOverlay: {
    position: 'absolute',
    top: 0,
    right: 0,
    bottom: 0,
    left: 0,
  },
  hitTarget: {
    position: 'absolute',
    top: 0,
    bottom: 18,
    width: '8%',
    minWidth: 24,
  },
  selectorStrip: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 6,
    marginTop: space.xxs,
  },
  pointChip: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 4,
    paddingHorizontal: space.xs,
    paddingVertical: 5,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surface,
    minHeight: 30,
  },
  pointChipSelected: {
    borderColor: colors.primary,
    backgroundColor: colors.primaryPale,
  },
  pointChipDate: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textSecondary,
  },
  pointChipVal: {
    ...typographyStyles.clinicalData,
    fontSize: typography.size.tiny,
    color: colors.textPrimary,
  },
  pointChipTextSelected: {
    color: colors.primary,
    fontWeight: typography.weight.bold,
  },
  scaleNote: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textMuted,
    marginTop: 2,
  },
  singleBaselineBox: {
    backgroundColor: colors.surface,
    borderRadius: radius.md,
    padding: space.sm,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    gap: 3,
  },
  singleBaselineTitle: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
  },
  singleBaselineMeta: {
    ...typographyStyles.caption,
    color: colors.primary,
  },
  singleBaselineHint: {
    ...typographyStyles.caption,
    color: colors.textMuted,
  },
});
