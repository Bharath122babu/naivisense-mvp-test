import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { data } from '../../src/data/repositories';
import { ResourceList } from '../../src/components/ResourceList';
import {
  Action,
  AppHeader,
  Heading,
  Panel,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../src/components/Ui';
import { color, radius, typography } from '../../src/theme/tokens';
import { Icon } from '../../src/components/Icons';
import { useSafeBack } from '../../src/navigation/back';

export default function Team() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const isHead = state.user?.role === 'center_head';

  return (
    <Screen>
      <AppHeader
        title="Clinical Team"
        subtitle="Centre Staff Directory"
        onBack={goBack}
      />

      <Heading
        eyebrow="Centre Directory"
        title="Multidisciplinary Care Team"
        description="Certified therapists, dieticians, psychologists and staff authorized to deliver care at this facility."
      />

      {isHead && (
        <Panel style={localStyles.actionsPanel}>
          <SectionHeading>Staff & Family Enrolment</SectionHeading>
          <View style={localStyles.actionGrid}>
            <View style={localStyles.actionCell}>
              <Action
                label="Enrol Parent"
                onPress={() =>
                  router.push({ pathname: '/(app)/members/new', params: { role: 'parent' } })
                }
              />
            </View>
            <View style={localStyles.actionCell}>
              <Action
                label="Enrol Clinician"
                secondary
                onPress={() =>
                  router.push({ pathname: '/(app)/members/new', params: { role: 'therapist' } })
                }
              />
            </View>
          </View>
          <Action
            label="Open Complete Member Directory"
            secondary
            onPress={() => router.push('/(app)/members')}
          />
        </Panel>
      )}

      <ResourceList
        title="Active Clinicians & Specialists"
        loader={() =>
          data.users.staff().then((rows) =>
            rows.map((row) => ({ ...row } as Record<string, unknown>))
          )
        }
        titleKeys={['name', 'role']}
        descriptionKeys={['role', 'email', 'phone']}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  actionsPanel: {
    padding: 16,
    gap: 12,
    marginBottom: 12,
  },
  actionGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 10,
  },
  actionCell: {
    flex: 1,
    minWidth: 136,
  },
});
