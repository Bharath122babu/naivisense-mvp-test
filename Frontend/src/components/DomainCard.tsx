import React from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { Panel, Labeled, Tag, type Tone } from './Ui';
import { Icon } from './Icons';
import type { Child, Session, HomePlan, DietPlan } from '../data/domain';
import { childAge, sessionCentreDate } from '../data/domain';
import { color, round, shadow, space, typography } from '../theme/tokens';

function getInitials(name: string): string {
  const parts = name.trim().split(/\s+/);
  if (parts.length >= 2 && parts[0] && parts[1]) {
    const first = parts[0][0] ?? '';
    const second = parts[1][0] ?? '';
    return (first + second).toUpperCase();
  }
  return name.slice(0, 2).toUpperCase();
}

/** Professional child card with avatar, age, clinical tags, and chevron */
export function ChildCard({ child, onPress }: { child: Child; onPress(): void }) {
  const age = childAge(child);
  const diagnosis = Array.isArray(child.diagnosis) ? child.diagnosis.join(', ') : child.diagnosis;
  const initials = getInitials(child.name || 'Child');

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
      <View style={styles.childAvatarCircle}>
        <Text style={styles.childAvatarText}>{initials}</Text>
      </View>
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
      <Icon name="chevron-right" size={18} color={color.inkMuted} />
    </Pressable>
  );
}

/** Formatted session card with date indicator, status badge, and chevron */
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
  const name = session.session_type || session.therapy_type || session.type || 'Therapy session';
  const dateStr = sessionCentreDate(session);
  const status = session.status || 'Scheduled';

  let statusTone: Tone = 'blue';
  const statusLower = status.toLowerCase();
  if (statusLower === 'completed') statusTone = 'green';
  else if (statusLower === 'in_progress' || statusLower === 'in-progress') statusTone = 'amber';
  else if (statusLower === 'cancelled') statusTone = 'red';

  const hasPending = session.hasPendingAttendance === true;

  return (
    <View style={styles.cardWrapper}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={`Session: ${name}`}
        onPress={onPress}
        style={({ pressed }) => [styles.cardContainer, pressed && styles.cardPressed]}
      >
        <View style={styles.sessionDateBox}>
          <Icon name="calendar" size={18} color={color.primary} />
        </View>
        <View style={styles.cardContent}>
          <View style={styles.cardHeaderRow}>
            <Text style={styles.sessionTitle} numberOfLines={1}>
              {name.replace(/_/g, ' ')}
            </Text>
            <Tag tone={statusTone} size="compact">
              {status.replace(/_/g, ' ')}
            </Tag>
          </View>
          <Text style={styles.sessionSubtitle} numberOfLines={1}>
            {dateStr}
          </Text>
          {hasPending ? (
            <View style={{ marginTop: space.xs }}>
              <Tag tone="amber" size="compact">
                Attendance Check-in Pending
              </Tag>
            </View>
          ) : null}
        </View>
        <Icon name="chevron-right" size={18} color={color.inkMuted} />
      </Pressable>
      {hasPending && onMarkAttendance ? (
        <View style={styles.attendanceActionBox}>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Mark Attendance"
            disabled={busyAttendance}
            onPress={onMarkAttendance}
            style={({ pressed }) => [
              styles.attendanceBtn,
              pressed && styles.attendanceBtnPressed,
              busyAttendance && styles.attendanceBtnDisabled,
            ]}
          >
            <Icon name="check-circle" size={16} color={color.inkInverse} />
            <Text style={styles.attendanceBtnText}>
              {busyAttendance ? 'Recording attendance...' : 'Mark Session Attendance'}
            </Text>
          </Pressable>
        </View>
      ) : null}
    </View>
  );
}

/** Active Home Plan summary card */
export function ActivePlan({ plan }: { plan: HomePlan }) {
  return (
    <Panel style={styles.planPanel}>
      <View style={styles.planHeader}>
        <View style={styles.planHeaderIcon}>
          <Icon name="activity" size={18} color={color.teal} />
        </View>
        <View style={{ flex: 1 }}>
          <Tag tone={plan.is_current ? 'teal' : 'neutral'} size="compact">
            {plan.is_current ? 'Current Care Plan' : 'Past Plan'}
          </Tag>
          <Text style={styles.planTitle}>{plan.title}</Text>
        </View>
      </View>
      {!!plan.description && <Text style={styles.planDescription}>{plan.description}</Text>}
      <View style={styles.planDatesRow}>
        <View style={{ flex: 1 }}>
          <Labeled label="Start Date" value={plan.start_date?.slice(0, 10)} icon="calendar" />
        </View>
        <View style={{ flex: 1 }}>
          <Labeled label="End Date" value={plan.end_date?.slice(0, 10)} icon="calendar" />
        </View>
      </View>
    </Panel>
  );
}

