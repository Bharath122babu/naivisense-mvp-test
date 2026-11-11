import React, { useState } from 'react';
import { useRouter, type Href } from 'expo-router';
import { Alert, StyleSheet, Text, View } from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { Action, Heading, Panel, RecordRow, Screen, SectionHeading, Tag } from '../../src/components/Ui';
import { Icon, type IconName } from '../../src/components/Icons';
import type { Role } from '../../src/data/domain';
import { firstName, roleTitle } from '../../src/data/domain';
import { color, round, shadow, space, typography } from '../../src/theme/tokens';

interface NavGroupItem {
  label: string;
  description: string;
  href: any;
  icon: IconName;
  roles?: Role[];
}

interface NavGroup {
  title: string;
  items: NavGroupItem[];
}

export default function More() {
  const { state, logout } = useAuth();
  const router = useRouter();
  const user = state.user;
  const role = user?.role ?? 'parent';
  const [signingOut, setSigningOut] = useState(false);

  const handleSignOut = () => {
    Alert.alert(
      'Sign Out',
      'Are you sure you want to sign out of NaiviSense?',
      [
        { text: 'Cancel', style: 'cancel' },
        {
          text: 'Sign Out',
          style: 'destructive',
          onPress: async () => {
            setSigningOut(true);
            try {
              await logout();
            } finally {
              setSigningOut(false);
            }
          },
        },
      ]
    );
  };

  const allCareItems: NavGroupItem[] = [
    {
      label: 'Children Directory',
      description: 'View and manage enrolled child care records',
      href: '/(app)/children',
      icon: 'users',
      roles: ['parent', 'therapist', 'center_head', 'lead_therapist', 'dietician', 'clinical_psychologist'],
    },
    {
      label: 'Sessions & Appointments',
      description: 'View scheduled therapy and clinical appointments',
      href: '/(app)/sessions',
      icon: 'calendar',
      roles: ['parent', 'therapist', 'center_head', 'lead_therapist', 'dietician', 'clinical_psychologist'],
    },
    {
      label: 'Clinical Concerns Queue',
      description: 'Review, supervise, and resolve caregiver and therapy concerns',
      href: '/(app)/concerns',
      icon: 'alert-circle',
      roles: ['parent', 'center_head', 'therapist', 'lead_therapist', 'clinical_psychologist'],
    },
    {
      label: 'Clinical Videos',
      description: 'Authorised protected video therapy recordings',
      href: '/(app)/videos',
      icon: 'video',
      roles: ['parent', 'center_head', 'therapist', 'lead_therapist', 'dietician', 'clinical_psychologist'],
    },
    {
      label: 'AI Clinical Workspace',
      description: 'Clinical assistance, reference retrieval, and speech prompts',
      href: '/(app)/workspace',
      icon: 'workspace',
      roles: ['center_head', 'therapist', 'lead_therapist', 'dietician', 'clinical_psychologist'],
    },
    {
      label: 'Reviews & Feedback',
      description: 'Session feedback, follow-up actions, and parental comments',
      href: '/(app)/reviews',
      icon: 'reviews',
      roles: ['center_head', 'therapist', 'lead_therapist', 'parent'],
    },
    {
      label: 'Clinical Verifications',
      description: 'Supervisory sign-off and milestone verification',
      href: '/(app)/verification',
      icon: 'shield',
      roles: ['center_head', 'therapist', 'lead_therapist'],
    },
    {
      label: 'Diet Requests',
      description: 'Diet consultation requests and meal planning',
      href: '/(app)/diet/requests',
      icon: 'diet',
      roles: ['center_head', 'therapist', 'lead_therapist', 'dietician'],
    },
  ];
  const careItems = allCareItems.filter((item) => !item.roles || item.roles.includes(role));

  const allOperationsItems: NavGroupItem[] = [
    {
      label: 'Centre Profile',
      description: 'Operating details, address, and centre configuration',
      href: '/(app)/centre',
      icon: 'centres',
      roles: ['center_head'],
    },
    {
      label: 'Team & Specialists',
      description: 'Directory of therapists, psychologists, and clinicians',
      href: '/(app)/team',
      icon: 'users',
      roles: ['center_head'],
    },
    {
      label: 'Manage Enrolments',
      description: 'Search, deactivate, or restore child and staff records',
      href: '/(app)/enrollments',
      icon: 'file-text',
      roles: ['center_head'],
    },
    {
      label: 'Membership Applications',
      description: 'Review pending parent and specialist join requests',
      href: '/(app)/join-requests',
      icon: 'users',
      roles: ['center_head'],
    },
    {
      label: 'Payments & Billing',
      description: 'Invoice records and parent payment tracking',
      href: '/(app)/payments',
      icon: 'credit-card',
      roles: ['parent', 'center_head'],
    },
    {
      label: 'AI Knowledge Jobs',
      description: 'Clinical reference ingestion and vector status',
      href: '/(app)/reference-jobs',
      icon: 'activity',
      roles: ['center_head', 'platform_admin'],
    },
    {
      label: 'Appointment Calendar & Google Sync',
      description: 'Day & 7-day clinical agenda, schedule sessions, and Google Calendar sync',
      href: '/(app)/calendar',
      icon: 'calendar',
      roles: ['parent', 'center_head', 'therapist', 'lead_therapist', 'dietician', 'clinical_psychologist'],
    },
    {
      label: 'Partner Centres',
      description: 'Tenant management and centre approvals',
      href: '/(app)/centres',
      icon: 'centres',
      roles: ['platform_admin'],
    },
  ];
  const operationsItems = allOperationsItems.filter((item) => !item.roles || item.roles.includes(role));

  const accountItems: NavGroupItem[] = [
    {
      label: 'My Profile',
      description: 'Personal details and credentials',
      href: '/(app)/profile',
      icon: 'users',
    },
    {
      label: 'Notifications',
      description: 'Centre announcements and alerts',
      href: '/(app)/notifications',
      icon: 'bell',
    },
  ];

  return (
    <Screen>
      <Heading
        title="More"
        description="Tools, clinical records, and account settings."
      />

      {/* User Identity Profile Card */}
      <Panel style={styles.profileCard}>
        <View style={styles.profileAvatar}>
          <Text style={styles.profileAvatarText}>
            {(user?.name || 'U').slice(0, 1).toUpperCase()}
          </Text>
        </View>
        <View style={{ flex: 1 }}>
          <View style={styles.profileNameRow}>
            <Text style={styles.profileName} numberOfLines={1}>
              {user?.name || 'Account'}
            </Text>
            <Tag tone="teal" size="compact">
              {roleTitle(role)}
            </Tag>
          </View>
          <Text style={styles.profilePhone}>{user?.phone || 'Secure login'}</Text>
        </View>
      </Panel>

      {/* Account Settings */}
      <SectionHeading>Account & Alerts</SectionHeading>
      <Panel style={styles.groupPanel}>
        {accountItems.map((item, idx) => (
          <RecordRow
            key={item.label}
            title={item.label}
            description={item.description}
            icon={item.icon}
            onPress={() => router.push(item.href)}
          />
        ))}
      </Panel>

      {/* Care & Clinical Workflows */}
      {careItems.length > 0 ? (
        <>
          <SectionHeading>Care & Clinical</SectionHeading>
          <Panel style={styles.groupPanel}>
            {careItems.map((item) => (
              <RecordRow
                key={item.label}
                title={item.label}
                description={item.description}
                icon={item.icon}
                onPress={() => router.push(item.href)}
              />
            ))}
          </Panel>
        </>
      ) : null}

      {/* Centre Operations */}
      {operationsItems.length > 0 ? (
        <>
          <SectionHeading>Centre Operations</SectionHeading>
          <Panel style={styles.groupPanel}>
            {operationsItems.map((item) => (
              <RecordRow
                key={item.label}
                title={item.label}
                description={item.description}
                icon={item.icon}
                onPress={() => router.push(item.href)}
              />
            ))}
          </Panel>
        </>
      ) : null}

      {/* Sign Out Action */}
      <SectionHeading>Session</SectionHeading>
      <Action
        label={signingOut ? 'Signing out…' : 'Sign out securely'}
        onPress={handleSignOut}
        danger
        icon="logout"
        busy={signingOut}
      />

      {/* Compliance / Build Footer */}
      <View style={styles.footerNote}>
        <Text style={styles.footerText}>NaiviSense Pediatric Healthcare Platform</Text>
        <Text style={styles.footerSubText}>HIPAA & DPDP Protected · Server Verified</Text>
      </View>
    </Screen>
  );
}

const styles = StyleSheet.create({
  profileCard: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    backgroundColor: color.surface,
    padding: space.md,
    marginBottom: space.lg,
  },
  profileAvatar: {
    width: 48,
    height: 48,
    borderRadius: round.full,
    backgroundColor: color.primaryPale,
    borderWidth: 1.5,
    borderColor: color.primaryBorder,
    justifyContent: 'center',
    alignItems: 'center',
  },
  profileAvatarText: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.primary,
  },
  profileNameRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    marginBottom: 2,
  },
  profileName: {
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
    color: color.ink,
    flex: 1,
  },
  profilePhone: {
    fontSize: typography.size.small,
    color: color.inkMuted,
  },
  groupPanel: {
    paddingVertical: 2,
    paddingHorizontal: space.md,
    marginBottom: space.md,
  },
  footerNote: {
    alignItems: 'center',
    paddingVertical: space.xxxl,
    gap: 4,
  },
  footerText: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    fontWeight: typography.weight.medium,
  },
  footerSubText: {
    fontSize: typography.size.tiny,
    color: color.inkSubtle,
    letterSpacing: 0.3,
  },
});
