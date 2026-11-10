import React, { useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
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

export default function Recovery() {
  const router = useRouter();
  const [email, setEmail] = useState('');
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const submit = async () => {
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email.trim())) {
      setError('Enter a valid email address.');
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await api.post('/auth/forgot-password', { email: email.trim() }, { auth: false });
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
        title="Account Recovery"
        subtitle="Password Reset Request"
        onBack={() => router.replace('/(auth)/login')}
      />

      <Heading
        eyebrow="Authentication Assistance"
        title="Recover Your Account"
        description="Enter the verified email address associated with your centre profile. A secure reset token will be dispatched."
      />

      <Panel style={localStyles.formCard}>
        {done ? (
          <View style={{ gap: 12 }}>
            <NoticeBanner
              tone="teal"
              title="Reset Link Dispatched"
              message="If your email address is registered on our servers, an encrypted reset link has been dispatched. Please inspect your inbox and spam folder."
            />
            <Action
              label="Return to Sign In"
              onPress={() => router.replace('/(auth)/login')}
            />
          </View>
        ) : (
          <>
            <Input
              label="Registered Email Address"
              value={email}
              onChange={setEmail}
              placeholder="clinician@example.com"
              keyboardType="email-address"
              autoCapitalize="none"
              hint="Must match the email address registered during your facility onboarding."
            />
            <InlineError message={error} />
            <Action
              label="Dispatch Reset Link"
              busy={busy}
              disabled={!email.trim() || busy}
              onPress={() => void submit()}
            />
          </>
        )}
      </Panel>

      <Action
        label="Back to Sign In"
        onPress={() => router.replace('/(auth)/login')}
        secondary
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
