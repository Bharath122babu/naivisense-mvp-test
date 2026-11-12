import React, { useMemo, useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../../src/auth/AuthProvider';
import { api } from '../../../src/api/session';
import { asMessage } from '../../../src/api/client';
import type { Child, Session } from '../../../src/data/domain';
import { data } from '../../../src/data/repositories';
import { recordId, prettyDate, childAge } from '../../../src/data/domain';
import { useRemote } from '../../../src/hooks/useRemote';
import {
  Action,
  AppHeader,
  Heading,
  InlineError,
  Input,
  LoadState,
  NoticeBanner,
  Panel,
  RecordRow,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../../src/components/Ui';
import { color, radius, typography } from '../../../src/theme/tokens';
import { Icon } from '../../../src/components/Icons';
import { useSafeBack } from '../../../src/navigation/back';

const therapies = [
  'speech',
  'ot',
  'behavior',
  'special_ed',
  'physical',
  'social_skills',
  'sensory_integration',
  'aba',
] as const;

function Choices<T extends string>({
  options,
  selected,
  onPick,
  formatLabel,
}: {
  options: readonly T[];
  selected: T;
  onPick: (value: T) => void;
  formatLabel?: (v: T) => string;
}) {
  return (
    <View style={localStyles.chipGroup}>
      {options.map((opt) => {
        const isSelected = selected === opt;
        const text = formatLabel ? formatLabel(opt) : opt.replace(/_/g, ' ');
        return (
          <Pressable
            key={opt}
            accessibilityRole="radio"
            accessibilityState={{ checked: isSelected }}
            onPress={() => onPick(opt)}
            style={[localStyles.chip, isSelected && localStyles.chipSelected]}
          >
            <Text style={[localStyles.chipText, isSelected && localStyles.chipTextSelected]}>
              {text.charAt(0).toUpperCase() + text.slice(1)}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}

export default function NewSession() {
  const { state } = useAuth();
  const router = useRouter();
  const goBack = useSafeBack();
  const [childId, setChildId] = useState('');
  const [type, setType] = useState<string>('speech');
  const [mode, setMode] = useState<'offline' | 'online'>('offline');
  const [local, setLocal] = useState('');
  const [duration, setDuration] = useState('45');
  const [location, setLocation] = useState('');
  const [therapistId, setTherapistId] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const centreHead = state.user?.role === 'center_head';
  const children = useRemote(() => data.children.list(), [state.user?._id]);
  const clinicians = useRemote(
    () => (centreHead ? data.users.therapists() : Promise.resolve([])),
    [state.user?._id]
  );
  const context = useRemote(
    () => api.get<{ timezone: string; center_now: string }>('/sessions/calendar-context'),
    [state.user?._id]
  );

  const filtered = useMemo(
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

  const canWrite = state.user?.role === 'center_head' || state.user?.role === 'therapist';
  const stamp = /^\d{4}-\d\d-\d\dT\d\d:\d\d$/.test(local);

  async function create() {
    if (!canWrite) {
      setError('Only a centre head or therapist may schedule sessions.');
      return;
    }
    if (
      !childId ||
      !stamp ||
      !Number.isInteger(Number(duration)) ||
      Number(duration) < 15 ||
      Number(duration) > 240 ||
      (centreHead && !therapistId) ||
      (!centreHead && !state.user?._id)
    ) {
      setError(
        'Select a child, assigned therapist, valid centre-local date/time and duration between 15–240 minutes.'
      );
      return;
    }
    if (mode === 'offline' && location.length > 2000) {
      setError('Location exceeds 2,000 characters.');
      return;
    }
    setBusy(true);
    setError(null);
    try {
      const payload = {
        child_id: childId,
        therapist_id: centreHead ? therapistId : recordId(state.user),
        type,
        mode,
        duration_min: Number(duration),
        scheduled_local: local,
        ...(mode === 'offline' && location.trim() ? { offline_location: location.trim() } : {}),
      };
      const created = await api.post<Session>('/sessions', payload);
      router.replace({ pathname: '/(app)/session/[id]', params: { id: created._id } });
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Screen>
      <AppHeader
        title="Schedule Clinical Session"
        subtitle="New Care Appointment"
        onBack={goBack}
      />

      <Heading
        eyebrow="Clinical Scheduling"
        title="Book Therapy Appointment"
        description="Bookings are validated against clinician availability, care plan authorizations and center timezone rules by the backend."
      />

      {!canWrite ? (
        <Panel style={{ padding: 16 }}>
          <Text style={styles.body}>Your account role cannot schedule clinical appointments.</Text>
        </Panel>
      ) : (
        <>
          {/* Step 1: Select Child */}
          <SectionHeading>1. Select Patient / Child</SectionHeading>
          <LoadState loading={children.loading} error={children.error} retry={() => void children.reload()}>
            <View style={{ gap: 6 }}>
              {(children.data ?? []).map((child) => (
                <Panel key={child._id} style={{ paddingVertical: 4 }}>
                  <RecordRow
                    title={child.name}
                    description={`ID: ${child._id.slice(-6)} · Age: ${childAge(child) ?? 'Not recorded'}`}
                    right={childId === child._id ? 'Selected' : undefined}
                    onPress={() => {
                      setChildId(child._id);
                      setTherapistId('');
                    }}
                  />
                </Panel>
              ))}
            </View>
          </LoadState>

          {/* Step 2: Therapy Type */}
          <SectionHeading>2. Therapy Discipline</SectionHeading>
          <Choices
            options={therapies}
            selected={type as any}
            onPick={(value) => {
              setType(value);
              setTherapistId('');
            }}
          />

          {/* Step 3 (Centre Head): Assigned Clinician */}
          {centreHead && (
            <>
              <SectionHeading>3. Assigned Clinician</SectionHeading>
              <LoadState loading={clinicians.loading} error={clinicians.error} retry={() => void clinicians.reload()}>
                <View style={{ gap: 6 }}>
                  {filtered.map((person) => (
                    <Panel key={recordId(person)} style={{ paddingVertical: 4 }}>
                      <RecordRow
                        title={String(person.name || 'Assigned Therapist')}
                        description={String(person.role || 'Therapist').replace(/_/g, ' ')}
                        right={therapistId === recordId(person) ? 'Selected' : undefined}
                        onPress={() => setTherapistId(recordId(person))}
                      />
                    </Panel>
                  ))}
                  {!filtered.length && (
                    <Panel style={{ padding: 14 }}>
                      <Text style={styles.body}>
                        Select a child and discipline with an active clinician assignment.
                      </Text>
                    </Panel>
                  )}
                </View>
              </LoadState>
            </>
          )}

          {/* Step 4: Appointment Time */}
          <SectionHeading>{centreHead ? '4' : '3'}. Appointment Schedule</SectionHeading>
          <LoadState loading={context.loading} error={context.error} retry={() => void context.reload()}>
            <Panel style={localStyles.contextCard}>
              <View style={localStyles.contextRow}>
                <View>
                  <Text style={localStyles.contextEyebrow}>Centre Time Zone</Text>
                  <Text style={localStyles.contextVal}>{context.data?.timezone || 'Loading...'}</Text>
                </View>
                <Tag tone="teal">Verified</Tag>
              </View>
              <Text style={localStyles.contextSub}>
                Current server time: {context.data?.center_now || '—'}
              </Text>
            </Panel>
          </LoadState>

          <Input
            label="Centre-Local Date & Time (YYYY-MM-DDTHH:MM)"
            value={local}
            onChange={setLocal}
            placeholder="2026-11-10T14:30"
            hint="Format: YYYY-MM-DDTHH:MM. Validated against room availability and daylight saving."
          />

          <Input
            label="Duration (minutes)"
            value={duration}
            onChange={setDuration}
            keyboardType="number-pad"
            placeholder="45"
            hint="Standard sessions are 30–60 minutes (maximum 240)."
          />

          {/* Step 5: Delivery Mode */}
          <SectionHeading>{centreHead ? '5' : '4'}. Delivery Format</SectionHeading>
          <Choices
            options={['offline', 'online'] as const}
            selected={mode}
            onPick={setMode}
            formatLabel={(v) => (v === 'offline' ? 'In-Centre (Physical)' : 'Tele-Therapy (Online)')}
          />

          {mode === 'offline' && (
            <Input
              label="Therapy Room / Clinical Cabin"
              value={location}
              onChange={setLocation}
              placeholder="Room 2B - Sensory Integration Lab"
              hint="Specify room or clinic facility location (maximum 2,000 characters)."
            />
          )}

          {mode === 'online' && (
            <NoticeBanner
              tone="info"
              title="Tele-Health Session"
              message="Online appointments generate a secure Google Meet link managed by the NaiviSense calendar integration service."
            />
          )}

          <InlineError message={error} />

          <Action
            label="Confirm & Book Session"
            busy={busy}
            disabled={!context.data || !childId || !stamp || (centreHead && !therapistId)}
            onPress={() =>
              Alert.alert(
                'Confirm Clinical Booking',
                `Book ${type.replace(/_/g, ' ')} session for ${local} (${context.data?.timezone})?`,
                [
                  { text: 'Cancel', style: 'cancel' },
                  { text: 'Confirm Booking', onPress: () => void create() },
                ]
              )
            }
          />
        </>
      )}
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  chipGroup: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 8,
    marginVertical: 6,
  },
  chip: {
    borderWidth: 1,
    borderColor: color.divider,
    backgroundColor: color.surface,
    borderRadius: radius.md,
    paddingHorizontal: 14,
    paddingVertical: 10,
    minHeight: 44,
    justifyContent: 'center',
    alignItems: 'center',
  },
  chipSelected: {
    borderColor: color.primary,
    backgroundColor: color.primaryPale,
  },
  chipText: {
    fontFamily: typography.font,
    fontSize: 13,
    fontWeight: '500',
    color: color.inkSecondary,
  },
  chipTextSelected: {
    color: color.primary,
    fontWeight: '700',
  },
  contextCard: {
    padding: 14,
    gap: 4,
    marginBottom: 8,
  },
  contextRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  contextEyebrow: {
    fontFamily: typography.font,
    fontSize: 11,
    fontWeight: '600',
    color: color.inkMuted,
    textTransform: 'uppercase',
  },
  contextVal: {
    fontFamily: typography.font,
    fontSize: 15,
    fontWeight: '700',
    color: color.ink,
    marginTop: 2,
  },
  contextSub: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
  },
});
