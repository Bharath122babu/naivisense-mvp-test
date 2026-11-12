import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { Button, ProgressIndicator, StatusBadge } from '../Ui';
import { formatMediaBytes, type MediaUploadState } from './mediaSpecs';

export interface UploadProgressProps {
  state: MediaUploadState;
  progressPct: number;
  fileName?: string;
  fileSize?: number;
  errorMessage?: string | null;
  onCancel?: () => void;
  onRetry?: () => void;
}

export function UploadProgress({
  state,
  progressPct,
  fileName,
  fileSize,
  errorMessage,
  onCancel,
  onRetry,
}: UploadProgressProps) {
  if (state === 'idle') return null;

  const tone =
    state === 'failed'
      ? 'error'
      : state === 'completed'
      ? 'success'
      : state === 'cancelled'
      ? 'warning'
      : 'teal';

  return (
    <View
      accessibilityLiveRegion="polite"
      style={[
        localStyles.box,
        state === 'failed' && localStyles.boxError,
        state === 'completed' && localStyles.boxSuccess,
      ]}
    >
      <View style={localStyles.headerRow}>
        <View style={localStyles.metaCol}>
          {fileName ? (
            <Text numberOfLines={1} style={localStyles.fileName}>
              {fileName}
            </Text>
          ) : null}
          {fileSize ? (
            <Text style={localStyles.sizeLabel}>{formatMediaBytes(fileSize)} · Max 150 MB</Text>
          ) : null}
        </View>
        <StatusBadge
          status={
            state === 'completed'
              ? 'approved'
              : state === 'failed'
              ? 'error'
              : state === 'cancelled'
              ? 'warning'
              : 'in_progress'
          }
          label={
            state === 'validating'
              ? 'Validating'
              : state === 'uploading'
              ? `Uploading ${progressPct}%`
              : state === 'completed'
              ? 'Uploaded'
              : state === 'cancelled'
              ? 'Cancelled'
              : 'Upload Failed'
          }
          size="compact"
        />
      </View>

      {state === 'uploading' || state === 'completed' ? (
        <ProgressIndicator
          value={progressPct}
          max={100}
          tone={tone}
          showPercentage
          label={state === 'uploading' ? 'Encrypted transfer' : 'Saved securely'}
        />
      ) : null}

      {state === 'failed' && errorMessage ? (
        <Text style={localStyles.errorText}>{errorMessage}</Text>
      ) : null}

      <View style={localStyles.actionsRow}>
        {state === 'uploading' && onCancel ? (
          <Button
            label="Cancel Upload"
            variant="outline"
            size="small"
            fullWidth={false}
            onPress={onCancel}
          />
        ) : null}
        {(state === 'failed' || state === 'cancelled') && onRetry ? (
          <Button
            label="Retry Upload"
            variant="primary"
            size="small"
            leadingIcon="refresh"
            fullWidth={false}
            onPress={onRetry}
          />
        ) : null}
      </View>
    </View>
  );
}

const localStyles = StyleSheet.create({
  box: {
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surfaceMuted,
    padding: space.md,
    gap: space.sm,
  },
  boxError: {
    borderColor: colors.errorBorder,
    backgroundColor: colors.errorPale,
  },
  boxSuccess: {
    borderColor: colors.successBorder,
    backgroundColor: colors.successPale,
  },
  headerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.sm,
  },
  metaCol: {
    flex: 1,
    minWidth: 0,
  },
  fileName: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
  },
  sizeLabel: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
  },
  errorText: {
    ...typographyStyles.bodySecondary,
    color: colors.error,
  },
  actionsRow: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    gap: space.sm,
  },
});
