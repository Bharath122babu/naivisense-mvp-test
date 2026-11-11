import React, { useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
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

export default function AcceptInvite() {
  const params = useLocalSearchParams<{ token?: string }>();
  const router = useRouter();
  const { acceptInvitation } = useAuth();
  const [password, setPassword] = useState('');
  const [confirm, setConfirm] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const submit = async () => {
    if (!params.token || params.token.length < 20) {
      setError('Invitation security token is missing from this link.');
      return;
    }
    if (password.length < 8 || password.length > 128 || password !== confirm) {
      setError('Choose a password of 8–128 characters and ensure both fields match.');
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await acceptInvitation(params.token, password);
      router.replace('/(app)');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Screen>
      <AppHeader
        title="Activate Account"
        subtitle="Onboarding Credential Setup"
        onBack={() => router.replace('/(auth)/login')}
      />

      <Heading
        eyebrow="Onboarding"
        title="Activate Your Account"
        description="You have received an invitation from your therapy centre. Set a private password to complete your account activation."
      />

      <NoticeBanner
        tone="teal"
        title="Verified Medical Onboarding"
        message="Only accept this invitation if delivered directly by authorized personnel from your child development centre."
      />

      <Panel style={localStyles.formCard}>
        <Input
          label="Choose Your Password"
          value={password}
          secure
          onChange={setPassword}
          autoCapitalize="none"
          placeholder="Min. 8 characters"
        />
        <Input
          label="Confirm Your Password"
          value={confirm}
          secure
          onChange={setConfirm}
          autoCapitalize="none"
          placeholder="Repeat password"
        />

        <InlineError message={error} />

        <Action
          label="Activate Account & Sign In"
          busy={busy}
          disabled={!password || !confirm || busy}
          onPress={() => void submit()}
        />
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
