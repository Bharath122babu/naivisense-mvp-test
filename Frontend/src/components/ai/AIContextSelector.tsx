import React from 'react';
import { Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import type { Child } from '../../data/domain';
import { recordId } from '../../data/domain';
import { borders, colors, layout, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { Avatar, Card, SearchField, Tag } from '../Ui';

export interface AIContextSelectorProps {
  childrenList: Child[];
  selectedChildId: string;
  onSelectChild: (child: Child) => void;
  searchQuery?: string;
  onSearchChange?: (value: string) => void;
  compact?: boolean;
}

export function AIContextSelector({
  childrenList,
  selectedChildId,
  onSelectChild,
  searchQuery = '',
  onSearchChange,
  compact = false,
}: AIContextSelectorProps) {
  const filtered = React.useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    if (!q) return childrenList;
    return childrenList.filter((c) => {
      const name = String(c.name || '').toLowerCase();
      const severity = String(c.severity || '').toLowerCase();
      return name.includes(q) || severity.includes(q);
    });
  }, [childrenList, searchQuery]);

  if (compact) {
    return (
      <View style={localStyles.compactWrap}>
        {onSearchChange && childrenList.length > 4 ? (
          <SearchField
            placeholder="Filter children..."
            value={searchQuery}
            onChangeText={onSearchChange}
          />
        ) : null}
        <ScrollView
          horizontal
          showsHorizontalScrollIndicator={false}
          contentContainerStyle={localStyles.chipStrip}
        >
          {filtered.map((child) => {
            const cid = recordId(child);
            const active = cid === selectedChildId;
            return (
              <Pressable
                key={cid}
                accessibilityRole="radio"
                accessibilityState={{ checked: active }}
                onPress={() => onSelectChild(child)}
                style={[localStyles.childChip, active && localStyles.childChipActive]}
              >
                <Avatar name={child.name} imageUrl={child.avatar_url_signed} role="child" size="xs" />
                <Text
                  numberOfLines={1}
                  style={[localStyles.childChipText, active && localStyles.childChipTextActive]}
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

  return (
    <View style={localStyles.listWrap}>
      {onSearchChange && childrenList.length > 4 ? (
        <SearchField
          placeholder="Search authorized children..."
          value={searchQuery}
          onChangeText={onSearchChange}
        />
      ) : null}

      <View style={localStyles.cardList}>
        {filtered.map((child) => {
          const cid = recordId(child);
          const active = cid === selectedChildId;
          return (
            <Card
              key={cid}
              variant="interactive"
              padding="compact"
              onPress={() => onSelectChild(child)}
              style={active ? localStyles.selectedCard : undefined}
            >
              <View style={localStyles.cardRow}>
                <Avatar
                  name={child.name}
                  imageUrl={child.avatar_url_signed}
                  role="child"
                  size="sm"
                />
                <View style={localStyles.cardText}>
                  <Text style={localStyles.cardName}>{child.name}</Text>
                  <Text style={localStyles.cardMeta}>
                    {child.severity ? `${child.severity} support` : 'Active care record'}
                    {child.age_years !== undefined ? ` · ${child.age_years}y` : ''}
                  </Text>
                </View>
                {active ? (
                  <Tag tone="teal" size="compact" icon="check">
                    Active
                  </Tag>
                ) : null}
              </View>
            </Card>
          );
        })}
      </View>
    </View>
  );
}

const localStyles = StyleSheet.create({
  compactWrap: {
    gap: space.sm,
  },
  chipStrip: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingVertical: space.xxs,
  },
  childChip: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    minHeight: layout.minTouchTarget,
    paddingHorizontal: space.md,
    paddingVertical: space.xs,
    borderRadius: radius.full,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  childChipActive: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accent,
  },
  childChipText: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
    maxWidth: 150,
  },
  childChipTextActive: {
    color: colors.accentDeep,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
  listWrap: {
    gap: space.sm,
  },
  cardList: {
    gap: space.xs,
  },
  selectedCard: {
    borderColor: colors.accent,
    backgroundColor: colors.surfaceSoftTeal,
  },
  cardRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  cardText: {
    flex: 1,
    minWidth: 0,
  },
  cardName: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
  },
  cardMeta: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
});
