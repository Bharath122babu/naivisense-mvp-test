import React, { useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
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

export default function ChangePassword() {
  const router = useRouter();
  const { changePassword } = useAuth();
  const [oldValue, setOld] = useState('');
  const [next, setNext] = useState('');
  const [confirm, setConfirm] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const submit = async () => {
    if (next.length < 8 || next.length > 128 || next !== confirm || !oldValue) {
      setError('Please check the current password and matching new password (8–128 characters).');
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await changePassword(oldValue, next);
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
        title="Security Settings"
        subtitle="Password Rotation"
        onBack={() => router.back()}
      />

      <Heading
        eyebrow="Account Security"
        title="Change Your Password"
        description="Choose a strong password with at least 8 characters. Updating your password automatically invalidates other active sessions."
      />

      <Panel style={localStyles.formCard}>
        <Input
          label="Current Password"
          value={oldValue}
          secure
          onChange={setOld}
          autoCapitalize="none"
          placeholder="••••••••••••"
        />
        <Input
          label="New Secure Password"
          value={next}
          secure
          onChange={setNext}
          autoCapitalize="none"
          placeholder="Min. 8 characters"
        />
        <Input
          label="Confirm New Password"
          value={confirm}
          secure
          onChange={setConfirm}
          autoCapitalize="none"
          placeholder="Repeat new password"
        />

        <InlineError message={error} />

        <Action
          label="Update & Save Password"
          busy={busy}
          disabled={!oldValue || !next || !confirm || busy}
          onPress={() => void submit()}
        />
      </Panel>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  formCard: {
    padding: 18,
    gap: 12,
  },
});
