import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { borders, colors, radius, space, typographyStyles } from '../../theme/tokens';
import { Button, LoadingIndicator } from '../Ui';

export interface VideoPlayerContainerProps {
  loading: boolean;
  error?: string | null;
  ready: boolean;
  onRetry?: () => void;
  children: React.ReactNode;
}

export function VideoPlayerContainer({
  loading,
  error,
  ready,
  onRetry,
  children,
}: VideoPlayerContainerProps) {
  return (
    <View style={localStyles.frame}>
      {loading ? (
        <View style={localStyles.stateBox}>
          <LoadingIndicator message="Establishing authenticated stream…" />
          <Text style={localStyles.securityCaption}>
            Zero-cache playback · Bearer verified
          </Text>
        </View>
      ) : error ? (
        <View style={localStyles.stateBox}>
          <Text style={localStyles.errorTitle}>Stream Unavailable</Text>
          <Text style={localStyles.errorMessage}>{error}</Text>
          {onRetry ? (
            <Button
              label="Retry Stream"
              variant="secondary"
              size="small"
              leadingIcon="refresh"
              fullWidth={false}
              onPress={onRetry}
            />
          ) : null}
        </View>
      ) : ready ? (
        <View style={localStyles.viewport}>{children}</View>
      ) : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  frame: {
    borderRadius: radius.lg,
    borderWidth: borders.thin,
    borderColor: colors.borderStrong,
    backgroundColor: colors.primaryDeep,
    overflow: 'hidden',
    width: '100%',
  },
  viewport: {
    width: '100%',
    backgroundColor: colors.primaryDeep,
  },
  stateBox: {
    aspectRatio: 16 / 9,
    minHeight: 200,
    alignItems: 'center',
    justifyContent: 'center',
    padding: space.xl,
    gap: space.sm,
    backgroundColor: colors.surfaceMuted,
  },
  securityCaption: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  errorTitle: {
    ...typographyStyles.cardTitle,
    color: colors.error,
  },
  errorMessage: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
    textAlign: 'center',
    maxWidth: 420,
  },
});
