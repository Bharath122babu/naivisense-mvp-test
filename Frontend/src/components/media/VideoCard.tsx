import React from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import type { VideoItem } from '../../data/domain';
import { prettyDate } from '../../data/domain';
import { borders, colors, radius, space, typographyStyles } from '../../theme/tokens';
import { Button, Card, Tag } from '../Ui';
import { Icon } from '../Icons';
import { formatVideoCategoryLabel } from './mediaSpecs';

export interface VideoCardProps {
  video: VideoItem;
  childName?: string;
  canManage?: boolean;
  onPlay: () => void;
  onToggleVisibility?: () => void;
  onDelete?: () => void;
  busy?: boolean;
}

export function VideoCard({
  video,
  childName,
  canManage = false,
  onPlay,
  onToggleVisibility,
  onDelete,
  busy = false,
}: VideoCardProps) {
  const isParentVisible = video.visibility === 'parent_visible';
  const subtitle = [
    childName || (video.child_id ? 'Assigned Child' : 'Centre Reference'),
    formatVideoCategoryLabel(video.category),
    video.created_at ? prettyDate(video.created_at) : undefined,
  ]
    .filter(Boolean)
    .join(' · ');

  return (
    <Card variant="standard" style={localStyles.card}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={`Play ${video.title || 'Observation Video'}`}
        onPress={onPlay}
        style={({ pressed }) => [localStyles.headerPressable, pressed && localStyles.pressed]}
      >
        <View style={localStyles.headerLeft}>
          <View style={localStyles.iconBox}>
            <Icon name="video" size={18} color={colors.primary} />
          </View>
          <View style={localStyles.titleCol}>
            <Text style={localStyles.title} numberOfLines={2}>
              {video.title || 'Observation Video'}
            </Text>
            <Text style={localStyles.subtitle}>{subtitle}</Text>
          </View>
        </View>
        <Tag tone={isParentVisible ? 'teal' : 'amber'} size="compact">
          {isParentVisible ? 'Parent Visible' : 'Internal Only'}
        </Tag>
      </Pressable>
      {video.description ? (
        <Text style={localStyles.description}>{video.description}</Text>
      ) : null}

      <View style={localStyles.actionsRow}>
        <Button
          label="Play Protected Stream"
          variant="secondary"
          size="small"
          leadingIcon="video"
          fullWidth={false}
          disabled={busy}
          onPress={onPlay}
        />

        {canManage && onToggleVisibility ? (
          <Button
            label={isParentVisible ? 'Make Internal' : 'Share with Parent'}
            variant="outline"
            size="small"
            fullWidth={false}
            disabled={busy}
            onPress={onToggleVisibility}
          />
        ) : null}

        {canManage && onDelete ? (
          <Button
            label="Delete"
            variant="ghost"
            size="small"
            leadingIcon="trash"
            fullWidth={false}
            disabled={busy}
            onPress={onDelete}
          />
        ) : null}
      </View>
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    gap: space.sm,
  },
  headerPressable: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    justifyContent: 'space-between',
    gap: space.sm,
  },
  pressed: {
    opacity: 0.78,
  },
  headerLeft: {
    flex: 1,
    minWidth: 0,
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  iconBox: {
    width: 36,
    height: 36,
    borderRadius: radius.sm,
    backgroundColor: colors.primaryPale,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    alignItems: 'center',
    justifyContent: 'center',
  },
  titleCol: {
    flex: 1,
    minWidth: 0,
    gap: 2,
  },
  title: {
    ...typographyStyles.cardTitle,
    color: colors.textPrimary,
  },
  subtitle: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  description: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
  },
  actionsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    alignItems: 'center',
    marginTop: space.xs,
  },
});
