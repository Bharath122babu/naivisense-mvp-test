import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { data } from '../../src/data/repositories';
import { useRemote } from '../../src/hooks/useRemote';
import {
  Action,
  AppHeader,
  Empty,
  Heading,
  Labeled,
  LoadState,
  NoticeBanner,
  Panel,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../src/components/Ui';
import { color, radius, typography } from '../../src/theme/tokens';
import { Icon } from '../../src/components/Icons';

export default function Calendar() {
  const router = useRouter();
  const status = useRemote(() => data.utility.googleStatus(), []);

  const isConnected = status.data?.connected === true;

  return (
    <Screen>
      <AppHeader
        title="Calendar Sync"
        subtitle="Clinical Scheduling Integration"
        onBack={() => router.back()}
      />

      <Heading
        eyebrow="Integration Management"
        title="Google Calendar Integration"
        description="Bi-directional appointment synchronization between NaiviSense clinical workflows and certified Google Calendar workspaces."
      />

      <SectionHeading>Integration Status</SectionHeading>
      <LoadState loading={status.loading} error={status.error} retry={() => void status.reload()}>
        {status.data ? (
          <>
            <Panel style={localStyles.statusCard}>
              <View style={localStyles.statusHeader}>
                <View style={localStyles.providerRow}>
                  <View style={localStyles.iconBox}>
                    <Icon name="calendar" size={20} color={color.primary} />
                  </View>
                  <View>
                    <Text style={localStyles.providerTitle}>Google Workspace Calendar</Text>
                    <Text style={localStyles.providerSub}>FastAPI OAuth2 Service</Text>
                  </View>
                </View>
                <Tag tone={isConnected ? 'green' : 'amber'}>
                  {isConnected ? 'Connected' : 'Offline / Inactive'}
                </Tag>
              </View>

              <View style={localStyles.grid}>
                <Labeled
                  label="Synchronization Mode"
                  value={String(status.data.state ?? 'Automated Real-time')}
                />
                <Labeled
                  label="Calendar Connection"
                  value={isConnected ? 'Authorized & Active' : 'Disconnected'}
                />
              </View>

              <NoticeBanner
                tone={isConnected ? 'teal' : 'warning'}
                title={isConnected ? 'HIPAA Encrypted Calendar Feed' : 'Calendar Inactive'}
                message={
                  isConnected
                    ? 'Patient appointments and tele-therapy Google Meet links are securely scheduled through the backend service with zero client-side credential exposure.'
                    : 'Google Calendar synchronization is currently inactive for this centre. Appointments can still be scheduled within NaiviSense.'
                }
              />
            </Panel>

            <Action
              label="View All Scheduled Sessions"
              onPress={() => router.push('/(app)/sessions')}
            />
            <Action
              label="Check Connection Status"
              secondary
              onPress={() => void status.reload()}
            />
          </>
        ) : (
          <Empty
            title="Connection Status Unavailable"
            detail="Could not retrieve calendar integration details from the server."
          />
        )}
      </LoadState>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  statusCard: {
    padding: 16,
    gap: 14,
    marginBottom: 12,
  },
  statusHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  providerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
  },
  iconBox: {
    width: 40,
    height: 40,
    borderRadius: radius.md,
    backgroundColor: color.primaryPale,
    justifyContent: 'center',
    alignItems: 'center',
  },
  providerTitle: {
    fontFamily: typography.font,
    fontSize: 15,
    fontWeight: '700',
    color: color.ink,
  },
  providerSub: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
  },
  grid: {
    paddingTop: 8,
    borderTopWidth: 1,
    borderTopColor: color.divider,
    gap: 8,
  },
});
