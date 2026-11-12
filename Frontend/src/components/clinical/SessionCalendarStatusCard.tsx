import React, { useState } from 'react';
import { Linking, StyleSheet, Text, View } from 'react-native';
import { asMessage } from '../../api/client';
import { data } from '../../data/repositories';
import { prettyDate, type Session } from '../../data/domain';
import { borders, colors, radius, space, typography, typographyStyles } from '../../theme/tokens';
import {
  Button,
  Card,
  ConfirmationDialog,
  InlineError,
  NoticeBanner,
  StatusBadge,
} from '../Ui';
import { getClinicalWorkflowCapabilities } from './workflowSpecs';

export interface SessionCalendarStatusCardProps {
  session: Session;
  role: string;
  onUpdated: () => Promise<void> | void;
}

function resolveCalendarSyncMeta(status?: string | null, mode?: string | null) {
  const s = (status || '').toLowerCase();
  if (s === 'synced') {
    return { badgeStatus: 'approved', label: 'Google Calendar Synced' };
  }
  if (s === 'queued' || s === 'pending' || s === 'retrying') {
    return { badgeStatus: 'pending', label: 'Sync Queued' };
  }
  if (s === 'failed' || s === 'drifted') {
    return { badgeStatus: 'error', label: s === 'drifted' ? 'Calendar Drifted' : 'Sync Attention Needed' };
  }
  if (s === 'not_connected') {
    return { badgeStatus: 'warning', label: 'Centre Calendar Not Connected' };
  }
  if (s === 'disabled' || mode === 'offline') {
    return { badgeStatus: 'inactive', label: 'NaiviSense Schedule Only' };
  }
  return { badgeStatus: 'inactive', label: status ? status.replace(/_/g, ' ') : 'NaiviSense Managed' };
}

