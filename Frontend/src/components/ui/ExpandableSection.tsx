import React, { useState } from 'react';
import {
  Animated,
  Pressable,
  StyleSheet,
  Text,
  View,
  type StyleProp,
  type ViewStyle,
} from 'react-native';
import { useExpandableMotion } from '../../motion/hooks';
import {
  borders,
  colors,
  componentDimensions,
  layout,
  radius,
  shadow,
  space,
  typographyStyles,
} from '../../theme/tokens';
import { Icon, type IconName } from '../Icons';

export interface ExpandableSectionProps {
  title: string;
  subtitle?: string;
  leadingIcon?: IconName;
  badge?: React.ReactNode;
  expanded?: boolean;
  defaultExpanded?: boolean;
  onToggle?: (nextExpanded: boolean) => void;
  children: React.ReactNode;
  style?: StyleProp<ViewStyle>;
}

/**
 * Calm clinical collapsible section / accordion card.
 * Rotates chevron smoothly over 220ms ease-out and reveals content cleanly
 * without abrupt scroll jumps or height-clipping glitches.
 */
export function ExpandableSection({
  title,
  subtitle,
  leadingIcon,
  badge,
  expanded: controlledExpanded,
  defaultExpanded = false,
  onToggle,
  children,
  style,
}: ExpandableSectionProps) {
  const [uncontrolledExpanded, setUncontrolledExpanded] = useState(defaultExpanded);
  const isControlled = controlledExpanded !== undefined;
  const isExpanded = isControlled ? Boolean(controlledExpanded) : uncontrolledExpanded;

  const { chevronRotate, contentOpacity } = useExpandableMotion(isExpanded);

  const handleToggle = () => {
    const next = !isExpanded;
    if (!isControlled) {
      setUncontrolledExpanded(next);
    }
    onToggle?.(next);
  };

  return (
    <View style={[localStyles.card, style]}>
      <Pressable
        accessibilityRole="button"
        accessibilityState={{ expanded: isExpanded }}
        accessibilityLabel={title}
        onPress={handleToggle}
        style={({ pressed }) => [localStyles.header, pressed && localStyles.headerPressed]}
      >
        {leadingIcon ? (
          <View style={localStyles.leadingIconBox}>
            <Icon name={leadingIcon} size={18} color={colors.primary} />
          </View>
        ) : null}
        <View style={localStyles.headerText}>
          <Text style={localStyles.title} numberOfLines={2}>
            {title}
          </Text>
          {subtitle ? (
            <Text style={localStyles.subtitle} numberOfLines={2}>
              {subtitle}
            </Text>
          ) : null}
        </View>
        {badge ? <View style={localStyles.badgeWrap}>{badge}</View> : null}
        <Animated.View style={{ transform: [{ rotate: chevronRotate }] }}>
          <Icon
            name="chevron-down"
            size={componentDimensions.iconSize.sm}
            color={colors.textSecondary}
          />
        </Animated.View>
      </Pressable>

      {isExpanded ? (
        <Animated.View style={[localStyles.body, { opacity: contentOpacity }]}>
          {children}
        </Animated.View>
      ) : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  card: {
    backgroundColor: colors.surface,
    borderRadius: radius.card,
    borderWidth: borders.thin,
    borderColor: colors.border,
    marginBottom: layout.componentGap,
    overflow: 'hidden',
    ...shadow.sm,
  },
  header: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    minHeight: layout.minTouchTarget,
    paddingHorizontal: layout.cardPadding,
    paddingVertical: layout.cardPaddingCompact,
  },
  headerPressed: {
    backgroundColor: colors.backgroundSubtle,
  },
  leadingIconBox: {
    width: 34,
    height: 34,
    borderRadius: radius.sm,
    backgroundColor: colors.surfaceSecondary,
    justifyContent: 'center',
    alignItems: 'center',
  },
  headerText: {
    flex: 1,
    minWidth: 0,
  },
  title: {
    ...typographyStyles.cardTitle,
  },
  subtitle: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  badgeWrap: {
    flexShrink: 0,
  },
  body: {
    paddingHorizontal: layout.cardPadding,
    paddingBottom: layout.cardPadding,
    paddingTop: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
  },
});
