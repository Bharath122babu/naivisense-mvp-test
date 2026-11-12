import React, { useState } from 'react';
import { Animated, Pressable, StyleSheet, Text, View } from 'react-native';
import { useAnimatedProgress } from '../../motion/hooks';
import { borders, colors, motion, radius, space, typography, typographyStyles } from '../../theme/tokens';
import type { AssessmentDomainComparisonRow } from '../child/helpers';
import { DOMAIN_SCORING_EXPLANATIONS } from './analyticsSpecs';
import { Tag } from '../Ui';
import { Icon } from '../Icons';

export interface DomainBarChartProps {
  rows: AssessmentDomainComparisonRow[];
  showUnmeasured?: boolean;
  onSelectDomain?: (row: AssessmentDomainComparisonRow) => void;
  previousLabel?: string;
}

function DomainBarTrack({
  pct,
  prevPct,
  fillColor,
}: {
  pct: number;
  prevPct: number | null;
  fillColor: string;
}) {
  const [trackWidth, setTrackWidth] = useState(0);
  const { progressAnim, prefersReducedMotion } = useAnimatedProgress(pct, {
    durationMs: motion.duration.chart,
    initialFrom: 'zero',
  });

  return (
    <View style={localStyles.trackOuter}>
      <View
        style={localStyles.track}
        onLayout={(e) => {
          const w = e.nativeEvent.layout.width;
          if (w > 0 && Math.abs(w - trackWidth) > 0.5) {
            setTrackWidth(w);
          }
        }}
      >
        {trackWidth > 0 && !prefersReducedMotion ? (
          <Animated.View
            style={[
              localStyles.fill,
              {
                width: trackWidth,
                backgroundColor: fillColor,
                transform: [
                  {
                    translateX: progressAnim.interpolate({
                      inputRange: [0, 1],
                      outputRange: [-trackWidth / 2, 0],
                    }),
                  },
                  { scaleX: progressAnim },
                ],
              },
            ]}
          />
        ) : (
          <View
            style={[
              localStyles.fill,
              { width: `${pct}%`, backgroundColor: fillColor },
            ]}
          />
        )}
      </View>
      {prevPct !== null ? (
        <View
          style={[localStyles.prevMarker, { left: `${prevPct}%` }]}
          pointerEvents="none"
        />
      ) : null}
    </View>
  );
}

/**
 * Interactive 15-domain clinical bar comparison chart.
 * Preserves null/unmeasured distinctions (never coerces missing scores to 0)
 * and optionally displays a reference tick mark for the prior evaluation.
 */
export function DomainBarChart({
  rows,
  showUnmeasured = false,
  onSelectDomain,
  previousLabel = 'Prev',
}: DomainBarChartProps) {
  const visibleRows = showUnmeasured
    ? rows
    : rows.filter((r) => r.latestPct !== null || r.previousPct !== null);

  if (visibleRows.length === 0) {
    return null;
  }

  return (
    <View style={localStyles.list}>
      {visibleRows.map((row) => {
        const hasCurrent = row.latestPct !== null;
        const hasPrev = row.previousPct !== null;
        const pct = hasCurrent ? Math.min(100, Math.max(0, row.latestPct!)) : 0;
        const prevPct = hasPrev ? Math.min(100, Math.max(0, row.previousPct!)) : null;
        const fillColor = !hasCurrent
          ? colors.border
          : pct >= 70
            ? colors.accent
            : pct >= 40
              ? colors.primary
              : colors.warning;
        const typeMeta = DOMAIN_SCORING_EXPLANATIONS[row.type];

        const content = (
          <View style={localStyles.rowCard}>
            <View style={localStyles.topLine}>
              <View style={localStyles.titleGroup}>
                <Text style={localStyles.domainTitle} numberOfLines={2}>
                  {row.title}
                </Text>
                <Text style={localStyles.domainTypeCaption}>{typeMeta.badge}</Text>
              </View>

              <View style={localStyles.scoreCluster}>
                <Text style={[localStyles.scoreText, !hasCurrent && localStyles.scoreMuted]}>
                  {hasCurrent ? `${row.latestPct}%` : 'Not measured'}
                </Text>
                {row.delta !== null ? (
                  <Tag tone={row.delta >= 0 ? 'green' : 'amber'} size="compact">
                    {row.delta >= 0 ? `+${row.delta}%` : `${row.delta}%`}
                  </Tag>
                ) : null}
                {onSelectDomain ? (
                  <Icon name="chevron-right" size={14} color={colors.textMuted} />
                ) : null}
              </View>
            </View>

            {hasCurrent ? (
              <DomainBarTrack pct={pct} prevPct={prevPct} fillColor={fillColor} />
            ) : null}

            {hasPrev ? (
              <Text style={localStyles.prevCaption}>
                {previousLabel}: {row.previousPct}%
                {!hasCurrent ? ' (not evaluated in this record)' : ''}
              </Text>
            ) : null}
          </View>
        );

        if (onSelectDomain) {
          return (
            <Pressable
              key={row.key}
              accessibilityRole="button"
              accessibilityLabel={`Inspect ${row.title}${hasCurrent ? `: ${row.latestPct}%` : ': Not measured'}`}
              onPress={() => onSelectDomain(row)}
              style={({ pressed }) => [pressed && localStyles.rowPressed]}
            >
              {content}
            </Pressable>
          );
        }

        return <React.Fragment key={row.key}>{content}</React.Fragment>;
      })}
    </View>
  );
}

const localStyles = StyleSheet.create({
  list: {
    gap: space.sm,
  },
  rowCard: {
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    paddingHorizontal: space.sm,
    paddingVertical: space.sm,
    gap: 6,
  },
  rowPressed: {
    opacity: 0.82,
  },
  topLine: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
  },
  titleGroup: {
    flex: 1,
    minWidth: 0,
  },
  domainTitle: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
  },
  domainTypeCaption: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textMuted,
  },
  scoreCluster: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    flexShrink: 0,
  },
  scoreText: {
    ...typographyStyles.clinicalData,
    fontSize: typography.size.small,
    color: colors.primary,
  },
  scoreMuted: {
    color: colors.textMuted,
    fontWeight: typography.weight.medium,
  },
  trackOuter: {
    position: 'relative',
    justifyContent: 'center',
    height: 12,
  },
  track: {
    height: 8,
    borderRadius: radius.full,
    backgroundColor: colors.surface,
    borderWidth: borders.hairline,
    borderColor: colors.border,
    overflow: 'hidden',
  },
  fill: {
    height: '100%',
    borderRadius: radius.full,
  },
  prevMarker: {
    position: 'absolute',
    width: 3,
    height: 12,
    borderRadius: radius.full,
    backgroundColor: colors.textPrimary,
    marginLeft: -1.5,
  },
  prevCaption: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textMuted,
  },
});
