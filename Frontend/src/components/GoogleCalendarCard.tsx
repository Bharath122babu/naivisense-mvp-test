import React, { useState } from 'react';
import { Alert, Linking, Platform, StyleSheet, Text, View } from 'react-native';
import { data } from '../data/repositories';
import { useRemote } from '../hooks/useRemote';
import { asMessage } from '../api/client';
import type { GoogleCalendarStatus } from '../data/domain';
import {
  Action,
  InlineError,
  Labeled,
  LoadState,
  NoticeBanner,
  Panel,
  SectionHeading,
  Tag,
} from './Ui';
import { Icon } from './Icons';
import { color, round, space, typography } from '../theme/tokens';

export function GoogleCalendarCard() {
  const status = useRemote<GoogleCalendarStatus>(() => data.google.status(), []);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [syncMessage, setSyncMessage] = useState<string | null>(null);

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
      setSyncMessage(`${res.queued} upcoming session(s) queued for Google Calendar synchronization.`);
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
      const current = Boolean(status.data.sync_offline);
      await data.google.preferences({ sync_offline: !current });
      await status.reload();
      Alert.alert(
        'Preferences Updated',
        !current
          ? 'Offline in-centre appointments will now be synchronized to Google Calendar.'
          : 'Offline appointments will no longer be exported to Google Calendar.'
      );
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const handleDisconnect = () => {
    Alert.alert(
      'Disconnect Google Calendar?',
      'Stop centre scheduling access to this Google Calendar. Existing calendar events will remain in your Google account.',
      [
        { text: 'Cancel', style: 'cancel' },
        {
          text: 'Disconnect',
          style: 'destructive',
          onPress: async () => {
            setBusy(true);
            setError(null);
            setSyncMessage(null);
            try {
              await data.google.disconnect();
              await status.reload();
              Alert.alert('Disconnected', 'Google Calendar connection has been removed.');
            } catch (e) {
              setError(asMessage(e));
            } finally {
              setBusy(false);
            }
          },
        },
      ]
    );
  };

  return (
    <Panel style={styles.card}>
      <View style={styles.header}>
        <View style={styles.providerRow}>
          <View style={styles.iconCircle}>
            <Icon name="calendar" size={20} color={color.primary} />
          </View>
          <View style={{ flex: 1 }}>
            <Text style={styles.title}>Google Calendar Integration</Text>
            <Text style={styles.subtitle}>
              {isConnected
                ? `Connected · ${status.data?.email || 'Active Workspace'}`
                : isConfigured
                ? 'OAuth configured · Connection pending'
                : 'Server setup required (OAuth credentials needed)'}
            </Text>
          </View>
        </View>
        <Tag tone={isConnected ? 'teal' : isConfigured ? 'amber' : 'red'}>
          {isConnected ? 'Active' : isConfigured ? 'Ready to Connect' : 'Not Configured'}
        </Tag>
      </View>

      <Text style={styles.desc}>
        The centre account manages online therapy appointments and Google Meet links in its primary
        Google Calendar.
      </Text>

      <LoadState loading={status.loading} error={status.error} retry={() => void status.reload()}>
        {status.data && (
          <>
            <View style={styles.metaGrid}>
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
                label="Offline Appointment Sync"
                value={status.data.sync_offline ? 'Enabled (All sessions)' : 'Online Sessions Only'}
                icon="settings"
              />
              <Labeled
                label="Last Sync Success"
                value={status.data.last_success_at ? status.data.last_success_at.slice(0, 16).replace('T', ' ') : 'None recorded'}
                icon="clock"
              />
            </View>

            {status.data.counts && Object.keys(status.data.counts).length > 0 && (
              <View style={styles.countsContainer}>
                <Text style={styles.countsHeading}>Session Sync Status Breakdown</Text>
                <View style={styles.countsRow}>
                  {Object.entries(status.data.counts).map(([syncStatus, count]) => (
                    <View key={syncStatus} style={styles.countBadge}>
                      <Text style={styles.countNumber}>{count}</Text>
                      <Text style={styles.countLabel}>{syncStatus}</Text>
                    </View>
                  ))}
                </View>
              </View>
            )}

            {syncMessage && (
              <NoticeBanner
                tone="teal"
                title="Synchronization Triggered"
                message={syncMessage}
              />
            )}

            <InlineError message={error} />

            <View style={styles.actions}>
              {!isConnected ? (
                <Action
                  label="Connect Google Calendar"
                  icon="check"
                  busy={busy}
                  disabled={!isConfigured}
                  onPress={() => void connect()}
                />
              ) : (
                <>
                  <Action
                    label="Sync Upcoming Online Sessions"
                    icon="refresh"
                    busy={busy}
                    onPress={() => void handleSyncUpcoming()}
                  />
                  <Action
                    label={status.data.sync_offline ? 'Disable Offline Sync' : 'Enable Offline Sync'}
                    secondary
                    compact
                    busy={busy}
                    icon="settings"
                    onPress={() => void handleToggleOfflineSync()}
                  />
                  <Action
                    label="Disconnect Calendar"
                    danger
                    compact
                    busy={busy}
                    icon="x"
                    onPress={handleDisconnect}
                  />
                </>
              )}
              <Action
                label="Refresh Status"
                secondary
                compact
                busy={status.loading}
                icon="refresh"
                onPress={() => void status.reload()}
              />
            </View>
          </>
        )}
      </LoadState>
    </Panel>
  );
}

const styles = StyleSheet.create({
  card: {
    gap: space.md,
  },
  header: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    gap: space.sm,
  },
  providerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    flex: 1,
  },
  iconCircle: {
    width: 40,
    height: 40,
    borderRadius: round.full,
    backgroundColor: color.primaryPale,
    alignItems: 'center',
    justifyContent: 'center',
    borderWidth: 1,
    borderColor: color.primaryBorder,
  },
  title: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  subtitle: {
    fontSize: typography.size.small,
    color: color.inkSubtle,
    marginTop: 2,
  },
  desc: {
    fontSize: typography.size.body,
    color: color.inkMuted,
    lineHeight: 20,
  },
  metaGrid: {
    backgroundColor: color.bgSubtle,
    borderRadius: round.md,
    padding: space.sm,
    gap: space.xs,
  },
  countsContainer: {
    backgroundColor: color.bgSubtle,
    borderRadius: round.md,
    padding: space.sm,
  },
  countsHeading: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
    color: color.inkMuted,
    marginBottom: space.xs,
    textTransform: 'uppercase',
  },
  countsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  countBadge: {
    backgroundColor: color.surface,
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
    borderRadius: round.sm,
    borderWidth: 1,
    borderColor: color.divider,
    alignItems: 'center',
  },
  countNumber: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.primary,
  },
  countLabel: {
    fontSize: typography.size.small,
    color: color.inkSubtle,
    textTransform: 'capitalize',
  },
  actions: {
    gap: space.xs,
    marginTop: space.xs,
  },
});
