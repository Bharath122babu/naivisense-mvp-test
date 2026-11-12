import React, { useState } from 'react';
import { useRouter, type Href } from 'expo-router';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import {
  Action,
  Avatar,
  ConfirmationDialog,
  Panel,
  RecordRow,
  Screen,
  SectionHeading,
  Tag,
} from '../../src/components/Ui';
import { Icon } from '../../src/components/Icons';
import { getMoreMenuGroupsForRole } from '../../src/navigation/config';
import { roleTitle } from '../../src/data/domain';
import { colors, componentDimensions, space, typography, typographyStyles } from '../../src/theme/tokens';

export default function More() {
  const { state, logout } = useAuth();
  const router = useRouter();
  const user = state.user;
  const role = user?.role ?? 'parent';

  const [signingOut, setSigningOut] = useState(false);
  const [confirmSignOut, setConfirmSignOut] = useState(false);

  const groups = getMoreMenuGroupsForRole(role);

  const handleConfirmSignOut = async () => {
    setSigningOut(true);
    try {
      await logout();
      setConfirmSignOut(false);
    } finally {
      setSigningOut(false);
    }
  };

  return (
    <Screen>
      <Text style={localStyles.introText}>
        Access clinical workflows, centre operations, and account preferences.
      </Text>

      {/* Clickable Account Profile Card */}
      <Pressable
        accessibilityRole="button"
        accessibilityLabel="Open profile and security settings"
        onPress={() => router.push('/(app)/profile')}
        style={({ pressed }) => [pressed && { opacity: 0.78 }]}
      >
        <Panel style={localStyles.profileCard}>
          <Avatar
            name={user?.name || 'Account'}
            imageUrl={user?.photo_url_signed}
            role={role}
            size="lg"
          />
          <View style={localStyles.profileMeta}>
            <View style={localStyles.profileNameRow}>
              <Text style={localStyles.profileName} numberOfLines={1}>
                {user?.name || 'Account'}
              </Text>
              <Tag tone="teal" size="compact">
                {roleTitle(role)}
              </Tag>
            </View>
            <Text style={localStyles.profilePhone} numberOfLines={1}>
              {user?.phone || user?.email || 'Verified account'}
            </Text>
          </View>
          <Icon
            name="chevron-right"
            size={componentDimensions.iconSize.md}
            color={colors.textSecondary}
          />
        </Panel>
      </Pressable>

      {/* Role-Scoped Navigation Directory Groups */}
      {groups.map((group) => (
        <View key={group.id}>
          <SectionHeading>{group.title}</SectionHeading>
          <Panel style={localStyles.groupPanel}>
            {group.items.map((item) => (
              <RecordRow
                key={item.href}
                title={item.label}
                description={item.description}
                icon={item.icon}
                onPress={() => router.push(item.href as Href)}
              />
            ))}
          </Panel>
        </View>
      ))}

      {/* Sign Out Action */}
      <SectionHeading>Session</SectionHeading>
      <Action
        label={signingOut ? 'Signing out…' : 'Sign out securely'}
        onPress={() => setConfirmSignOut(true)}
        danger
        icon="logout"
        busy={signingOut}
      />

      {/* Compliance Footer */}
      <View style={localStyles.footerNote}>
        <Text style={localStyles.footerText}>NaiviSense Pediatric Healthcare Platform</Text>
        <Text style={localStyles.footerSubText}>HIPAA & DPDP Protected · Server Verified</Text>
      </View>

      <ConfirmationDialog
        visible={confirmSignOut}
        title="Sign out of NaiviSense?"
        message="Your active session token will be securely revoked on this device. You can sign back in at any time."
        confirmLabel="Sign Out"
        cancelLabel="Stay Signed In"
        destructive
        loading={signingOut}
        onConfirm={() => void handleConfirmSignOut()}
        onCancel={() => {
          if (!signingOut) setConfirmSignOut(false);
        }}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  introText: {
    ...typographyStyles.bodySecondary,
    marginBottom: space.md,
  },
  profileCard: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    backgroundColor: colors.surface,
    padding: space.md,
    marginBottom: space.md,
  },
  profileMeta: {
    flex: 1,
    minWidth: 0,
  },
  profileNameRow: {
    flexDirection: 'row',
    alignItems: 'center',
    flexWrap: 'wrap',
    gap: space.sm,
    marginBottom: 2,
  },
  profileName: {
    fontFamily: typography.fontFamily.bold,
    fontSize: typography.size.callout,
    fontWeight: typography.weight.bold,
    color: colors.textPrimary,
    flexShrink: 1,
  },
  profilePhone: {
    fontFamily: typography.fontFamily.regular,
    fontSize: typography.size.small,
    color: colors.textSecondary,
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
    fontFamily: typography.fontFamily.medium,
    fontSize: typography.size.small,
    color: colors.textSecondary,
    fontWeight: typography.weight.medium,
  },
  footerSubText: {
    fontFamily: typography.fontFamily.regular,
    fontSize: typography.size.tiny,
    color: colors.textSubtle,
    letterSpacing: 0.3,
  },
});
