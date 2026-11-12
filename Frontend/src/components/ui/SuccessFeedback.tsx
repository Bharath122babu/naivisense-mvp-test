import React, { useEffect, useRef } from 'react';
import {
  Animated,
  Easing,
  StyleSheet,
  Text,
  View,
  type StyleProp,
  type ViewStyle,
} from 'react-native';
import { useReducedMotion } from '../../theme/ThemeProvider';
import {
  borders,
  colors,
  motion,
  radius,
  space,
  typographyStyles,
} from '../../theme/tokens';
import { Icon } from '../Icons';

const EASING_DECELERATE = Easing.bezier(...motion.easing.bezier.decelerate);

export interface SuccessFeedbackProps {
  visible?: boolean;
  title: string;
  detail?: string;
  compact?: boolean;
  style?: StyleProp<ViewStyle>;
}

/**
 * Restrained clinical completion feedback triggered after confirmed server persistence.
 * Scales softly (0.9 -> 1) and fades in once over 220ms; zero animation under reduced motion.
 */
export function SuccessFeedback({
  visible = true,
  title,
  detail,
  compact = false,
  style,
}: SuccessFeedbackProps) {
  const prefersReducedMotion = useReducedMotion();
  const opacityAnim = useRef(new Animated.Value(prefersReducedMotion ? 1 : 0)).current;
  const scaleAnim = useRef(new Animated.Value(prefersReducedMotion ? 1 : 0.92)).current;

  useEffect(() => {
    if (!visible) return;
    if (prefersReducedMotion) {
      opacityAnim.setValue(1);
      scaleAnim.setValue(1);
      return;
    }
    opacityAnim.setValue(0);
    scaleAnim.setValue(0.92);
    const anim = Animated.parallel([
      Animated.timing(opacityAnim, {
        toValue: 1,
        duration: motion.duration.feedback,
        easing: EASING_DECELERATE,
        useNativeDriver: true,
      }),
      Animated.timing(scaleAnim, {
        toValue: 1,
        duration: motion.duration.feedback,
        easing: EASING_DECELERATE,
        useNativeDriver: true,
      }),
    ]);
    anim.start();
    return () => {
      anim.stop();
    };
  }, [visible, prefersReducedMotion, opacityAnim, scaleAnim]);

  if (!visible) return null;

  return (
    <Animated.View
      accessibilityRole="text"
      accessibilityLiveRegion="polite"
      style={[
        localStyles.container,
        compact && localStyles.compact,
        !prefersReducedMotion && {
          opacity: opacityAnim,
          transform: [{ scale: scaleAnim }],
        },
        style,
      ]}
    >
      <View style={localStyles.iconCircle}>
        <Icon name="check-circle" size={compact ? 16 : 18} color={colors.success} />
      </View>
      <View style={localStyles.textCol}>
        <Text style={[localStyles.title, compact && localStyles.titleCompact]}>{title}</Text>
        {detail ? <Text style={localStyles.detail}>{detail}</Text> : null}
      </View>
    </Animated.View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingHorizontal: space.md,
    paddingVertical: space.sm,
    borderRadius: radius.button,
    backgroundColor: colors.successPale,
    borderWidth: borders.thin,
    borderColor: colors.successBorder,
    marginBottom: space.md,
  },
  compact: {
    paddingVertical: space.xs,
    paddingHorizontal: space.sm,
    marginBottom: space.sm,
  },
  iconCircle: {
    justifyContent: 'center',
    alignItems: 'center',
  },
  textCol: {
    flex: 1,
    minWidth: 0,
  },
  title: {
    ...typographyStyles.cardTitle,
    fontSize: typographyStyles.body.fontSize,
    color: colors.success,
  },
  titleCompact: {
    fontSize: typographyStyles.caption.fontSize,
  },
  detail: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
    marginTop: 2,
  },
});
