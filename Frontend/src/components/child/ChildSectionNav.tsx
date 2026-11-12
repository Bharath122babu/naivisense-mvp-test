import React from 'react';
import { Pressable, ScrollView, StyleSheet, Text, View, useWindowDimensions } from 'react-native';
import { Icon } from '../Icons';
import { borders, colors, layout, radius, space, typography } from '../../theme/tokens';
import type { ChildTabDefinition, ChildTabId } from './helpers';

export interface ChildSectionNavProps {
  tabs: ChildTabDefinition[];
  activeTab: ChildTabId;
  onSelect: (tab: ChildTabId) => void;
  badges?: Partial<Record<ChildTabId, number>>;
}

/**
 * Responsive clinical workspace section navigation.
 * Horizontal scrollable pill bar on mobile viewports (`>= 44px` hit target),
 * wrapping multi-row pill navigation on tablet/desktop viewports.
 */
export function ChildSectionNav({ tabs, activeTab, onSelect, badges }: ChildSectionNavProps) {
  const { width } = useWindowDimensions();
  const isWide = width >= layout.tabletBreakpoint;

  const renderTabs = () =>
    tabs.map((tab) => {
      const selected = activeTab === tab.id;
      const badgeCount = badges?.[tab.id] ?? 0;

      return (
        <Pressable
          key={tab.id}
          accessibilityRole="tab"
          accessibilityState={{ selected }}
          accessibilityLabel={tab.label}
          hitSlop={{ top: 4, bottom: 4, left: 0, right: 0 }}
          onPress={() => onSelect(tab.id)}
          style={({ pressed }) => [
            localStyles.pill,
            selected ? localStyles.pillActive : localStyles.pillInactive,
            pressed && !selected && localStyles.pillPressed,
          ]}
        >
          <Icon
            name={tab.icon}
            size={15}
            color={selected ? colors.primaryForeground : colors.textSecondary}
          />
          <Text
            style={[
              localStyles.pillText,
              selected ? localStyles.pillTextActive : localStyles.pillTextInactive,
            ]}
            numberOfLines={1}
          >
            {isWide ? tab.label : tab.shortLabel}
          </Text>
          {badgeCount > 0 ? (
            <View
              style={[
                localStyles.badge,
                selected ? localStyles.badgeActive : localStyles.badgeInactive,
              ]}
            >
              <Text
                style={[
                  localStyles.badgeText,
                  selected ? localStyles.badgeTextActive : localStyles.badgeTextInactive,
                ]}
              >
                {badgeCount}
              </Text>
            </View>
          ) : null}
        </Pressable>
      );
    });

  if (isWide) {
    return (
      <View accessibilityRole="tablist" style={localStyles.wideWrap}>
        {renderTabs()}
      </View>
    );
  }

  return (
    <ScrollView
      horizontal
      showsHorizontalScrollIndicator={false}
      accessibilityRole="tablist"
      contentContainerStyle={localStyles.scrollStrip}
      style={localStyles.scrollRoot}
    >
      {renderTabs()}
    </ScrollView>
  );
}

const localStyles = StyleSheet.create({
  scrollRoot: {
    marginBottom: space.md,
  },
  scrollStrip: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    paddingVertical: space.xxs,
  },
  wideWrap: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
    gap: space.xs,
    marginBottom: space.lg,
  },
  pill: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
    minHeight: 40,
    paddingHorizontal: space.md,
    paddingVertical: space.xs,
    borderRadius: radius.full,
    borderWidth: borders.thin,
  },
  pillActive: {
    backgroundColor: colors.primary,
    borderColor: colors.primary,
  },
  pillInactive: {
    backgroundColor: colors.surface,
    borderColor: colors.border,
  },
  pillPressed: {
    backgroundColor: colors.surfaceSecondary,
    borderColor: colors.primaryBorder,
  },
  pillText: {
    fontFamily: typography.fontFamily.semibold,
    fontSize: typography.size.sub,
  },
  pillTextActive: {
    color: colors.primaryForeground,
    fontWeight: typography.weight.semibold,
  },
  pillTextInactive: {
    color: colors.textSecondary,
    fontWeight: typography.weight.medium,
  },
  badge: {
    minWidth: 18,
    height: 18,
    borderRadius: radius.full,
    paddingHorizontal: 5,
    alignItems: 'center',
    justifyContent: 'center',
  },
  badgeActive: {
    backgroundColor: colors.accentLight,
  },
  badgeInactive: {
    backgroundColor: colors.primaryPale,
  },
  badgeText: {
    fontFamily: typography.fontFamily.bold,
    fontSize: 10,
    fontWeight: typography.weight.bold,
  },
  badgeTextActive: {
    color: colors.accentForeground,
  },
  badgeTextInactive: {
    color: colors.primary,
  },
});
