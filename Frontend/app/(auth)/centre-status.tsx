import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import {
  Action,
  AppHeader,
  Heading,
  Labeled,
  NoticeBanner,
  Panel,
  Screen,
  Tag,
  styles,
} from '../../src/components/Ui';
import { color, radius, typography } from '../../src/theme/tokens';

export default function CentreStatus() {
  const { state, restore, logout } = useAuth();
  const status = state.user?.centreStatus ?? 'Unknown';
  const tone = status === 'active' ? 'green' : status === 'suspended' ? 'red' : 'amber';

  return (
    <Screen>
      <AppHeader title="Facility Access Locked" />

      <Heading
        eyebrow="Compliance & Security"
        title="Centre Status Restriction"
        description="Your affiliated healthcare centre is currently pending platform verification or has been suspended. Clinical records cannot be opened until resolved."
      />

      <Panel style={localStyles.statusCard}>
        <View style={localStyles.headerRow}>
          <Text style={localStyles.statusTitle}>Affiliation Status</Text>
          <Tag tone={tone}>{status.toUpperCase()}</Tag>
        </View>

        <View style={localStyles.grid}>
          <Labeled label="Facility Code" value={state.user?.centreCode ?? 'Not issued'} />
          <Labeled
            label="Compliance Justification"
            value={state.user?.centreReason ?? 'Please contact your platform administrator for re-verification.'}
          />
        </View>

        <NoticeBanner
          tone="warning"
          title="Clinical Data Protective Seal"
          message="Under medical confidentiality guidelines, all patient charts, developmental plans and notes remain encrypted while facility authorization is inactive."
        />

        <Action label="Check Authorization Again" secondary onPress={() => void restore()} />
        <Action label="Sign Out Securely" danger onPress={() => void logout().catch(() => {})} />
      </Panel>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  statusCard: {
    padding: 16,
    gap: 12,
  },
  headerRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
  },
  statusTitle: {
    fontFamily: typography.font,
    fontSize: 16,
    fontWeight: '800',
    color: color.ink,
  },
  grid: {
    paddingTop: 8,
    borderTopWidth: 1,
    borderTopColor: color.divider,
    gap: 6,
  },
});
