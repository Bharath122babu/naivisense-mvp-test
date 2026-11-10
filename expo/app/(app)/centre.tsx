import React, { useState } from 'react';
import { Alert, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { api } from '../../src/api/session';
import { asMessage } from '../../src/api/client';
import { data } from '../../src/data/repositories';
import { useRemote } from '../../src/hooks/useRemote';
import {
  Action,
  AppHeader,
  Empty,
  Heading,
  InlineError,
  Input,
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

export default function Centre() {
  const router = useRouter();
  const info = useRemote(() => data.centre.profile(), []);
  const [name, setName] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function save() {
    const value = (name ?? String(info.data?.center_name || '')).trim();
    if (value.length < 2 || value.length > 160) {
      setError('Centre name must be between 2 and 160 characters.');
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await api.patch('/centre', { center_name: value });
      await info.reload();
      setName(null);
      Alert.alert('Centre Updated', 'The new centre name is now live across the platform.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  const isActive = info.data?.status === 'active';

  return (
    <Screen>
      <AppHeader
        title="Centre Information"
        subtitle="Facility Identity & Operations"
        onBack={() => router.back()}
      />

      <Heading
        eyebrow="Facility Profile"
        title="Centre Operations & Identity"
        description="Core operational details from the server. Changes to the centre name update all patient and staff portals."
      />

      <LoadState loading={info.loading} error={info.error} retry={() => void info.reload()}>
        {info.data ? (
          <>
            <Panel style={localStyles.profileCard}>
              <View style={localStyles.profileHeader}>
                <View>
                  <Text style={localStyles.facilityName}>
                    {String(info.data.center_name || 'Healthcare Centre')}
                  </Text>
                  <Text style={localStyles.facilityCode}>
                    Centre Code: {String(info.data.centre_code || '—')}
                  </Text>
                </View>
                <Tag tone={isActive ? 'green' : 'amber'}>
                  {String(info.data.status || 'Active').toUpperCase()}
                </Tag>
              </View>

              <View style={localStyles.metaGrid}>
                <Labeled label="Operating City" value={String(info.data.city || '—')} />
                <Labeled label="Facility Address" value={String(info.data.address || '—')} />
                <Labeled label="Operational Timezone" value={String(info.data.timezone || '—')} />
                <Labeled label="Primary Contact Phone" value={String(info.data.contact_phone || '—')} />
                <Labeled label="Administrative Email" value={String(info.data.contact_email || '—')} />
              </View>
            </Panel>

            <SectionHeading>Facility Management</SectionHeading>
            <Panel style={{ padding: 16, gap: 10 }}>
              <Input
                label="Update Display Centre Name"
                value={name ?? String(info.data?.center_name || '')}
                onChange={setName}
                placeholder="NaiviSense Child Development Center"
                hint="2–160 characters. Displayed on reports, parent invoices and communications."
              />
              <InlineError message={error} />
              <Action
                label="Save Centre Details"
                busy={busy}
                disabled={busy}
                onPress={() =>
                  Alert.alert(
                    'Confirm Update',
                    'This updates the official facility name across all parent and staff portals. Continue?',
                    [
                      { text: 'Cancel', style: 'cancel' },
                      { text: 'Confirm Update', onPress: () => void save() },
                    ]
                  )
                }
              />
            </Panel>

            <Action
              label="Manage Clinical Staff & Members"
              secondary
              onPress={() => router.push('/(app)/members')}
            />
          </>
        ) : (
          <Empty
            title="Profile Unavailable"
            detail="Unable to load centre profile information from the server."
          />
        )}
      </LoadState>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  profileCard: {
    padding: 16,
    gap: 12,
    marginBottom: 8,
  },
  profileHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
  },
  facilityName: {
    fontFamily: typography.font,
    fontSize: 18,
    fontWeight: '800',
    color: color.ink,
  },
  facilityCode: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
    marginTop: 2,
  },
  metaGrid: {
    paddingTop: 8,
    borderTopWidth: 1,
    borderTopColor: color.divider,
    gap: 8,
  },
});
