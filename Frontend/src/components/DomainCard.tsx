import React from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { Avatar, Button, Card, Labeled, StatusBadge, Tag, type Tone } from './Ui';
import { Icon } from './Icons';
import type { Child, Session, HomePlan, DietPlan } from '../data/domain';
import { childAge } from '../data/domain';
import { borders, colors, radius, shadow, space, typography, typographyStyles } from '../theme/tokens';
import { formatSessionWallClock } from './dashboards/helpers';

/** Clinical child profile card with Avatar, age, diagnosis, severity tag, and chevron */
export function ChildCard({ child, onPress }: { child: Child; onPress(): void }) {
  const age = childAge(child);
  const diagnosis = Array.isArray(child.diagnosis) ? child.diagnosis.filter(Boolean).join(', ') : child.diagnosis;

  let severityTone: Tone = 'neutral';
  if (child.severity) {
    const sev = child.severity.toLowerCase();
    if (sev.includes('mild')) severityTone = 'teal';
    else if (sev.includes('moderate')) severityTone = 'amber';
    else if (sev.includes('severe')) severityTone = 'red';
  }

  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={`Child record: ${child.name}`}
      onPress={onPress}
      style={({ pressed }) => [styles.cardContainer, pressed && styles.cardPressed]}
    >
      <Avatar
        name={child.name || 'Child'}
        imageUrl={child.avatar_url_signed}
        role="child"
        size="md"
        style={styles.childAvatar}
      />
      <View style={styles.cardContent}>
        <View style={styles.cardHeaderRow}>
          <Text style={styles.childName} numberOfLines={1}>
            {child.name}
          </Text>
          {child.severity ? (
            <Tag tone={severityTone} size="compact">
              {child.severity}
            </Tag>
          ) : null}
        </View>
        <Text style={styles.childSubtitle} numberOfLines={1}>
          {age === null ? 'Age not recorded' : `${age} yrs`} · {diagnosis || 'Care record'}
        </Text>
      </View>
      <Icon name="chevron-right" size={18} color={colors.textSecondary} />
    </Pressable>
  );
}

/** Formatted clinical session card with centre wall clock, participant context, modality, status badge, and check-in CTA */
export function SessionCard({
  session,
  onPress,
  onMarkAttendance,
  busyAttendance,
}: {
  session: Session;
  onPress(): void;
  onMarkAttendance?: () => void;
  busyAttendance?: boolean;
}) {
  const name = (session.session_type || session.therapy_type || session.type || 'Therapy session').replace(
    /_/g,
    ' '
  );
  const { timeLabel, dateLabel } = formatSessionWallClock(session);
  const status = session.status || 'Scheduled';
  const participantLine = [session.child_name, session.therapist_name].filter(Boolean).join(' · ');
  const hasPending = session.hasPendingAttendance === true;

  return (
    <View style={styles.cardWrapper}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={`Session: ${name} on ${dateLabel} at ${timeLabel}`}
        onPress={onPress}
        style={({ pressed }) => [
          styles.cardContainer,
          hasPending && onMarkAttendance && styles.cardContainerWithFooter,
          pressed && styles.cardPressed,
        ]}
      >
        <View style={styles.sessionDateBox}>
          <Text style={styles.sessionTimeText} numberOfLines={1}>
            {timeLabel}
          </Text>
        </View>
        <View style={styles.cardContent}>
          <View style={styles.cardHeaderRow}>
            <Text style={styles.sessionTitle} numberOfLines={1}>
              {name}
            </Text>
            <StatusBadge status={status} label={status.replace(/_/g, ' ')} size="compact" />
          </View>
          <Text style={styles.sessionSubtitle} numberOfLines={1}>
            {dateLabel}
            {participantLine ? ` · ${participantLine}` : ''}
          </Text>
          <View style={styles.sessionMetaChips}>
            {session.mode ? (
              <Tag tone={session.mode === 'online' ? 'teal' : 'blue'} size="compact">
                {session.mode === 'online' ? 'Online' : 'In-Centre'}
              </Tag>
            ) : null}
            {hasPending ? (
              <Tag tone="amber" size="compact">
                Attendance Check-in Pending
              </Tag>
            ) : null}
          </View>
        </View>
        <Icon name="chevron-right" size={18} color={colors.textSecondary} />
      </Pressable>
      {hasPending && onMarkAttendance ? (
        <View style={styles.attendanceActionBox}>
          <Button
            label={busyAttendance ? 'Recording attendance…' : 'Mark Session Attendance'}
            variant="primary"
            size="small"
            leadingIcon="check-circle"
            loading={busyAttendance}
            disabled={busyAttendance}
            onPress={onMarkAttendance}
          />
        </View>
      ) : null}
    </View>
  );
}

/** Active Home Plan summary card */
export function ActivePlan({ plan }: { plan: HomePlan }) {
  return (
    <Card
      variant="clinical"
      leadingIcon="activity"
      eyebrow={plan.is_current ? 'Current Care Plan' : 'Past Plan'}
      title={plan.title}
      trailing={
        <Tag tone={plan.is_current ? 'teal' : 'neutral'} size="compact">
          {plan.tasks?.length ? `${plan.tasks.length} tasks` : 'Active'}
        </Tag>
      }
    >
      {plan.description ? <Text style={styles.planDescription}>{plan.description}</Text> : null}
      <View style={styles.planDatesRow}>
        <View style={{ flex: 1 }}>
          <Labeled label="Start Date" value={plan.start_date?.slice(0, 10)} icon="calendar" />
        </View>
        <View style={{ flex: 1 }}>
          <Labeled label="End Date" value={plan.end_date?.slice(0, 10)} icon="calendar" />
        </View>
      </View>
    </Card>
  );
}