export function SessionCalendarStatusCard({
  session,
  role,
  onUpdated,
}: SessionCalendarStatusCardProps) {
  const caps = getClinicalWorkflowCapabilities(role);
  const [confirmAction, setConfirmAction] = useState<'retry' | 'restore' | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [feedback, setFeedback] = useState<string | null>(null);

  const detail = session.calendar_detail;
  const syncStatus = session.calendar_sync_status;
  const syncMeta = resolveCalendarSyncMeta(syncStatus, session.mode);
  const isOnline = session.mode === 'online';
  const isScheduled = session.status === 'scheduled';
  const isMeetReady =
    isOnline && isScheduled && syncStatus === 'synced' && Boolean(session.meeting_link);
  const needsRestore =
    detail?.error_code === 'GOOGLE_EVENT_REMOVED' || syncStatus === 'drifted';

  const canRetry =
    caps.canRetrySessionCalendar &&
    (isScheduled || session.status === 'cancelled') &&
    !needsRestore &&
    (isOnline || syncStatus === 'failed' || syncStatus === 'queued' || syncStatus === 'pending');

  const canRestore =
    caps.canRestoreSessionCalendar && isScheduled && needsRestore;

  const handleConfirm = async () => {
    const mode = confirmAction;
    setConfirmAction(null);
    if (!mode) return;
    setBusy(true);
    setError(null);
    setFeedback(null);
    try {
      if (mode === 'retry') {
        await data.sessions.calendarRetry(session._id);
        setFeedback('Calendar synchronization has been queued for this appointment.');
      } else {
        await data.sessions.calendarRestore(session._id);
        setFeedback('Calendar event restoration has been queued with Google Calendar.');
      }
      await onUpdated();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Card
      variant="information"
      leadingIcon={isOnline ? 'video' : 'calendar'}
      eyebrow={isOnline ? 'Tele-Therapy & Google Meet' : 'Centre Appointment Sync'}
      title={isOnline ? 'Video Session & Calendar Sync' : 'Calendar Delivery Status'}
      trailing={<StatusBadge status={syncMeta.badgeStatus} label={syncMeta.label} size="compact" />}
      style={localStyles.card}
    >
      {feedback ? <NoticeBanner tone="teal" title="Sync Queued" message={feedback} /> : null}
      <InlineError message={error} />

      {isMeetReady && session.meeting_link ? (
        <View style={localStyles.meetBox}>
          <Text style={localStyles.meetTitle}>Google Meet Room Ready</Text>
          <Text style={localStyles.meetSub} numberOfLines={2}>
            {session.meeting_link}
          </Text>
          <Button
            label="Join Tele-Therapy Session"
            variant="primary"
            size="small"
            leadingIcon="video"
            onPress={() => {
              if (session.meeting_link && session.meeting_link.startsWith('https://')) {
                void Linking.openURL(session.meeting_link);
              }
            }}
          />
        </View>
      ) : isOnline && isScheduled ? (
        <NoticeBanner
          tone={syncStatus === 'failed' || syncStatus === 'drifted' ? 'warning' : 'info'}
          title={
            syncStatus === 'not_connected'
              ? 'Google Calendar Not Connected'
              : needsRestore
                ? 'External Calendar Event Removed'
                : 'Google Meet Link Pending'
          }
          message={
            syncStatus === 'not_connected'
              ? 'The centre has not connected a Google Calendar account yet. The booking remains active on NaiviSense.'
              : needsRestore
                ? 'The linked Google Calendar event was removed externally. Centre Head review is needed to restore it.'
                : 'Your Meet link will appear here automatically once Google Calendar confirms synchronization.'
          }
        />
      ) : (
        <Text style={localStyles.helperText}>
          {session.mode === 'offline'
            ? 'In-centre session held at the clinic facility.'
            : 'Video meeting links are active only while an online appointment is scheduled.'}
        </Text>
      )}

      {detail ? (
        <View style={localStyles.detailGrid}>
          {detail.last_success_at ? (
            <View style={localStyles.detailRow}>
              <Text style={localStyles.detailLabel}>Last Synced</Text>
              <Text style={localStyles.detailVal}>{prettyDate(detail.last_success_at)}</Text>
            </View>
          ) : null}
          {detail.next_retry_at ? (
            <View style={localStyles.detailRow}>
              <Text style={localStyles.detailLabel}>Next Automatic Retry</Text>
              <Text style={localStyles.detailVal}>{prettyDate(detail.next_retry_at)}</Text>
            </View>
          ) : null}
          {detail.error_code ? (
            <View style={localStyles.detailRow}>
              <Text style={localStyles.detailLabel}>Diagnostic Code</Text>
              <Text style={[localStyles.detailVal, { color: colors.error }]}>{detail.error_code}</Text>
            </View>
          ) : null}
          {Array.isArray(detail.invitation_recipients) && detail.invitation_recipients.length > 0 ? (
            <View style={localStyles.detailRow}>
              <Text style={localStyles.detailLabel}>Invitees</Text>
              <Text style={localStyles.detailVal}>{detail.invitation_recipients.join(', ')}</Text>
            </View>
          ) : null}
        </View>
      ) : null}

      {canRetry || canRestore ? (
        <View style={localStyles.actionRow}>
          {canRetry ? (
            <Button
              label="Retry Calendar Sync"
              variant="secondary"
              size="small"
              leadingIcon="refresh"
              fullWidth={false}
              loading={busy}
              onPress={() => setConfirmAction('retry')}
            />
          ) : null}
          {canRestore ? (
            <Button
              label="Restore Google Event"
              variant="primary"
              size="small"
              leadingIcon="refresh"
              fullWidth={false}
              loading={busy}
              onPress={() => setConfirmAction('restore')}
            />
          ) : null}
        </View>
      ) : null}

      <ConfirmationDialog
        visible={confirmAction !== null}
        title={
          confirmAction === 'restore'
            ? 'Restore Google Calendar Event?'
            : 'Retry Google Calendar Sync?'
        }
        message={
          confirmAction === 'restore'
            ? 'Create a fresh Google Calendar event and Meet link for this appointment?'
            : 'Queue an immediate Google Calendar resynchronization check for this appointment?'
        }
        confirmLabel={confirmAction === 'restore' ? 'Restore Event' : 'Retry Sync'}
        loading={busy}
        onCancel={() => setConfirmAction(null)}
        onConfirm={() => void handleConfirm()}
      />
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    marginTop: space.md,
  },
  meetBox: {
    backgroundColor: colors.surfaceSoftTeal,
    borderWidth: borders.thin,
    borderColor: colors.accentBorder,
    borderRadius: radius.md,
    padding: space.md,
    gap: space.sm,
  },
  meetTitle: {
    ...typographyStyles.cardTitle,
    color: colors.accentDeep,
  },
  meetSub: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  helperText: {
    ...typographyStyles.bodySecondary,
  },
  detailGrid: {
    marginTop: space.xs,
    gap: space.xs,
  },
  detailRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    gap: space.md,
    paddingVertical: space.xs,
    borderBottomWidth: borders.hairline,
    borderBottomColor: colors.borderSubtle,
  },
  detailLabel: {
    ...typographyStyles.caption,
  },
  detailVal: {
    ...typographyStyles.caption,
    color: colors.textPrimary,
    fontWeight: typography.weight.semibold,
    flexShrink: 1,
    textAlign: 'right',
  },
  actionRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
    marginTop: space.xs,
  },
});
