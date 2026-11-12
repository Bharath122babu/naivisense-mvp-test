import React, { useEffect, useMemo, useState } from 'react';
import { Pressable, StyleSheet, Switch, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { asMessage } from '../../../src/api/client';
import type { CalendarBookingPreview, Child, Session } from '../../../src/data/domain';
import { data } from '../../../src/data/repositories';
import { childAge, recordId } from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
import {
  Button,
  Card,
  ConfirmationDialog,
  DateField,
  FormField,
  InlineError,
  LoadState,
  NoticeBanner,
  PageHeader,
  Screen,
  SelectField,
  Tag,
} from '../../../src/components/Ui';
import {
  DURATION_PRESETS,
  THERAPY_TYPE_OPTIONS,
  TIME_SLOT_SUGGESTIONS,
  buildBookingPreviewMessage,
  getClinicalWorkflowCapabilities,
  isValidCentreDateTime,
  isValidIsoDateKey,
  isValidTimeHHMM,
  resolveChildAssignedTherapies,
} from '../../../src/components/clinical/workflowSpecs';
import { borders, colors, radius, space, typography, typographyStyles } from '../../../src/theme/tokens';
import { useSafeBack } from '../../../src/navigation/back';

export default function NewSession() {
  const { state } = useAuth();
  const router = useRouter();
  const goBack = useSafeBack();
  const params = useLocalSearchParams<{ date?: string; childId?: string }>();
  const role = state.user?.role ?? '';
  const caps = getClinicalWorkflowCapabilities(role);
  const centreHead = role === 'center_head';

  const initialDateParam =
    typeof params.date === 'string' && isValidIsoDateKey(params.date) ? params.date : '';
  const initialChildParam =
    typeof params.childId === 'string' && /^[a-f\d]{24}$/i.test(params.childId)
      ? params.childId
      : '';

  const [childId, setChildId] = useState(initialChildParam);
  const [type, setType] = useState<string>('speech');
  const [therapistId, setTherapistId] = useState('');
  const [datePart, setDatePart] = useState(initialDateParam);
  const [timePart, setTimePart] = useState('10:00');
  const [duration, setDuration] = useState('45');
  const [mode, setMode] = useState<'offline' | 'online'>('offline');
  const [location, setLocation] = useState('');
  const [overrideAvailability, setOverrideAvailability] = useState(false);

  const [preview, setPreview] = useState<CalendarBookingPreview | null>(null);
  const [previewLoading, setPreviewLoading] = useState(false);
  const [confirmOpen, setConfirmOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const children = useRemote(() => data.children.list(), [state.user?._id]);
  const clinicians = useRemote(
    () => (centreHead ? data.users.therapists() : Promise.resolve([])),
    [state.user?._id, centreHead]
  );
  const context = useRemote(() => data.sessions.calendarContext(), [state.user?._id]);

  // Seed default date from centre clock when not prefilled from calendar
  useEffect(() => {
    const serverDate = context.data?.center_now?.slice(0, 10);
    if (!datePart && serverDate && isValidIsoDateKey(serverDate)) {
      setDatePart(serverDate);
    }
  }, [context.data?.center_now, datePart]);

  const selectedChild: Child | undefined = useMemo(
    () => (children.data ?? []).find((c) => recordId(c) === childId),
    [children.data, childId]
  );

  const childAssignments = useMemo(
    () => resolveChildAssignedTherapies(selectedChild),
    [selectedChild]
  );

  // Auto-select the first assigned discipline when selecting a child
  useEffect(() => {
    if (!selectedChild || !childAssignments.length) return;
    const validForChild = childAssignments.some((a) => a.therapyType === type);
    if (!validForChild) {
      setType(childAssignments[0]!.therapyType);
      setTherapistId('');
    }
  }, [selectedChild, childAssignments, type]);

  const eligibleClinicians = useMemo(
    () =>
      (clinicians.data ?? []).filter((staff) =>
        (Array.isArray(staff.children) ? staff.children : []).some((x: unknown) => {
          if (!x || typeof x !== 'object') return false;
          const row = x as Record<string, unknown>;
          return recordId(row) === childId && row.therapy_type === type;
        })
      ),
    [clinicians.data, childId, type]
  );

  // Auto-select single matching clinician for centre_head clarity
  useEffect(() => {
    if (centreHead && eligibleClinicians.length === 1 && !therapistId) {
      setTherapistId(recordId(eligibleClinicians[0]));
    }
  }, [centreHead, eligibleClinicians, therapistId]);

  const effectiveTherapistId = centreHead ? therapistId : recordId(state.user);

  // Live Google Calendar / Meet delivery preview when core selections are ready
  useEffect(() => {
    let active = true;
    if (!caps.canScheduleSession || !childId || !effectiveTherapistId) {
      setPreview(null);
      return;
    }
    setPreviewLoading(true);
    data.sessions
      .calendarBookingPreview({
        child_id: childId,
        mode,
        therapist_id: centreHead ? effectiveTherapistId : undefined,
      })
      .then((res) => {
        if (active) setPreview(res);
      })
      .catch(() => {
        if (active) setPreview(null);
      })
      .finally(() => {
        if (active) setPreviewLoading(false);
      });
    return () => {
      active = false;
    };
  }, [caps.canScheduleSession, childId, mode, effectiveTherapistId, centreHead]);

  const combinedLocal = `${datePart.trim()}T${timePart.trim()}`;
  const validStamp = isValidCentreDateTime(combinedLocal);
  const durationNum = Number(duration);
  const validDuration =
    Number.isInteger(durationNum) && durationNum >= 15 && durationNum <= 240;

  async function create() {
    setConfirmOpen(false);
    if (!caps.canScheduleSession) {
      setError('Only a centre head or therapist may schedule sessions.');
      return;
    }
    if (!childId) {
      setError('Select a child before booking.');
      return;
    }
    if (centreHead && !therapistId) {
      setError('Select an assigned clinician for this discipline.');
      return;
    }
    if (!isValidIsoDateKey(datePart.trim())) {
      setError('Enter a valid appointment date (YYYY-MM-DD).');
      return;
    }
    if (!isValidTimeHHMM(timePart.trim()) || !validStamp) {
      setError('Enter a valid 24-hour start time (HH:MM, e.g. 14:30).');
      return;
    }
    if (!validDuration) {
      setError('Duration must be a whole number between 15 and 240 minutes.');
      return;
    }
    if (mode === 'offline' && location.length > 2000) {
      setError('Location must be 2,000 characters or fewer.');
      return;
    }

    setBusy(true);
    setError(null);
    try {
      const created: Session = await data.sessions.create({
        child_id: childId,
        therapist_id: effectiveTherapistId,
        type,
        mode,
        duration_min: durationNum,
        scheduled_local: combinedLocal,
        override_availability: caps.canOverrideAvailability ? overrideAvailability : false,
        ...(mode === 'offline' && location.trim() ? { offline_location: location.trim() } : {}),
      });
      router.replace({ pathname: '/(app)/session/[id]', params: { id: created._id } });
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Screen>
      <PageHeader
        eyebrow="Clinical Scheduling"
        title="Schedule Appointment"
        subtitle={
          context.data?.timezone
            ? `Centre timezone: ${context.data.timezone}`
            : 'Validated against clinician availability'
        }
        onBack={goBack}
      />

      {!caps.canScheduleSession ? (
        <NoticeBanner
          tone="warning"
          title="Scheduling Restricted"
          message="Only Centre Heads and Therapists can schedule therapy sessions. Lead clinicians and specialists can review sessions on the Calendar."
        />
      ) : (
        <>
          {/* Step 1: Child & Therapy Discipline */}
          <Card
            variant="clinical"
            leadingIcon="users"
            eyebrow="Step 1 of 3"
            title="Child & Therapy Discipline"
          >
            <LoadState
              loading={children.loading}
              error={children.error}
              retry={() => void children.reload()}
            >
              <SelectField
                label="Select Child"
                value={childId}
                options={(children.data ?? []).map((c) => {
                  const age = childAge(c);
                  return {
                    value: recordId(c),
                    label: c.name,
                    description: age === null ? 'Care record' : `${age} yrs`,
                  };
                })}
                onSelect={(val) => {
                  setChildId(val);
                  setTherapistId('');
                }}
                placeholder="Choose child profile…"
                leadingIcon="users"
                required
              />
            </LoadState>

            <Text style={localStyles.subLabel}>Therapy Discipline</Text>
            <View style={localStyles.chipRow}>
              {THERAPY_TYPE_OPTIONS.map((opt) => {
                const active = type === opt.value;
                const assigned =
                  childAssignments.length === 0 ||
                  childAssignments.some((a) => a.therapyType === opt.value);
                return (
                  <Pressable
                    key={opt.value}
                    accessibilityRole="button"
                    accessibilityState={{ selected: active }}
                    onPress={() => {
                      setType(opt.value);
                      setTherapistId('');
                    }}
                    style={[
                      localStyles.chip,
                      active && localStyles.chipActive,
                      !assigned && childId ? localStyles.chipMuted : null,
                    ]}
                  >
                    <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                      {opt.label}
                    </Text>
                  </Pressable>
                );
              })}
            </View>
            {childId && childAssignments.length > 0 && !childAssignments.some((a) => a.therapyType === type) ? (
              <View style={{ marginBottom: space.sm }}>
                <NoticeBanner
                  tone="info"
                  title="Discipline Assignment Check"
                  message="Only disciplines assigned to this child in their care profile can be booked."
                />
              </View>
            ) : null}

            {centreHead ? (
              <LoadState
                loading={clinicians.loading}
                error={clinicians.error}
                retry={() => void clinicians.reload()}
              >
                <SelectField
                  label="Assigned Clinician"
                  value={therapistId}
                  options={eligibleClinicians.map((person) => ({
                    value: recordId(person),
                    label: String(person.name || 'Clinician'),
                    description: String(person.role || 'therapist').replace(/_/g, ' '),
                  }))}
                  onSelect={(val) => setTherapistId(val)}
                  placeholder={
                    childId
                      ? eligibleClinicians.length
                        ? 'Choose assigned clinician…'
                        : 'No clinician assigned for this discipline'
                      : 'Select a child first…'
                  }
                  disabled={!childId || eligibleClinicians.length === 0}
                  leadingIcon="user"
                  required
                />
              </LoadState>
            ) : null}
          </Card>

          {/* Step 2: Date, Time & Duration */}
          <Card
            variant="standard"
            leadingIcon="calendar"
            eyebrow="Step 2 of 3"
            title="Date, Start Time & Duration"
            subtitle={
              context.data?.center_now
                ? `Server centre clock: ${context.data.center_now.slice(0, 16).replace('T', ' ')}`
                : undefined
            }
            trailing={context.data ? <Tag tone="teal" size="compact">{context.data.timezone}</Tag> : undefined}
            style={{ marginTop: space.md }}
          >
            <DateField
              label="Appointment Date (Centre Local)"
              value={datePart}
              onChange={setDatePart}
              allowTodayAction={false}
              required
            />

            <Text style={localStyles.subLabel}>Quick Time Slots</Text>
            <View style={localStyles.chipRow}>
              {TIME_SLOT_SUGGESTIONS.map((slot) => {
                const active = timePart.trim() === slot;
                return (
                  <Pressable
                    key={slot}
                    accessibilityRole="button"
                    accessibilityState={{ selected: active }}
                    onPress={() => setTimePart(slot)}
                    style={[localStyles.chip, active && localStyles.chipActive]}
                  >
                    <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                      {slot}
                    </Text>
                  </Pressable>
                );
              })}
            </View>

            <FormField
              label="Start Time (24-hour HH:MM)"
              value={timePart}
              onChange={setTimePart}
              placeholder="14:30"
              icon="clock"
              maxLength={5}
              helperText="Tap a quick slot above or enter any 24h centre time."
              required
            />

            <Text style={localStyles.subLabel}>Duration</Text>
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
              label="Custom Duration (15–240 minutes)"
              value={duration}
              onChange={setDuration}
              type="number"
              maxLength={3}
              required
            />
          </Card>

          {/* Step 3: Delivery Format, Room & Calendar Delivery Preview */}
          <Card
            variant="standard"
            leadingIcon={mode === 'online' ? 'video' : 'centres'}
            eyebrow="Step 3 of 3"
            title="Delivery Format & Confirmation"
            style={{ marginTop: space.md }}
          >
            <Text style={localStyles.subLabel}>Delivery Format</Text>
            <View style={localStyles.chipRow}>
              {(
                [
                  { id: 'offline', label: 'In-Centre (Physical)' },
                  { id: 'online', label: 'Tele-Therapy (Online)' },
                ] as const
              ).map((m) => {
                const active = mode === m.id;
                return (
                  <Pressable
                    key={m.id}
                    accessibilityRole="button"
                    accessibilityState={{ selected: active }}
                    onPress={() => setMode(m.id)}
                    style={[localStyles.chip, active && localStyles.chipActive]}
                  >
                    <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                      {m.label}
                    </Text>
                  </Pressable>
                );
              })}
            </View>

            {mode === 'offline' ? (
              <FormField
                label="Therapy Room / Clinical Cabin (Optional)"
                value={location}
                onChange={setLocation}
                placeholder="e.g. Room 2B – Sensory Integration Lab"
                helperText="Visible on the appointment summary for families and staff."
              />
            ) : null}

            <View style={{ marginBottom: space.md }}>
              <NoticeBanner
                tone={mode === 'online' && preview?.google_connected ? 'teal' : 'info'}
                title={previewLoading ? 'Checking Google Calendar Preview…' : 'Calendar & Meet Delivery'}
                message={buildBookingPreviewMessage(preview)}
              />
            </View>

            {caps.canOverrideAvailability ? (
              <View style={localStyles.switchRow}>
                <View style={{ flex: 1, paddingRight: space.md }}>
                  <Text style={localStyles.switchTitle}>Override Clinician Availability</Text>
                  <Text style={localStyles.switchSub}>
                    Centre Head override allows booking outside configured availability windows (audited).
                  </Text>
                </View>
                <Switch
                  accessibilityLabel="Override clinician availability"
                  value={overrideAvailability}
                  onValueChange={setOverrideAvailability}
                />
              </View>
            ) : null}

            <InlineError message={error} />

            <Button
              label="Confirm & Book Session"
              variant="primary"
              leadingIcon="check-circle"
              loading={busy}
              disabled={!context.data || !childId || !validStamp || !validDuration || (centreHead && !therapistId)}
              onPress={() => setConfirmOpen(true)}
            />
          </Card>

          <ConfirmationDialog
            visible={confirmOpen}
            title="Confirm Clinical Booking?"
            message={`Book ${type.replace(/_/g, ' ')} session for ${selectedChild?.name || 'selected child'} on ${datePart} at ${timePart} (${duration} mins, ${context.data?.timezone || 'centre time'})?`}
            confirmLabel="Book Appointment"
            loading={busy}
            onCancel={() => setConfirmOpen(false)}
            onConfirm={() => void create()}
          />
        </>
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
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
  chipMuted: {
    opacity: 0.55,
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
    marginBottom: space.md,
  },
  switchTitle: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.callout,
  },
  switchSub: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
});
