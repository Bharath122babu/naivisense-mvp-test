import React, { useState } from 'react';
import { RefreshControl, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { data } from '../../src/data/repositories';
import {
  Action,
  AppHeader,
  ConfirmationDialog,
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
import { color, colors, radius, typography } from '../../src/theme/tokens';
import { useRemote } from '../../src/hooks/useRemote';
import { Icon } from '../../src/components/Icons';
import { useSafeBack } from '../../src/navigation/back';

export default function Profile() {
  const { state, updateUser, logout } = useAuth();
  const router = useRouter();
  const goBack = useSafeBack();
  const current = useRemote(() => data.users.profile(), [state.user?._id]);
  const [name, setName] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [savedNotice, setSavedNotice] = useState<string | null>(null);
  const [confirmSignOut, setConfirmSignOut] = useState(false);

  async function saveName() {
    const value = (name ?? current.data?.name ?? '').trim();
    if (value.length < 2 || value.length > 100) {
      setError('Name must be between 2 and 100 characters.');
      return;
    }
    setError(null);
    setSavedNotice(null);
    setBusy(true);
    try {
      const updated = await data.users.updateName(value);
      updateUser(updated);
      await current.reload();
      setName(null);
      setSavedNotice('Your updated name is now live on your account.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function signOut() {
    setConfirmSignOut(false);
    setBusy(true);
    setError(null);
    try {
      await logout();
      router.replace('/(auth)/login');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  const roleText = (current.data?.role ?? state.user?.role ?? 'User').replace(/_/g, ' ');

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={current.loading}
          onRefresh={() => void current.reload()}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <AppHeader
        title="My Account"
        subtitle="User Profile & Security"
        onBack={goBack}
      />

      <Heading
        eyebrow="Account Details"
        title="Profile & Security Settings"
        description="Manage your professional or guardian profile, update contact details and configure account security."
      />

      <LoadState loading={current.loading} error={current.error} retry={() => void current.reload()}>
        {current.data ? (
          <>
            <Panel style={localStyles.userCard}>
              <View style={localStyles.userHeader}>
                <View style={localStyles.avatarCircle}>
                  <Text style={localStyles.avatarInitial}>
                    {(current.data.name || 'U').charAt(0).toUpperCase()}
                  </Text>
                </View>
                <View style={{ flex: 1 }}>
                  <Text style={localStyles.userName}>{current.data.name}</Text>
                  <Text style={localStyles.userPhone}>{current.data.phone}</Text>
                </View>
                <Tag tone="teal">{roleText.toUpperCase()}</Tag>
              </View>

              <View style={localStyles.detailsGrid}>
                <Labeled label="Email Address" value={current.data.email || 'Not provided'} />
                <Labeled label="Account Role" value={roleText.charAt(0).toUpperCase() + roleText.slice(1)} />
                <Labeled label="Account Identifier" value={current.data._id || current.data.id || '—'} />
              </View>
            </Panel>

            <SectionHeading>Personal Information</SectionHeading>
            <Panel style={{ padding: 16, gap: 10 }}>
              <Input
                label="Full Display Name"
                value={name ?? current.data.name}
                onChange={setName}
                placeholder="Dr. John Doe"
                hint="2–100 characters. Shown on clinical records and notes."
              />
              <InlineError message={error} />
              {savedNotice ? (
                <NoticeBanner tone="teal" title="Profile Saved" message={savedNotice} />
              ) : null}
              <Action label="Save Profile Name" onPress={() => void saveName()} busy={busy} />
            </Panel>
          </>
        ) : null}
      </LoadState>

      <SectionHeading>Account Security</SectionHeading>
      <Panel style={localStyles.securityCard}>
        <View style={localStyles.securityRow}>
          <View style={localStyles.securityIconBox}>
            <Icon name="lock" size={20} color={color.primary} />
          </View>
          <View style={{ flex: 1 }}>
            <Text style={localStyles.securityTitle}>Password & Authentication</Text>
            <Text style={localStyles.securitySub}>
              Update your account password or rotate security credentials.
            </Text>
          </View>
        </View>
        <Action
          label="Change Password"
          secondary
          onPress={() => router.push('/(auth)/change-password')}
        />
      </Panel>

      <Panel style={localStyles.signoutCard}>
        <View style={localStyles.signoutRow}>
          <View style={[localStyles.securityIconBox, { backgroundColor: color.dangerPale }]}>
            <Icon name="logout" size={20} color={color.danger} />
          </View>
          <View style={{ flex: 1 }}>
            <Text style={[localStyles.securityTitle, { color: color.danger }]}>
              Secure Sign Out
            </Text>
            <Text style={localStyles.securitySub}>
              Revokes your active session token from the cryptographic store.
            </Text>
          </View>
        </View>
        <Action
          label="Sign Out Securely"
          danger
          busy={busy}
          onPress={() => setConfirmSignOut(true)}
        />
      </Panel>

      <ConfirmationDialog
        visible={confirmSignOut}
        title="Sign Out from NaiviSense?"
        message="Your active device token will be revoked on the server. You must enter your password to sign in again."
        confirmLabel="Sign Out"
        destructive
        loading={busy}
        onCancel={() => setConfirmSignOut(false)}
        onConfirm={() => void signOut()}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  userCard: {
    padding: 16,
    gap: 14,
    marginBottom: 8,
  },
  userHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
  },
  avatarCircle: {
    width: 48,
    height: 48,
    borderRadius: radius.full,
    backgroundColor: color.primaryPale,
    justifyContent: 'center',
    alignItems: 'center',
  },
  avatarInitial: {
    fontFamily: typography.font,
    fontSize: 20,
    fontWeight: '800',
    color: color.primary,
  },
  userName: {
    fontFamily: typography.font,
    fontSize: 16,
    fontWeight: '800',
    color: color.ink,
  },
  userPhone: {
    fontFamily: typography.font,
    fontSize: 13,
    color: color.inkMuted,
    marginTop: 2,
  },
  detailsGrid: {
    paddingTop: 10,
    borderTopWidth: 1,
    borderTopColor: color.divider,
    gap: 8,
  },
  securityCard: {
    padding: 16,
    gap: 12,
    marginBottom: 8,
  },
  securityRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
  },
  securityIconBox: {
    width: 40,
    height: 40,
    borderRadius: radius.md,
    backgroundColor: color.primaryPale,
    justifyContent: 'center',
    alignItems: 'center',
  },
  securityTitle: {
    fontFamily: typography.font,
    fontSize: 14,
    fontWeight: '700',
    color: color.ink,
  },
  securitySub: {
    fontFamily: typography.font,
    fontSize: 12,
    color: color.inkMuted,
    marginTop: 2,
  },
  signoutCard: {
    padding: 16,
    gap: 12,
    marginBottom: 16,
    borderWidth: 1,
    borderColor: color.dangerBorder,
  },
  signoutRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
  },
});