/** Active Diet Plan summary card */
export function DietPlanCard({ plan, onPress }: { plan: DietPlan; onPress?: () => void }) {
  return (
    <Panel style={styles.planPanel} onPress={onPress}>
      <View style={styles.planHeader}>
        <View style={[styles.planHeaderIcon, { backgroundColor: '#FEF3C7' }]}>
          <Icon name="diet" size={18} color={color.warning} />
        </View>
        <View style={{ flex: 1 }}>
          <Tag tone="amber" size="compact">
            Dietary Guidance
          </Tag>
          <Text style={styles.planTitle}>{plan.title || 'Personalized Diet Plan'}</Text>
        </View>
      </View>
      {plan.notes ? <Text style={styles.planDescription}>{plan.notes}</Text> : null}
      <View style={styles.planDatesRow}>
        <View style={{ flex: 1 }}>
          <Labeled label="Valid From" value={plan.start_date?.slice(0, 10)} />
        </View>
        <View style={{ flex: 1 }}>
          <Labeled label="Valid To" value={plan.end_date?.slice(0, 10)} />
        </View>
      </View>
    </Panel>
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
    backgroundColor: color.surface,
    borderRadius: round.lg,
    borderWidth: 1,
    borderColor: color.border,
    padding: space.md,
    ...shadow.sm,
  },
  attendanceActionBox: {
    paddingHorizontal: space.md,
    paddingBottom: space.sm,
    backgroundColor: color.surface,
    borderBottomLeftRadius: round.lg,
    borderBottomRightRadius: round.lg,
    borderWidth: 1,
    borderTopWidth: 0,
    borderColor: color.border,
    marginTop: -round.sm,
  },
  attendanceBtn: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: space.xs,
    backgroundColor: color.teal,
    paddingVertical: space.sm,
    borderRadius: round.md,
  },
  attendanceBtnPressed: {
    backgroundColor: color.tealDeep,
  },
  attendanceBtnDisabled: {
    opacity: 0.6,
  },
  attendanceBtnText: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
    color: color.inkInverse,
  },
  cardPressed: {
    opacity: 0.75,
  },
  childAvatarCircle: {
    width: 44,
    height: 44,
    borderRadius: round.full,
    backgroundColor: color.primaryPale,
    borderWidth: 1,
    borderColor: color.primaryBorder,
    justifyContent: 'center',
    alignItems: 'center',
    marginRight: space.md,
  },
  childAvatarText: {
    color: color.primary,
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
  },
  cardContent: {
    flex: 1,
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
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
    color: color.ink,
    flex: 1,
  },
  childSubtitle: {
    fontSize: typography.size.small,
    color: color.inkMuted,
  },
  sessionDateBox: {
    width: 42,
    height: 42,
    borderRadius: round.md,
    backgroundColor: color.primaryPale,
    justifyContent: 'center',
    alignItems: 'center',
    marginRight: space.md,
  },
  sessionTitle: {
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
    color: color.ink,
    textTransform: 'capitalize',
    flex: 1,
  },
  sessionSubtitle: {
    fontSize: typography.size.small,
    color: color.inkMuted,
  },
  planPanel: {
    borderLeftWidth: 4,
    borderLeftColor: color.teal,
  },
  planHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    marginBottom: space.sm,
  },
  planHeaderIcon: {
    width: 38,
    height: 38,
    borderRadius: round.md,
    backgroundColor: color.tealPale,
    justifyContent: 'center',
    alignItems: 'center',
  },
  planTitle: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
    marginTop: 2,
  },
  planDescription: {
    fontSize: typography.size.body,
    color: color.inkSecondary,
    lineHeight: 20,
    marginBottom: space.md,
  },
  planDatesRow: {
    flexDirection: 'row',
    marginTop: space.sm,
    gap: space.lg,
  },
  recordPreviewContainer: {
    gap: space.xs,
  },
  recordPreviewRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    paddingVertical: space.xs,
    borderBottomWidth: StyleSheet.hairlineWidth,
    borderBottomColor: color.divider,
  },
  recordPreviewKey: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    textTransform: 'capitalize',
    flex: 1,
  },
  recordPreviewValue: {
    fontSize: typography.size.small,
    color: color.ink,
    fontWeight: typography.weight.medium,
    flex: 1,
    textAlign: 'right',
  },
  emptyNotice: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    fontStyle: 'italic',
  },
});