/** Active Diet Plan summary card */
export function DietPlanCard({ plan, onPress }: { plan: DietPlan; onPress?: () => void }) {
  return (
    <Card
      variant={onPress ? 'interactive' : 'clinical'}
      onPress={onPress}
      leadingIcon="diet"
      eyebrow="Dietary Guidance"
      title={plan.title || 'Personalized Diet Plan'}
      clinicalCategoryAccent
    >
      {plan.notes ? <Text style={styles.planDescription}>{plan.notes}</Text> : null}
      <View style={styles.planDatesRow}>
        <View style={{ flex: 1 }}>
          <Labeled label="Valid From" value={plan.start_date?.slice(0, 10)} icon="calendar" />
        </View>
        <View style={{ flex: 1 }}>
          <Labeled label="Valid To" value={plan.end_date?.slice(0, 10)} icon="calendar" />
        </View>
      </View>
    </Card>
  );
}

/** Clean key-value record inspection preview */
export function RecordPreview({ record }: { record: Record<string, unknown> }) {
  const displayKeys = Object.entries(record)
    .filter(
      ([key, value]) =>
        !key.startsWith('_') &&
        !['center_id', 'password', 'token', 'refreshToken', 'accessToken', 'history', 'data'].includes(key) &&
        value !== null &&
        value !== undefined &&
        (typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean')
    )
    .slice(0, 10);

  if (!displayKeys.length) {
    return <Text style={styles.emptyNotice}>No summary fields available.</Text>;
  }

  return (
    <View style={styles.recordPreviewContainer}>
      {displayKeys.map(([key, value]) => (
        <View key={key} style={styles.recordPreviewRow}>
          <Text style={styles.recordPreviewKey}>{key.replace(/_/g, ' ')}</Text>
          <Text style={styles.recordPreviewValue}>{String(value)}</Text>
        </View>
      ))}
    </View>
  );
}

const styles = StyleSheet.create({
  cardWrapper: {
    marginBottom: space.sm,
  },
  cardContainer: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: colors.surface,
    borderRadius: radius.card,
    borderWidth: borders.thin,
    borderColor: colors.border,
    padding: space.md,
    marginBottom: space.sm,
    ...shadow.sm,
  },
  cardContainerWithFooter: {
    marginBottom: 0,
    borderBottomLeftRadius: 0,
    borderBottomRightRadius: 0,
    borderBottomWidth: 0,
  },
  attendanceActionBox: {
    paddingHorizontal: space.md,
    paddingBottom: space.md,
    paddingTop: space.xs,
    backgroundColor: colors.surface,
    borderBottomLeftRadius: radius.card,
    borderBottomRightRadius: radius.card,
    borderWidth: borders.thin,
    borderTopWidth: borders.hairline,
    borderColor: colors.border,
  },
  cardPressed: {
    opacity: 0.78,
  },
  childAvatar: {
    marginRight: space.md,
  },
  cardContent: {
    flex: 1,
    minWidth: 0,
    paddingRight: space.sm,
  },
  cardHeaderRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: space.xs,
    marginBottom: 3,
  },
  childName: {
    ...typographyStyles.cardTitle,
    flex: 1,
  },
  childSubtitle: {
    ...typographyStyles.caption,
  },
  sessionDateBox: {
    minWidth: 68,
    paddingHorizontal: space.sm,
    paddingVertical: space.sm,
    borderRadius: radius.sm,
    backgroundColor: colors.surfaceSecondary,
    borderWidth: borders.thin,
    borderColor: colors.primaryBorder,
    justifyContent: 'center',
    alignItems: 'center',
    marginRight: space.md,
  },
  sessionTimeText: {
    ...typographyStyles.clinicalData,
    fontSize: 12,
    fontWeight: typography.weight.bold,
    color: colors.primary,
  },
  sessionTitle: {
    ...typographyStyles.cardTitle,
    textTransform: 'capitalize',
    flex: 1,
  },
  sessionSubtitle: {
    ...typographyStyles.caption,
  },
  sessionMetaChips: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.xs,
    marginTop: space.xs,
  },
  planDescription: {
    ...typographyStyles.bodySecondary,
    marginBottom: space.md,
  },
  planDatesRow: {
    flexDirection: 'row',
    marginTop: space.xs,
    gap: space.lg,
  },
  recordPreviewContainer: {
    gap: space.xs,
  },
  recordPreviewRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    paddingVertical: space.xs,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  recordPreviewKey: {
    ...typographyStyles.caption,
    textTransform: 'capitalize',
    flex: 1,
  },
  recordPreviewValue: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
    fontWeight: typography.weight.medium,
    flex: 1,
    textAlign: 'right',
  },
  emptyNotice: {
    ...typographyStyles.caption,
    fontStyle: 'italic',
  },
});
