import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { Icon } from '../Icons';
import type { IconName } from '../iconNames';

export interface AIResponseSectionProps {
  title: string;
  paragraphs?: readonly string[];
  bullets?: readonly string[];
  icon?: IconName;
  tone?: 'neutral' | 'teal' | 'warning';
}

export function AIResponseSection({
  title,
  paragraphs = [],
  bullets = [],
  icon = 'file-text',
  tone = 'neutral',
}: AIResponseSectionProps) {
  const isWarning = tone === 'warning';
  const isTeal = tone === 'teal';

  return (
    <View
      style={[
        localStyles.box,
        isWarning && localStyles.boxWarning,
        isTeal && localStyles.boxTeal,
      ]}
    >
      <View style={localStyles.headerRow}>
        <Icon
          name={icon}
          size={15}
          color={isWarning ? colors.warning : isTeal ? colors.accent : colors.primary}
        />
        <Text
          style={[
            localStyles.title,
            isWarning && localStyles.titleWarning,
            isTeal && localStyles.titleTeal,
          ]}
        >
          {title}
        </Text>
      </View>

      {paragraphs.map((text, idx) => (
        <Text key={idx} selectable style={localStyles.paragraph}>
          {text}
        </Text>
      ))}

      {bullets.length > 0 ? (
        <View style={localStyles.bulletList}>
          {bullets.map((item, idx) => (
            <View key={idx} style={localStyles.bulletRow}>
              <Text style={localStyles.bulletDot}>•</Text>
              <Text selectable style={localStyles.bulletText}>
                {item}
              </Text>
            </View>
          ))}
        </View>
      ) : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  box: {
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.border,
    padding: space.md,
    gap: space.xs,
  },
  boxWarning: {
    backgroundColor: colors.warningPale,
    borderColor: colors.warningBorder,
  },
  boxTeal: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accentBorder,
  },
  headerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    marginBottom: 2,
  },
  title: {
    ...typographyStyles.label,
    color: colors.primary,
    flex: 1,
  },
  titleWarning: {
    color: colors.warning,
  },
  titleTeal: {
    color: colors.accentDeep,
  },
  paragraph: {
    ...typographyStyles.body,
    color: colors.textPrimary,
    fontSize: typography.size.sub,
  },
  bulletList: {
    gap: space.xs,
  },
  bulletRow: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: space.xs,
  },
  bulletDot: {
    ...typographyStyles.body,
    color: colors.accent,
    fontFamily: typography.fontFamily.bold,
    fontWeight: typography.weight.bold,
  },
  bulletText: {
    ...typographyStyles.bodySecondary,
    color: colors.textPrimary,
    flex: 1,
  },
});
