import React, { useState } from 'react';
import { Linking, Platform, StyleSheet, Text, View } from 'react-native';
import { data } from '../data/repositories';
import { useRemote } from '../hooks/useRemote';
import { asMessage } from '../api/client';
import { prettyDate, type GoogleCalendarStatus } from '../data/domain';
import {
  Button,
  Card,
  ConfirmationDialog,
  InlineError,
  Labeled,
  LoadState,
  NoticeBanner,
  StatusBadge,
} from './Ui';
import { borders, colors, radius, space, typography, typographyStyles } from '../theme/tokens';

export function GoogleCalendarCard() {
  const status = useRemote<GoogleCalendarStatus>(() => data.google.status(), []);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [syncMessage, setSyncMessage] = useState<string | null>(null);
  const [confirmDisconnect, setConfirmDisconnect] = useState(false);

  const isConnected = status.data?.connected === true;
  const isConfigured = status.data?.configured === true;

  const connect = async () => {
    setBusy(true);
    setError(null);
    setSyncMessage(null);
    try {
      const platform = Platform.OS === 'android' ? 'android' : 'web';
      const res = await data.google.auth(platform);
      if (!res.url || !res.url.startsWith('https://')) {
        throw new Error('Google authorization URL is invalid or unavailable.');
      }
      await Linking.openURL(res.url);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const handleSyncUpcoming = async () => {
    setBusy(true);
    setError(null);
    setSyncMessage(null);
    try {
      const res = await data.google.syncUpcoming();
      setSyncMessage(
        `${res.queued} upcoming session(s) queued for Google Calendar synchronization.`
      );
      await status.reload();
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const handleToggleOfflineSync = async () => {
    if (!status.data) return;
    setBusy(true);
    setError(null);
    setSyncMessage(null);
    try {
      const next = !status.data.sync_offline;
      const res = await data.google.preferences({ sync_offline: next });
      await status.reload();
      setSyncMessage(
        next
          ? `In-centre appointments will now sync to Google Calendar (${res.queued} queued).`
          : 'Offline appointments will remain in NaiviSense only.'
      );
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const executeDisconnect = async () => {
    setConfirmDisconnect(false);
    setBusy(true);
    setError(null);
    setSyncMessage(null);
    try {
      await data.google.disconnect();
      await status.reload();
      setSyncMessage('Google Calendar connection removed. Existing Google events were untouched.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Card
      variant="clinical"
      leadingIcon="calendar"
      eyebrow="Centre Workspace Sync"
      title="Google Calendar & Meet"
      subtitle={
        isConnected
          ? `Connected · ${status.data?.email || 'Active Workspace'}`
          : isConfigured
            ? 'OAuth configured · Connection pending'
            : 'Server OAuth credentials not configured'
      }
      trailing={
        <StatusBadge
          status={isConnected ? 'active' : isConfigured ? 'pending' : 'inactive'}
          label={isConnected ? 'Connected' : isConfigured ? 'Ready' : 'Not Configured'}
          size="compact"
        />
      }
      style={localStyles.card}
    >
      <Text style={localStyles.desc}>
        The centre workspace calendar coordinates tele-therapy Google Meet rooms and calendar invitations for assigned clinicians and parents.
      </Text>

      <LoadState loading={status.loading} error={status.error} retry={() => void status.reload()}>
        {status.data ? (
          <>
            <View style={localStyles.metaGrid}>
              <Labeled
                label="Connection State"
                value={status.data.state === 'active' ? 'Active & Authorized' : status.data.state}
                icon="shield"
              />
              <Labeled
                label="Target Calendar"
                value={status.data.calendar || 'Primary Calendar'}
                icon="calendar"
              />
              <Labeled
                label="Offline Appointment Export"
                value={status.data.sync_offline ? 'Enabled (Online + In-Centre)' : 'Online Sessions Only'}
                icon="settings"
              />
              <Labeled
                label="Last Verified Sync"
                value={
                  status.data.last_success_at
                    ? prettyDate(status.data.last_success_at)
                    : 'None recorded'
                }
                icon="clock"
              />
            </View>

            {status.data.counts && Object.keys(status.data.counts).length > 0 ? (
              <View style={localStyles.countsContainer}>
                <Text style={localStyles.countsHeading}>Scheduled Appointment Sync Breakdown</Text>
                <View style={localStyles.countsRow}>
                  {Object.entries(status.data.counts).map(([syncStatus, count]) => (
                    <View key={syncStatus} style={localStyles.countBadge}>
                      <Text style={localStyles.countNumber}>{count}</Text>
                      <Text style={localStyles.countLabel}>{syncStatus.replace(/_/g, ' ')}</Text>
                    </View>
                  ))}
                </View>
              </View>
            ) : null}

            {syncMessage ? (
              <NoticeBanner tone="teal" title="Google Calendar Updated" message={syncMessage} />
            ) : null}

            <InlineError message={error} />

            <View style={localStyles.actions}>
              {!isConnected ? (
                <Button
                  label="Connect Google Calendar"
                  variant="primary"
                  leadingIcon="check"
                  loading={busy}
                  disabled={!isConfigured}
                  onPress={() => void connect()}
                />
              ) : (
                <>
                  <Button
                    label="Sync Upcoming Sessions Now"
                    variant="primary"
                    leadingIcon="refresh"
                    loading={busy}
                    onPress={() => void handleSyncUpcoming()}
                  />
                  <Button
                    label={status.data.sync_offline ? 'Sync Online Sessions Only' : 'Enable Offline Session Export'}
                    variant="secondary"
                    size="small"
                    leadingIcon="settings"
                    loading={busy}
                    onPress={() => void handleToggleOfflineSync()}
                  />
                  <Button
                    label="Disconnect Google Calendar"
                    variant="destructive"
                    size="small"
                    leadingIcon="x"
                    loading={busy}
                    onPress={() => setConfirmDisconnect(true)}
                  />
                </>
              )}
              <Button
                label="Refresh Sync Status"
                variant="outline"
                size="small"
                leadingIcon="refresh"
                loading={status.loading}
                onPress={() => void status.reload()}
              />
            </View>
          </>
        ) : null}
      </LoadState>

      <ConfirmationDialog
        visible={confirmDisconnect}
        title="Disconnect Google Calendar?"
        message="Stop centre scheduling access to this Google Calendar? Existing events remain in your Google account."
        confirmLabel="Disconnect"
        destructive
        loading={busy}
        onCancel={() => setConfirmDisconnect(false)}
        onConfirm={() => void executeDisconnect()}
      />
    </Card>
  );
}

const localStyles = StyleSheet.create({
  card: {
    gap: space.md,
  },
  desc: {
    ...typographyStyles.bodySecondary,
  },
  metaGrid: {
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    padding: space.md,
    gap: space.xs,
  },
  countsContainer: {
    backgroundColor: colors.surfaceSecondary,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    padding: space.md,
  },
  countsHeading: {
    ...typographyStyles.label,
    color: colors.textSecondary,
    marginBottom: space.sm,
  },
  countsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  countBadge: {
    backgroundColor: colors.surface,
    paddingHorizontal: space.md,
    paddingVertical: space.xs + 2,
    borderRadius: radius.sm,
    borderWidth: borders.thin,
    borderColor: colors.border,
    alignItems: 'center',
    minWidth: 72,
  },
  countNumber: {
    ...typographyStyles.sectionTitle,
    color: colors.primary,
  },
  countLabel: {
    ...typographyStyles.caption,
    textTransform: 'capitalize',
    marginTop: 2,
  },
  actions: {
    gap: space.sm,
    marginTop: space.xs,
  },
});
