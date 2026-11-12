import React, { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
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
  getClinicalWorkflowCapabilities,
  hasSessionEnded,
  isValidCentreDateTime,
  isValidIsoDateKey,
  isValidTimeHHMM,
} from './clinical/workflowSpecs';

export function SessionActions({
  session,
  role,
  centerNowIso,
  onSaved,
}: {
  session: Session;
  role: string;
  centerNowIso?: string;
  onSaved: () => Promise<void>;
}) {
  const caps = getClinicalWorkflowCapabilities(role);
  const canChange = caps.canRequestSessionChange && session.status === 'scheduled';
  const canOutcome =
    caps.canRecordOutcome &&
    ['scheduled', 'completed', 'no_show'].includes(session.status ?? '');

  // Parent change request state
  const [kind, setKind] = useState<'reschedule' | 'cancel'>('reschedule');
  const [reqDate, setReqDate] = useState((session.center_scheduled_at ?? '').slice(0, 10));
  const [reqTime, setReqTime] = useState('15:00');
  const [changeReason, setChangeReason] = useState('');

  // Staff outcome + optional manual attendance state
  const [outcomeReason, setOutcomeReason] = useState(session.outcome_reason ?? '');
  const [manualStatus, setManualStatus] = useState<'present' | 'late' | 'absent'>('present');

  const [confirmAction, setConfirmAction] = useState<
    'parent' | 'completed' | 'no_show' | 'manual_attendance' | null
  >(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [success, setSuccess] = useState<string | null>(null);

  const sessionHasEnded = useMemo(
    () => hasSessionEnded(session, centerNowIso),
    [session, centerNowIso]
  );

  if (!canChange && !canOutcome) return null;

  const requestedLocal = `${reqDate.trim()}T${reqTime.trim()}`;

  const executeAction = async (
    action: 'parent' | 'completed' | 'no_show' | 'manual_attendance'
  ) => {
    setConfirmAction(null);
    setBusy(true);
    setError(null);
    setSuccess(null);
    try {
      if (action === 'parent') {
        if (!changeReason.trim()) {
          throw new Error('Enter a reason for this appointment change request.');
        }
        if (kind === 'reschedule') {
          if (!isValidIsoDateKey(reqDate.trim()) || !isValidTimeHHMM(reqTime.trim())) {
            throw new Error('Provide a valid requested date (YYYY-MM-DD) and 24-hour time (HH:MM).');
          }
          if (!isValidCentreDateTime(requestedLocal)) {
            throw new Error('Provide a valid requested centre-local date and time.');
          }
        }
        await workflows.requestChange(
          session._id,
          kind,
          changeReason.trim(),
          kind === 'reschedule' ? requestedLocal : undefined
        );
        setChangeReason('');
        setSuccess('Appointment change request sent for centre review.');
      } else if (action === 'manual_attendance') {
        await data.attendance.manual(session._id, manualStatus, outcomeReason.trim() || undefined);
        setSuccess(`Attendance recorded as ${manualStatus}.`);
      } else {
        if (!outcomeReason.trim()) {
          throw new Error('Enter an outcome reason before updating session status.');
        }
        if (!session.updated_at) {
          throw new Error('Server revision missing. Refresh this session first.');
        }
        await workflows.outcome(session._id, action, outcomeReason.trim(), session.updated_at);
        setSuccess(
          action === 'completed'
            ? 'Session marked completed and continuity checks updated.'
            : 'Session marked no-show and attendance updated.'
        );
      }
      await onSaved();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <View>
      {canChange ? (
        <Card
          variant="standard"
          leadingIcon="calendar"
          eyebrow="Schedule Request"
          title="Request Reschedule or Cancellation"
          subtitle="Sent to your centre team for approval — bookings do not change until reviewed."
          style={localStyles.card}
        >
          {success ? <NoticeBanner tone="teal" title="Request Sent" message={success} /> : null}
          <InlineError message={error} />

          <Text style={localStyles.subLabel}>Request Type</Text>
          <View style={localStyles.chipRow}>
            {(
              [
                { id: 'reschedule', label: 'Request Reschedule' },
                { id: 'cancel', label: 'Request Cancellation' },
              ] as const
            ).map((opt) => {
              const active = kind === opt.id;
              return (
                <Pressable
                  key={opt.id}
                  accessibilityRole="button"
                  accessibilityState={{ selected: active }}
                  onPress={() => setKind(opt.id)}
                  style={[localStyles.chip, active && localStyles.chipActive]}
                >
                  <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                    {opt.label}
                  </Text>
                </Pressable>
              );
            })}
          </View>

          {kind === 'reschedule' ? (
            <View style={localStyles.twoColRow}>
              <View style={localStyles.colHalf}>
                <DateField
                  label="Preferred Date"
                  value={reqDate}
                  onChange={setReqDate}
                  allowTodayAction={false}
                  required
                />
              </View>
              <View style={localStyles.colHalf}>
                <FormField
                  label="Preferred Time (HH:MM)"
                  value={reqTime}
                  onChange={setReqTime}
                  placeholder="15:00"
                  icon="clock"
                  maxLength={5}
                  helperText={session.center_timezone || 'Centre time'}
                  required
                />
              </View>
            </View>
          ) : null}

          <FormField
            label="Reason for Change"
            value={changeReason}
            onChange={setChangeReason}
            type="multiline"
            placeholder="Share scheduling constraints or clinical context for the centre..."
            required
          />

          <Button
            label={kind === 'reschedule' ? 'Submit Reschedule Request' : 'Submit Cancellation Request'}
            variant={kind === 'cancel' ? 'secondary' : 'primary'}
            leadingIcon="check"
            loading={busy}
            disabled={
              !changeReason.trim() ||
              (kind === 'reschedule' && (!reqDate.trim() || !reqTime.trim()))
            }
            onPress={() => setConfirmAction('parent')}
          />
        </Card>
      ) : null}

      {canOutcome ? (
        <Card
          variant="clinical"
          leadingIcon="check-circle"
          eyebrow="Clinician Workflow"
          title="Attendance & Session Outcome"
          subtitle="Record attendance check-in or final session outcome."
          style={localStyles.card}
        >
          {success ? <NoticeBanner tone="teal" title="Saved" message={success} /> : null}
          <InlineError message={error} />

          {!sessionHasEnded && session.status === 'scheduled' ? (
            <View style={{ marginBottom: space.sm }}>
              <NoticeBanner
                tone="info"
                title="Session Still Upcoming / In Progress"
                message={`Final outcomes (Completed / No-Show) are enabled after the session ends${session.center_end_at ? ` (${session.center_end_at.slice(11, 16)} centre time)` : ''}.`}
              />
            </View>
          ) : null}

          {/* Manual staff attendance check-in when applicable */}
          {!session.attendance &&
          ['scheduled', 'completed'].includes(session.status ?? '') ? (
            <View style={localStyles.attendanceBlock}>
              <Text style={localStyles.subLabel}>Quick Staff Attendance Record</Text>
              <View style={localStyles.chipRow}>
                {(['present', 'late', 'absent'] as const).map((st) => {
                  const active = manualStatus === st;
                  return (
                    <Pressable
                      key={st}
                      accessibilityRole="button"
                      accessibilityState={{ selected: active }}
                      onPress={() => setManualStatus(st)}
                      style={[localStyles.chip, active && localStyles.chipActive]}
                    >
                      <Text style={[localStyles.chipText, active && localStyles.chipTextActive]}>
                        {st.charAt(0).toUpperCase() + st.slice(1)}
                      </Text>
                    </Pressable>
                  );
                })}
              </View>
              <Button
                label={`Record Attendance (${manualStatus})`}
                variant="outline"
                size="small"
                leadingIcon="check"
                fullWidth={false}
                loading={busy}
                onPress={() => setConfirmAction('manual_attendance')}
              />
            </View>
          ) : null}

          <FormField
            label="Clinical Outcome Reason"
            value={outcomeReason}
            onChange={setOutcomeReason}
            type="multiline"
            placeholder="Summarize attendance, completion context, or reason for absence..."
            required
          />

          <View style={localStyles.outcomeButtons}>
            <Button
              label="Mark Completed"
              variant="primary"
              size="small"
              leadingIcon="check-circle"
              fullWidth={false}
              loading={busy}
              disabled={!outcomeReason.trim() || !session.updated_at || (session.status === 'scheduled' && !sessionHasEnded)}
              onPress={() => setConfirmAction('completed')}
            />
            <Button
              label="Mark No-Show"
              variant="destructive"
              size="small"
              leadingIcon="x-circle"
              fullWidth={false}
              loading={busy}
              disabled={!outcomeReason.trim() || !session.updated_at || (session.status === 'scheduled' && !sessionHasEnded)}
              onPress={() => setConfirmAction('no_show')}
            />
          </View>
        </Card>
      ) : null}

      <ConfirmationDialog
        visible={confirmAction !== null}
        title={
          confirmAction === 'parent'
            ? 'Send Appointment Change Request?'
            : confirmAction === 'manual_attendance'
              ? `Record Attendance as ${manualStatus.toUpperCase()}?`
              : confirmAction === 'no_show'
                ? 'Record Session as No-Show?'
                : 'Mark Session as Completed?'
        }
        message={
          confirmAction === 'parent'
            ? 'Your centre team will review this request and confirm whether the booking can be adjusted.'
            : confirmAction === 'manual_attendance'
              ? `Save staff attendance record (${manualStatus}) for this session?`
              : confirmAction === 'no_show'
                ? 'This marks the appointment as missed and updates the session attendance record.'
                : 'This marks the session as completed and triggers next recurring session scheduling.'
        }
        confirmLabel={
          confirmAction === 'parent'
            ? 'Send Request'
            : confirmAction === 'manual_attendance'
              ? 'Save Attendance'
              : confirmAction === 'no_show'
                ? 'Record No-Show'
                : 'Mark Completed'
        }
        destructive={confirmAction === 'no_show'}
        loading={busy}
        onCancel={() => setConfirmAction(null)}
        onConfirm={() => {
          if (confirmAction) void executeAction(confirmAction);
        }}
      />
    </View>
  );
}

const localStyles = StyleSheet.create({
  card: {
    marginTop: space.md,
  },
  subLabel: {
    ...typographyStyles.label,
    color: colors.textSecondary,
    marginBottom: space.xs,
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
  twoColRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  colHalf: {
    flex: 1,
    minWidth: 136,
  },
  attendanceBlock: {
    padding: space.md,
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    marginBottom: space.md,
  },
  outcomeButtons: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
});
