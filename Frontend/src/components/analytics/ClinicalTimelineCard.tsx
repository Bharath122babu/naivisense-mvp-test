import React, { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import type { TimelineCategory, TimelineEntry } from './analyticsSpecs';
import { Card, EmptyState, Tag } from '../Ui';
import { Icon } from '../Icons';

const FILTER_OPTIONS: readonly { key: TimelineCategory; label: string }[] = [
  { key: 'all', label: 'All' },
  { key: 'assessment', label: 'Assessments' },
  { key: 'session', label: 'Sessions' },
  { key: 'goal', label: 'Goals' },
  { key: 'review', label: 'Observations' },
];

export interface ClinicalTimelineCardProps {
  entries: TimelineEntry[];
  onOpenRoute?: (target: { pathname: '/(app)/session/[id]' | '/(app)/assessment/[id]'; id: string }) => void;
  maxItems?: number;
}

/**
 * Chronological clinical & care timeline merging verified assessments, completed sessions,
 * developmental goals, and clinical observations filtered cleanly by category.
 */
export function ClinicalTimelineCard({
  entries,
  onOpenRoute,
  maxItems = 12,
}: ClinicalTimelineCardProps) {
  const [category, setCategory] = useState<TimelineCategory>('all');
  const [showAll, setShowAll] = useState(false);

  const filtered = useMemo(
    () =>
      category === 'all'
        ? entries
        : entries.filter((item) => item.category === category),
    [entries, category]
  );

  const displayed = showAll ? filtered : filtered.slice(0, maxItems);

  return (
    <Card variant="standard" style={localStyles.card}>
      <View style={localStyles.filterRow}>
        {FILTER_OPTIONS.map((opt) => {
          const selected = opt.key === category;
          const count =
            opt.key === 'all'
              ? entries.length
              : entries.filter((e) => e.category === opt.key).length;
          if (opt.key !== 'all' && count === 0) return null;
          return (
            <Pressable
              key={opt.key}
              accessibilityRole="button"
              accessibilityState={{ selected }}
              onPress={() => setCategory(opt.key)}
              style={[localStyles.filterChip, selected && localStyles.filterChipSelected]}
            >
              <Text style={[localStyles.filterText, selected && localStyles.filterTextSelected]}>
                {opt.label} ({count})
              </Text>
            </Pressable>
          );
        })}
      </View>

      {displayed.length === 0 ? (
        <EmptyState
          icon="clock"
          title="No timeline events in window"
          detail="Completed sessions, evaluations, active goals, and published reviews will appear chronologically."
        />
      ) : (
        <View style={localStyles.timelineList}>
          {displayed.map((entry, idx) => {
            const canOpen = Boolean(entry.targetRoute && onOpenRoute);
            const rowContent = (
              <View style={localStyles.itemRow}>
                <View style={localStyles.railCol}>
                  <View style={localStyles.iconDot}>
                    <Icon name={entry.icon} size={13} color={colors.primary} />
                  </View>
                  {idx < displayed.length - 1 ? <View style={localStyles.railLine} /> : null}
                </View>

                <View style={localStyles.contentCol}>
                  <View style={localStyles.titleLine}>
                    <View style={{ flex: 1, minWidth: 0 }}>
                      <Text style={localStyles.entryDate}>{entry.dateLabel}</Text>
                      <Text style={localStyles.entryTitle} numberOfLines={2}>
                        {entry.title}
                      </Text>
                    </View>
                    {entry.badgeText ? (
                      <Tag tone={entry.tone} size="compact">
                        {entry.badgeText}
                      </Tag>
                    ) : null}
                  </View>
                  <Text style={localStyles.entrySub} numberOfLines={2}>
                    {entry.subtitle}
                  </Text>
                  {entry.detail ? (
                    <Text style={localStyles.entryDetail} numberOfLines={3}>
                      {entry.detail}
                    </Text>
                  ) : null}
                </View>
              </View>
            );

            if (canOpen && entry.targetRoute) {
              const target = entry.targetRoute;
              return (
                <Pressable
                  key={entry.id}
                  accessibilityRole="button"
                  onPress={() => onOpenRoute?.(target)}
                  style={({ pressed }) => [pressed && localStyles.pressed]}
                >
                  {rowContent}
                </Pressable>
              );
            }
            return <React.Fragment key={entry.id}>{rowContent}</React.Fragment>;
          })}
        </View>
      )}

      {filtered.length > maxItems ? (
        <Pressable
          accessibilityRole="button"
          onPress={() => setShowAll((prev) => !prev)}
          style={localStyles.toggleBtn}
        >
          <Text style={localStyles.toggleText}>
            {showAll ? 'Show fewer events' : `Show all ${filtered.length} timeline events`}
          </Text>
        </Pressable>
      ) : null}
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    marginBottom: space.md,
    gap: space.md,
  },
  filterRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 6,
  },
  filterChip: {
    paddingHorizontal: space.sm,
    paddingVertical: 6,
    borderRadius: radius.full,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surfaceMuted,
    minHeight: 32,
    justifyContent: 'center',
  },
  filterChipSelected: {
    backgroundColor: colors.primary,
    borderColor: colors.primary,
  },
  filterText: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
  },
  filterTextSelected: {
    color: colors.primaryForeground,
  },
  timelineList: {
    gap: 0,
  },
  itemRow: {
    flexDirection: 'row',
    gap: space.sm,
    minHeight: 56,
  },
  pressed: {
    opacity: 0.78,
  },
  railCol: {
    width: 26,
    alignItems: 'center',
  },
  iconDot: {
    width: 26,
    height: 26,
    borderRadius: radius.full,
    backgroundColor: colors.primaryPale,
    borderWidth: borders.thin,
    borderColor: colors.border,
    alignItems: 'center',
    justifyContent: 'center',
  },
  railLine: {
    width: 2,
    flex: 1,
    backgroundColor: colors.borderSubtle,
    marginVertical: 2,
  },
  contentCol: {
    flex: 1,
    minWidth: 0,
    paddingBottom: space.md,
    gap: 2,
  },
  titleLine: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.xs,
  },
  entryDate: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textMuted,
  },
  entryTitle: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.textPrimary,
    textTransform: 'capitalize',
  },
  entrySub: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  entryDetail: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.textMuted,
    marginTop: 2,
  },
  toggleBtn: {
    alignSelf: 'flex-start',
    paddingVertical: space.xxs,
  },
  toggleText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.semibold,
    color: colors.accent,
  },
});
