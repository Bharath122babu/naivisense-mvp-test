import React, { useEffect, useState } from 'react';
import { Pressable, StyleSheet, Switch, Text, View } from 'react-native';
import { asMessage } from '../api/client';
import { data } from '../data/repositories';
import { workflows } from '../api/workflowRuntime';
import type { Session } from '../data/domain';
import { borders, colors, radius, space, typography, typographyStyles } from '../theme/tokens';
import {
  Button,
  Card,
  ConfirmationDialog,
  DateField,
  FormField,
  InlineError,
  NoticeBanner,
} from './Ui';
import {
  DURATION_PRESETS,
  getClinicalWorkflowCapabilities,
  isValidCentreDateTime,
  isValidIsoDateKey,
  isValidTimeHHMM,
} from './clinical/workflowSpecs';

/** Schedule edits retain server optimistic concurrency, centre-local time checks, and RBAC override. */
export function SessionEditPanel({
  session,
  role,
  onSaved,
}: {
  session: Session;
  role: string;
  onSaved: () => Promise<void>;
}) {
  const caps = getClinicalWorkflowCapabilities(role);
  const canEdit = caps.canEditScheduledSession && session.status === 'scheduled';

  const initialWall = (session.center_scheduled_at ?? '').slice(0, 16);
  const [datePart, setDatePart] = useState(initialWall.slice(0, 10));
  const [timePart, setTimePart] = useState(initialWall.slice(11, 16) || '10:00');
  const [duration, setDuration] = useState(String(session.duration_min ?? 45));
  const [mode, setMode] = useState<'offline' | 'online'>(
    session.mode === 'online' ? 'online' : 'offline'
  );
  const [location, setLocation] = useState(session.offline_location ?? '');
  const [overrideAvailability, setOverrideAvailability] = useState(false);

  const [expanded, setExpanded] = useState(false);
  const [confirmKind, setConfirmKind] = useState<'update' | 'cancel' | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [feedback, setFeedback] = useState<string | null>(null);

  useEffect(() => {
    const wall = (session.center_scheduled_at ?? '').slice(0, 16);
    setDatePart(wall.slice(0, 10));
    setTimePart(wall.slice(11, 16) || '10:00');
    setDuration(String(session.duration_min ?? 45));
    setMode(session.mode === 'online' ? 'online' : 'offline');
    setLocation(session.offline_location ?? '');
    setOverrideAvailability(false);
    setError(null);
  }, [
    session._id,
    session.updated_at,
    session.center_scheduled_at,
    session.duration_min,
    session.mode,
    session.offline_location,
  ]);

  if (!canEdit) return null;

  const combinedLocal = `${datePart.trim()}T${timePart.trim()}`;
  const durationNum = Number(duration);
  const modeOrLocChanged =
    mode !== (session.mode === 'online' ? 'online' : 'offline') ||
    (mode === 'offline' && location.trim() !== (session.offline_location ?? '').trim()) ||
    overrideAvailability;

  async function runUpdate() {
    setConfirmKind(null);
    if (!session.updated_at) {
      setError('Server revision missing. Reload before editing.');
      return;
    }
    if (!isValidIsoDateKey(datePart.trim())) {
      setError('Enter a valid centre date (YYYY-MM-DD).');
      return;
    }
    if (!isValidTimeHHMM(timePart.trim())) {
      setError('Enter time in 24-hour HH:MM format (e.g. 14:30).');
      return;
    }
    if (!isValidCentreDateTime(combinedLocal)) {
      setError('Use valid centre-local date and time.');
      return;
    }
    if (!Number.isInteger(durationNum) || durationNum < 15 || durationNum > 240) {
      setError('Duration must be an integer between 15 and 240 minutes.');
      return;
    }
    if (mode === 'offline' && location.length > 2000) {
      setError('Location must be at most 2,000 characters.');
      return;
    }

    setBusy(true);
    setError(null);
    setFeedback(null);
    try {
      if (modeOrLocChanged) {
        await data.sessions.update(session._id, {
          scheduled_local: combinedLocal,
          duration_min: durationNum,
          mode,
          ...(mode === 'offline' ? { offline_location: location.trim() || null } : {}),
          override_availability: caps.canOverrideAvailability ? overrideAvailability : false,
          expected_edit_version: session.updated_at,
        });
      } else {
        await workflows.updateSession(session._id, session.updated_at, combinedLocal, durationNum);
      }
      setExpanded(false);
      await onSaved();
      setFeedback('Appointment schedule updated in the centre calendar.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function runCancel() {
    setConfirmKind(null);
    if (!session.updated_at) {
      setError('Server revision missing. Reload before cancelling.');
      return;
    }
    setBusy(true);
    setError(null);
    setFeedback(null);
    try {
      await workflows.cancelSession(session._id, session.updated_at);
      await onSaved();
      setFeedback('Appointment cancelled and relevant notifications queued.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Card
      variant="standard"
      leadingIcon="edit"
      eyebrow="Appointment Administration"
      title="Reschedule or Cancel"
      subtitle={
        session.center_timezone
          ? `Validated in ${session.center_timezone}`
          : 'Validated against clinician availability'
      }
      style={localStyles.card}
    >
      {feedback ? <NoticeBanner tone="teal" title="Appointment Updated" message={feedback} /> : null}
      <InlineError message={error} />

      {!expanded ? (
        <View style={localStyles.collapsedBar}>
          <Button
            label="Reschedule / Edit Details"
            variant="secondary"
            size="small"
            leadingIcon="calendar"
            fullWidth={false}
            onPress={() => setExpanded(true)}
          />
          <Button
            label="Cancel Appointment"
            variant="destructive"
            size="small"
            leadingIcon="x-circle"
            fullWidth={false}
            disabled={!session.updated_at || busy}
            onPress={() => setConfirmKind('cancel')}
          />
        </View>
      ) : (
        <View style={localStyles.formBody}>
          <View style={localStyles.twoColRow}>
            <View style={localStyles.colHalf}>
              <DateField
                label="Date (Centre Local)"
                value={datePart}
                onChange={setDatePart}
                allowTodayAction={false}
                required
              />
            </View>
            <View style={localStyles.colHalf}>
              <FormField
                label="Start Time (24h HH:MM)"
                value={timePart}
                onChange={setTimePart}
                placeholder="14:30"
                icon="clock"
                maxLength={5}
                helperText="Centre local time"
                required
              />
            </View>
          </View>

          <Text style={localStyles.subLabel}>Duration (minutes)</Text>
          <View style={localStyles.chipRow}>
            {DURATION_PRESETS.map((preset) => {
              const active = duration === String(preset);
              return (
                <Pressable
                  key={preset}
                  accessibilityRole="button"
                  accessibilityState={{ selected: active }}
                  onPress={() => setDuration(String(preset))}
                  style={[localStyles.chip, active && localStyles.chipActive]}
                >
                  <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                    {preset} min
                  </Text>
                </Pressable>
              );
            })}
          </View>

          <FormField
            label="Custom Duration (15–240 min)"
            value={duration}
            onChange={setDuration}
            type="number"
            maxLength={3}
          />

          <Text style={localStyles.subLabel}>Delivery Format</Text>
          <View style={localStyles.chipRow}>
            {(['offline', 'online'] as const).map((m) => {
              const active = mode === m;
              return (
                <Pressable
                  key={m}
                  accessibilityRole="button"
                  accessibilityState={{ selected: active }}
                  onPress={() => setMode(m)}
                  style={[localStyles.chip, active && localStyles.chipActive]}
                >
                  <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                    {m === 'offline' ? 'In-Centre' : 'Online (Meet)'}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          {mode === 'offline' ? (
            <FormField
              label="Room / Clinic Location"
              value={location}
              onChange={setLocation}
              placeholder="e.g. Room 2B – Sensory Lab"
            />
          ) : null}

          {caps.canOverrideAvailability ? (
            <View style={localStyles.switchRow}>
              <View style={{ flex: 1, paddingRight: space.md }}>
                <Text style={localStyles.switchTitle}>Override Clinician Availability</Text>
                <Text style={localStyles.switchSub}>
                  Centre Head exception: schedule outside configured availability slots (audited).
                </Text>
              </View>
              <Switch
                accessibilityLabel="Override clinician availability"
                value={overrideAvailability}
                onValueChange={setOverrideAvailability}
              />
            </View>
          ) : null}

          <View style={localStyles.actionRow}>
            <Button
              label="Close"
              variant="outline"
              size="small"
              fullWidth={false}
              disabled={busy}
              onPress={() => {
                setExpanded(false);
                setError(null);
              }}
            />
            <Button
              label="Save Rescheduled Session"
              variant="primary"
              size="small"
              leadingIcon="check"
              fullWidth={false}
              loading={busy}
              disabled={!session.updated_at}
              onPress={() => setConfirmKind('update')}
            />
          </View>
        </View>
      )}

      <ConfirmationDialog
        visible={confirmKind !== null}
        title={
          confirmKind === 'cancel' ? 'Cancel Scheduled Appointment?' : 'Save Schedule Changes?'
        }
        message={
          confirmKind === 'cancel'
            ? 'This will cancel the scheduled session and notify the family and clinician.'
            : `Update this session to ${datePart} at ${timePart} (${duration} mins)? Availability and conflicts will be checked.`
        }
        confirmLabel={confirmKind === 'cancel' ? 'Cancel Appointment' : 'Save Schedule'}
        destructive={confirmKind === 'cancel'}
        loading={busy}
        onCancel={() => setConfirmKind(null)}
        onConfirm={() => {
          if (confirmKind === 'cancel') void runCancel();
          else if (confirmKind === 'update') void runUpdate();
        }}
      />
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    marginTop: space.md,
  },
  collapsedBar: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginTop: space.xs,
  },
  formBody: {
    marginTop: space.sm,
  },
  twoColRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  colHalf: {
    flex: 1,
    minWidth: 136,
  },
  subLabel: {
    ...typographyStyles.label,
    color: colors.textSecondary,
    marginBottom: space.xs,
    marginTop: space.xs,
  },
  chipRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginBottom: space.md,
  },
  chip: {
    paddingHorizontal: space.md,
    paddingVertical: space.xs + 2,
    borderRadius: radius.chip,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surfaceSecondary,
    minHeight: 38,
    justifyContent: 'center',
  },
  chipActive: {
    backgroundColor: colors.primaryPale,
    borderColor: colors.primary,
  },
  chipText: {
    ...typographyStyles.caption,
    fontWeight: typography.weight.medium,
    color: colors.textSecondary,
  },
  chipTextActive: {
    color: colors.primary,
    fontWeight: typography.weight.semibold,
  },
  switchRow: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingVertical: space.sm,
    borderTopWidth: borders.hairline,
    borderTopColor: colors.borderSubtle,
    marginBottom: space.sm,
  },
  switchTitle: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.callout,
  },
  switchSub: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  actionRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'flex-end',
    gap: space.sm,
    marginTop: space.xs,
  },
});
