import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { Button, StatusBadge, Tag } from '../Ui';
import { Icon } from '../Icons';
import type { IconName } from '../iconNames';

export interface DocumentCardProps {
  title: string;
  subtitle?: string;
  status?: 'verified' | 'on_record' | 'missing' | 'read_only';
  statusLabel?: string;
  icon?: IconName;
  onView?: () => void;
  onUpload?: () => void;
  uploadLabel?: string;
  busy?: boolean;
  readOnly?: boolean;
  children?: React.ReactNode;
}

export function DocumentCard({
  title,
  subtitle,
  status = 'read_only',
  statusLabel,
  icon = 'file-text',
  onView,
  onUpload,
  uploadLabel = 'Upload',
  busy = false,
  readOnly = false,
  children,
}: DocumentCardProps) {
  const isAvailable = status === 'verified' || status === 'on_record' || status === 'read_only';

  return (
    <View style={localStyles.card}>
      <View style={localStyles.headerRow}>
        <View style={localStyles.titleGroup}>
          <View style={localStyles.iconBox}>
            <Icon name={icon} size={18} color={colors.primary} />
          </View>
          <View style={localStyles.titleCol}>
            <Text style={localStyles.title}>{title}</Text>
            {subtitle ? <Text style={localStyles.subtitle}>{subtitle}</Text> : null}
          </View>
        </View>

        {status === 'verified' || status === 'on_record' ? (
          <StatusBadge
            status="approved"
            label={statusLabel || (status === 'verified' ? 'Verified' : 'On Record')}
            size="compact"
          />
        ) : status === 'missing' ? (
          <StatusBadge status="pending" label={statusLabel || 'Missing'} size="compact" />
        ) : (
          <Tag tone="blue" size="compact">
            {statusLabel || 'Protected'}
          </Tag>
        )}
      </View>

      {children ? <View style={localStyles.body}>{children}</View> : null}

      {(onView && isAvailable) || (!readOnly && onUpload) ? (
        <View style={localStyles.actionsRow}>
          {onView && isAvailable ? (
            <Button
              label="Open Document"
              variant="secondary"
              size="small"
              leadingIcon="eye"
              fullWidth={false}
              disabled={busy}
              onPress={onView}
            />
          ) : null}
          {!readOnly && onUpload ? (
            <Button
              label={uploadLabel}
              variant={isAvailable ? 'outline' : 'primary'}
              size="small"
              leadingIcon="edit"
              fullWidth={false}
              loading={busy}
              onPress={onUpload}
            />
          ) : null}
        </View>
      ) : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  card: {
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.border,
    padding: space.md,
    gap: space.sm,
  },
  headerRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  titleGroup: {
    flex: 1,
    minWidth: 0,
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  iconBox: {
    width: 34,
    height: 34,
    borderRadius: radius.sm,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
    alignItems: 'center',
    justifyContent: 'center',
  },
  titleCol: {
    flex: 1,
    minWidth: 0,
  },
  title: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
  },
  subtitle: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  body: {
    gap: space.xs,
  },
  actionsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    paddingTop: space.xxs,
  },
});
