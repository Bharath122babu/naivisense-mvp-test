import React, { useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { api } from '../../src/api/session';
import { asMessage } from '../../src/api/client';
import {
  Action,
  AppHeader,
  Heading,
  InlineError,
  Input,
  NoticeBanner,
  Panel,
  Screen,
  styles,
} from '../../src/components/Ui';
import { color, radius, typography } from '../../src/theme/tokens';

export default function ResetPassword() {
  const router = useRouter();
  const params = useLocalSearchParams<{ token?: string }>();
  const [password, setPassword] = useState('');
  const [confirm, setConfirm] = useState('');
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const submit = async () => {
    if (!params.token || params.token.length < 20) {
      setError('The recovery reset token in your link is missing or expired.');
      return;
    }
    if (password.length < 8 || password.length > 128 || password !== confirm) {
      setError('Choose a password with 8–128 characters and ensure both entries match.');
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await api.post('/auth/reset-password', { token: params.token, password }, { auth: false });
      setDone(true);
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Screen>
      <AppHeader
        title="Set New Password"
        subtitle="Security Credential Reset"
        onBack={() => router.replace('/(auth)/login')}
      />

      <Heading
        eyebrow="Account Recovery"
        title="Create a New Password"
        description="Your identity has been verified via the reset link. Choose a new secure password to restore access."
      />

      <Panel style={localStyles.formCard}>
        {done ? (
          <View style={{ gap: 12 }}>
            <NoticeBanner
              tone="teal"
              title="Password Reset Successful"
              message="Your new credentials have been safely committed. You may now sign in."
            />
            <Action
              label="Proceed to Sign In"
              onPress={() => router.replace('/(auth)/login')}
            />
          </View>
        ) : (
          <>
            <Input
              label="New Secure Password"
              value={password}
              secure
              autoCapitalize="none"
              onChange={setPassword}
              placeholder="Min. 8 characters"
            />
            <Input
              label="Confirm New Password"
              value={confirm}
              secure
              autoCapitalize="none"
              onChange={setConfirm}
              placeholder="Repeat password"
            />

            <InlineError message={error} />

            <Action
              label="Save New Password"
              busy={busy}
              disabled={!password || !confirm || busy}
              onPress={() => void submit()}
            />
          </>
        )}
      </Panel>

      <Action
        label="Return to Sign In"
        secondary
        onPress={() => router.replace('/(auth)/login')}
      />
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  formCard: {
    padding: 18,
    gap: 12,
  },
});
