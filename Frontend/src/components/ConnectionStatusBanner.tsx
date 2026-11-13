import React from 'react';
import { View, Text, Pressable, StyleSheet } from 'react-native';
import { useRouter } from 'expo-router';
import { useConnectivity } from '../services/connectivity';
import { useSyncEngine } from '../services/syncEngine';
import { useAuth } from '../auth/AuthProvider';
import { Icon } from './Icons';
import { colors, space, radius, typographyStyles } from '../theme/tokens';

export function ConnectionStatusBanner() {
  const router = useRouter();
  const conn = useConnectivity();
  const { state: authState } = useAuth();
  const userId = authState.user?._id;
  const centerId = authState.user?.center_id || userId;
  const sync = useSyncEngine(userId, centerId);

  // If online, server available, not syncing, and no pending drafts or conflicts: keep header completely clean
  if (conn.online && conn.serverAvailable && !conn.syncing && sync.pendingCount === 0 && sync.conflictCount === 0) {
    return null;
  }

  const isOffline = !conn.networkConnected;
  const isServerDown = conn.networkConnected && !conn.serverAvailable;
  const hasConflict = sync.conflictCount > 0;
  const isSyncing = conn.syncing || sync.isSyncing;

  let label = 'Offline — Working locally';
  let pillColor: string = colors.warning;
  let pillBg: string = colors.warningPale;
  let iconName: any = 'alert-triangle';

  if (hasConflict) {
    label = `${sync.conflictCount} draft${sync.conflictCount > 1 ? 's' : ''} need review`;
    pillColor = colors.error;
    pillBg = colors.errorPale;
    iconName = 'alert-circle';
  } else if (isSyncing) {
    label = 'Synchronising changes...';
    pillColor = colors.accent;
    pillBg = colors.accentPale;
    iconName = 'refresh';
  } else if (isServerDown) {
    label = 'Server unreachable — Saving locally';
    pillColor = colors.error;
    pillBg = colors.errorPale;
    iconName = 'alert-circle';
  } else if (sync.pendingCount > 0) {
    label = `${sync.pendingCount} draft${sync.pendingCount > 1 ? 's' : ''} waiting to sync`;
    pillColor = colors.warning;
    pillBg = colors.warningPale;
    iconName = 'clock';
  }

  return (
    <Pressable
      onPress={() => router.push('/(app)/offline-drafts')}
      accessibilityRole="button"
      accessibilityLabel={`Connection status: ${label}. Tap to manage offline drafts.`}
      style={[styles.banner, { backgroundColor: pillBg, borderColor: pillColor }]}
    >
      <View style={styles.content}>
        <Icon name={iconName} size={14} color={pillColor} />
        <Text style={[styles.text, { color: pillColor }]}>{label}</Text>
      </View>
      <View style={styles.badge}>
        <Text style={[styles.badgeText, { color: pillColor }]}>Manage Drafts ›</Text>
      </View>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  banner: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingVertical: 6,
    paddingHorizontal: space.md,
    borderBottomWidth: 1,
  },
  content: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
  },
  text: {
    ...typographyStyles.caption,
    fontWeight: '600',
  },
  badge: {
    flexDirection: 'row',
    alignItems: 'center',
  },
  badgeText: {
    ...typographyStyles.caption,
    fontWeight: '700',
  },
});
