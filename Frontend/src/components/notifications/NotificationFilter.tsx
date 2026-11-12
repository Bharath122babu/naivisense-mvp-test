import React from 'react';
import { Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import { borders, colors, layout, radius, space, typography, typographyStyles } from '../../theme/tokens';
import type {
  NotificationCategoryKey,
  NotificationReadFilter,
} from './notificationSpecs';

export interface NotificationFilterProps {
  readFilter: NotificationReadFilter;
  categoryFilter: NotificationCategoryKey;
  totalCount: number;
  unreadCount: number;
  onChangeReadFilter: (filter: NotificationReadFilter) => void;
  onChangeCategoryFilter: (category: NotificationCategoryKey) => void;
}

const CATEGORY_TABS: { key: NotificationCategoryKey; label: string }[] = [
  { key: 'all', label: 'All Updates' },
  { key: 'sessions', label: 'Sessions' },
  { key: 'clinical', label: 'Clinical Alerts' },
  { key: 'reviews', label: 'Reviews & Feedback' },
  { key: 'general', label: 'General' },
];

export function NotificationFilter({
  readFilter,
  categoryFilter,
  totalCount,
  unreadCount,
  onChangeReadFilter,
  onChangeCategoryFilter,
}: NotificationFilterProps) {
  const readOptions: { key: NotificationReadFilter; label: string }[] = [
    { key: 'all', label: `All (${totalCount})` },
    { key: 'unread', label: `Unread (${unreadCount})` },
    { key: 'read', label: `Read (${Math.max(0, totalCount - unreadCount)})` },
  ];

  return (
    <View style={localStyles.container}>
      <View style={localStyles.readRow}>
        {readOptions.map((opt) => {
          const active = readFilter === opt.key;
          return (
            <Pressable
              key={opt.key}
              accessibilityRole="tab"
              accessibilityState={{ selected: active }}
              onPress={() => onChangeReadFilter(opt.key)}
              style={[localStyles.readTab, active && localStyles.readTabActive]}
            >
              <Text style={[localStyles.readTabText, active && localStyles.readTabTextActive]}>
                {opt.label}
              </Text>
            </Pressable>
          );
        })}
      </View>

      <ScrollView
        horizontal
        showsHorizontalScrollIndicator={false}
        contentContainerStyle={localStyles.categoryRow}
      >
        {CATEGORY_TABS.map((cat) => {
          const active = categoryFilter === cat.key;
          return (
            <Pressable
              key={cat.key}
              accessibilityRole="tab"
              accessibilityState={{ selected: active }}
              onPress={() => onChangeCategoryFilter(cat.key)}
              style={[localStyles.catChip, active && localStyles.catChipActive]}
            >
              <Text style={[localStyles.catChipText, active && localStyles.catChipTextActive]}>
                {cat.label}
              </Text>
            </Pressable>
          );
        })}
      </ScrollView>
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    gap: space.sm,
  },
  readRow: {
    flexDirection: 'row',
    gap: space.xs,
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.button,
    padding: 3,
  },
  readTab: {
    flex: 1,
    minHeight: layout.minTouchTarget - 6,
    borderRadius: radius.sm,
    alignItems: 'center',
    justifyContent: 'center',
    paddingHorizontal: space.sm,
  },
  readTabActive: {
    backgroundColor: colors.surface,
  },
  readTabText: {
    ...typographyStyles.caption,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  readTabTextActive: {
    color: colors.primary,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
  categoryRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    paddingVertical: space.xxs,
  },
  catChip: {
    minHeight: layout.minTouchTarget - 6,
    paddingHorizontal: space.md,
    borderRadius: radius.full,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surface,
    alignItems: 'center',
    justifyContent: 'center',
  },
  catChipActive: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accent,
  },
  catChipText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
  },
  catChipTextActive: {
    color: colors.accentDeep,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
});
