import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { Icon } from '../Icons';

export interface FoodItemRowProps {
  name: string;
  portion?: string;
  notes?: string;
  showDivider?: boolean;
}

export function FoodItemRow({
  name,
  portion,
  notes,
  showDivider = false,
}: FoodItemRowProps) {
  return (
    <View style={[localStyles.row, showDivider && localStyles.rowDivider]}>
      <Icon name="check" size={14} color={colors.accent} />
      <View style={localStyles.textCol}>
        <View style={localStyles.titleLine}>
          <Text style={localStyles.name}>{name}</Text>
          {portion ? (
            <View style={localStyles.portionPill}>
              <Text style={localStyles.portionText}>{portion}</Text>
            </View>
          ) : null}
        </View>
        {notes ? <Text style={localStyles.notes}>{notes}</Text> : null}
      </View>
    </View>
  );
}

const localStyles = StyleSheet.create({
  row: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: space.sm,
    paddingVertical: space.xs,
  },
  rowDivider: {
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  textCol: {
    flex: 1,
    minWidth: 0,
    gap: 2,
  },
  titleLine: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  name: {
    ...typographyStyles.body,
    fontSize: typography.size.sub,
    fontFamily: typography.fontFamily.medium,
    fontWeight: typography.weight.medium,
    color: colors.textPrimary,
  },
  portionPill: {
    paddingHorizontal: space.sm,
    paddingVertical: 2,
    borderRadius: radius.full,
    backgroundColor: colors.surfaceSecondary,
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  portionText: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
    color: colors.primary,
  },
  notes: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
});
