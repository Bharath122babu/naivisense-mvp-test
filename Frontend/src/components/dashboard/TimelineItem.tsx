import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { Card, StatusBadge, Tag } from '../Ui';
import { Icon } from '../Icons';
import type { Session } from '../../data/domain';
import { colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import { formatSessionWallClock } from '../dashboards/helpers';

/**
 * Structured clinical schedule timeline item displaying authoritative centre wall clock,
 * child/clinician context, modality (`Online` / `In-Centre`), location, and status badge.
 */
export function TimelineItem({
  session,
  onPress,
  showDate = false,
}: {
  session: Session;
  onPress: () => void;
  showDate?: boolean;
}) {
  const { timeLabel, dateLabel } = formatSessionWallClock(session);
  const title = (session.session_type || session.therapy_type || session.type || 'Therapy Session').replace(
    /_/g,
    ' '
  );
  const status = session.status || 'scheduled';
  const modeLabel = session.mode === 'online' ? 'Online' : 'In-Centre';
  const childLine = session.child_name || 'Assigned child';
  const durationLabel = session.duration_min ? `${session.duration_min} min` : undefined;

  return (
    <Card
      variant="standard"
      onPress={onPress}
      padding="compact"
      accessibilityLabel={`${title} for ${childLine} at ${timeLabel}`}
      style={localStyles.card}
    >
      <View style={localStyles.row}>
        <View style={localStyles.timeCol}>
          <Text style={localStyles.timeText}>{timeLabel}</Text>
          {showDate ? (
            <Text style={localStyles.subTimeText} numberOfLines={1}>
              {dateLabel}
            </Text>
          ) : durationLabel ? (
            <Text style={localStyles.subTimeText}>{durationLabel}</Text>
          ) : null}
        </View>

        <View style={localStyles.trackCol}>
          <View
            style={[
              localStyles.dot,
              status.toLowerCase() === 'completed'
                ? { backgroundColor: colors.success }
                : status.toLowerCase() === 'cancelled'
                  ? { backgroundColor: colors.error }
                  : { backgroundColor: colors.accent },
            ]}
          />
          <View style={localStyles.trackLine} />
        </View>

        <View style={localStyles.contentCol}>
          <View style={localStyles.headerLine}>
            <Text style={localStyles.title} numberOfLines={1}>
              {childLine}
            </Text>
            <StatusBadge status={status} size="compact" />
          </View>
          <Text style={localStyles.therapyType} numberOfLines={1}>
            {title}
          </Text>
          <View style={localStyles.footerLine}>
            <Tag tone={session.mode === 'online' ? 'teal' : 'blue'} size="compact">
              {modeLabel}
            </Tag>
            {session.offline_location ? (
              <Text style={localStyles.locationText} numberOfLines={1}>
                · {session.offline_location}
              </Text>
            ) : null}
            {session.hasPendingAttendance ? (
              <Tag tone="amber" size="compact">
                Check-in Due
              </Tag>
            ) : null}
          </View>
        </View>

        <Icon name="chevron-right" size={16} color={colors.textSecondary} />
      </View>
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    marginBottom: space.sm,
  },
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  timeCol: {
    width: 68,
    alignItems: 'flex-start',
  },
  timeText: {
    ...typographyStyles.clinicalData,
    fontSize: 13,
    fontWeight: typography.weight.bold,
    color: colors.primary,
  },
  subTimeText: {
    ...typographyStyles.caption,
    fontSize: 11,
    color: colors.textMuted,
    marginTop: 2,
  },
  trackCol: {
    alignItems: 'center',
    alignSelf: 'stretch',
    justifyContent: 'center',
    width: 12,
  },
  dot: {
    width: 8,
    height: 8,
    borderRadius: radius.full,
  },
  trackLine: {
    flex: 1,
    width: 1.5,
    backgroundColor: colors.border,
    marginTop: 4,
    minHeight: 14,
  },
  contentCol: {
    flex: 1,
    minWidth: 0,
  },
  headerLine: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.xs,
  },
  title: {
    ...typographyStyles.cardTitle,
    color: colors.textPrimary,
    flexShrink: 1,
  },
  therapyType: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    textTransform: 'capitalize',
    marginTop: 2,
  },
  footerLine: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
    marginTop: 6,
  },
  locationText: {
    ...typographyStyles.caption,
    fontSize: 11,
    color: colors.textMuted,
    flexShrink: 1,
  },
});
