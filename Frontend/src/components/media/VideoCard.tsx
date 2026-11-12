import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import type { VideoItem } from '../../data/domain';
import { prettyDate } from '../../data/domain';
import { colors, space, typography, typographyStyles } from '../../theme/tokens';
import { Button, Card, Tag } from '../Ui';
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
    <Card
      variant="interactive"
      leadingIcon="video"
      title={video.title || 'Observation Video'}
      subtitle={subtitle}
      onPress={onPlay}
      trailing={
        <Tag tone={isParentVisible ? 'teal' : 'amber'} size="compact">
          {isParentVisible ? 'Parent Visible' : 'Internal Only'}
        </Tag>
      }
    >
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
  description: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
    marginBottom: space.sm,
  },
  actionsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    alignItems: 'center',
    marginTop: space.xs,
  },
});
