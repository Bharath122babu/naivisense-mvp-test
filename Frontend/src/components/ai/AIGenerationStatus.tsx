import React from 'react';
import { Animated, StyleSheet, Text, View } from 'react-native';
import { usePulseOpacity, useScreenEntrance } from '../../motion/hooks';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { Button, LoadingIndicator, StatusBadge } from '../Ui';
import type { AIGenerationStatusState } from './aiSpecs';

export interface AIGenerationStatusProps {
  status: AIGenerationStatusState;
  taskLabel?: string;
  errorMessage?: string | null;
  onCancel?: () => void;
  onRetry?: () => void;
}

export function AIGenerationStatus({
  status,
  taskLabel = 'clinical response',
  errorMessage,
  onCancel,
  onRetry,
}: AIGenerationStatusProps) {
  const isGenerating = status === 'generating';
  const { opacityAnim } = usePulseOpacity(isGenerating, status !== 'idle');
  const { animatedStyle } = useScreenEntrance(status !== 'idle');

  if (status === 'idle') return null;

  return (
    <Animated.View
      accessibilityLiveRegion="polite"
      style={[
        localStyles.container,
        status === 'failed' && localStyles.containerError,
        status === 'completed' && localStyles.containerSuccess,
        status === 'cancelled' && localStyles.containerWarning,
        animatedStyle,
      ]}
    >
      <View style={localStyles.topRow}>
        {isGenerating ? (
          <View style={localStyles.busyRow}>
            <Animated.View style={[localStyles.statusDot, { opacity: opacityAnim }]} />
            <LoadingIndicator message={`Generating ${taskLabel} from verified child records…`} inline />
          </View>
        ) : (
          <StatusBadge
            status={
              status === 'completed'
                ? 'completed'
                : status === 'failed'
                ? 'error'
                : 'warning'
            }
            label={
              status === 'completed'
                ? `Generated ${taskLabel}`
                : status === 'failed'
                ? 'Generation Failed'
                : 'Generation Cancelled'
            }
            size="compact"
          />
        )}

        <View style={localStyles.actionsRow}>
          {status === 'generating' && onCancel ? (
            <Button
              label="Cancel"
              variant="outline"
              size="small"
              fullWidth={false}
              onPress={onCancel}
            />
          ) : null}
          {status === 'failed' && onRetry ? (
            <Button
              label="Retry"
              variant="secondary"
              size="small"
              leadingIcon="refresh"
              fullWidth={false}
              onPress={onRetry}
            />
          ) : null}
        </View>
      </View>

      {status === 'generating' ? (
        <Text style={localStyles.helperText}>
          Full structured validation completes before any answer or draft is displayed.
        </Text>
      ) : null}

      {status === 'failed' && errorMessage ? (
        <Text style={localStyles.errorText}>{errorMessage}</Text>
      ) : null}
    </Animated.View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.infoBorder,
    backgroundColor: colors.infoPale,
    padding: space.md,
    gap: space.xs,
  },
  containerSuccess: {
    borderColor: colors.successBorder,
    backgroundColor: colors.successPale,
  },
  containerError: {
    borderColor: colors.errorBorder,
    backgroundColor: colors.errorPale,
  },
  containerWarning: {
    borderColor: colors.warningBorder,
    backgroundColor: colors.warningPale,
  },
  topRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  busyRow: {
    flex: 1,
    minWidth: 180,
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  statusDot: {
    width: 8,
    height: 8,
    borderRadius: radius.full,
    backgroundColor: colors.accent,
  },
  actionsRow: {
    flexDirection: 'row',
    gap: space.xs,
  },
  helperText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    fontSize: typography.size.tiny,
  },
  errorText: {
    ...typographyStyles.bodySecondary,
    color: colors.error,
  },
});
