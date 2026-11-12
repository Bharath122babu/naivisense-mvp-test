import React from 'react';
import { Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import { Avatar } from '../Ui';
import type { Child } from '../../data/domain';
import { recordId } from '../../data/domain';
import { borders, colors, layout, radius, space, typography, typographyStyles } from '../../theme/tokens';

/**
 * Horizontal pill switcher allowing Parents, Therapists, Dieticians, and Psychologists
 * to switch the active child context without leaving the dashboard.
 */
export function ChildSwitcher({
  childrenList,
  selectedId,
  onSelect,
  label = 'Active Child Context',
}: {
  childrenList: Child[];
  selectedId: string;
  onSelect: (childId: string) => void;
  label?: string;
}) {
  if (!childrenList.length) return null;

  return (
    <View style={localStyles.wrapper}>
      <Text style={localStyles.label}>{label.toUpperCase()}</Text>
      <ScrollView
        horizontal
        showsHorizontalScrollIndicator={false}
        contentContainerStyle={localStyles.scrollRow}
      >
        {childrenList.map((child) => {
          const cid = recordId(child);
          const selected = cid === selectedId;
          return (
            <Pressable
              key={cid}
              accessibilityRole="button"
              accessibilityState={{ selected }}
              accessibilityLabel={`Select child ${child.name}`}
              onPress={() => onSelect(cid)}
              style={({ pressed }) => [
                localStyles.pill,
                selected && localStyles.pillSelected,
                pressed && localStyles.pillPressed,
              ]}
            >
              <Avatar
                name={child.name}
                imageUrl={child.avatar_url_signed}
                role="child"
                size="xs"
              />
              <Text
                style={[localStyles.pillText, selected && localStyles.pillTextSelected]}
                numberOfLines={1}
              >
                {child.name}
              </Text>
            </Pressable>
          );
        })}
      </ScrollView>
    </View>
  );
}

const localStyles = StyleSheet.create({
  wrapper: {
    marginBottom: space.md,
  },
  label: {
    ...typographyStyles.label,
    fontSize: 10,
    color: colors.textMuted,
    marginBottom: space.xs,
  },
  scrollRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingVertical: 2,
  },
  pill: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    minHeight: layout.minTouchTarget,
    paddingVertical: 6,
    paddingHorizontal: space.md,
    borderRadius: radius.full,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  pillSelected: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accent,
    borderWidth: borders.medium,
  },
  pillPressed: {
    opacity: 0.8,
  },
  pillText: {
    ...typographyStyles.body,
    fontSize: 13,
    fontWeight: typography.weight.semibold,
    color: colors.textSecondary,
    maxWidth: 160,
  },
  pillTextSelected: {
    color: colors.primary,
  },
});
