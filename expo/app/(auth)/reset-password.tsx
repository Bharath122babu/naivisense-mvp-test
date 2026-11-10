import React, { useState } from 'react';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { Text } from 'react-native';
import { api } from '../../src/api/session';
import { asMessage } from '../../src/api/client';
import { Action, Heading, InlineError, Input, Panel, Screen, styles } from '../../src/components/Ui';
export default function ResetPassword() {
  const router = useRouter();
  const params = useLocalSearchParams<{ token?: string }>();
  const [password, setPassword] = useState('');
  const [confirm, setConfirm] = useState('');
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const submit = async () => {
    if (!params.token || params.token.length < 20) { setError('The reset link is missing its token.'); return; }
    if (password.length < 8 || password.length > 128 || password !== confirm) { setError('Use an 8–128 character password and matching confirmation.'); return; }
    setBusy(true); setError(null);
    try { await api.post('/auth/reset-password', { token: params.token, password }, { auth: false }); setDone(true); }
    catch (e) { setError(asMessage(e)); } finally { setBusy(false); }
  };
  return <Screen><Heading title="Set a new password" eyebrow="Account recovery"/>
    <Panel>{done ? <Text style={styles.body}>Password changed. You can now sign in.</Text> : <>
      <Input label="New password" value={password} secure autoCapitalize="none" onChange={setPassword}/>
      <Input label="Confirm password" value={confirm} secure autoCapitalize="none" onChange={setConfirm}/>
      <InlineError message={error}/><Action label="Reset password" busy={busy} onPress={() => void submit()}/>
    </>}</Panel><Action label="Sign in" secondary onPress={() => router.replace('/(auth)/login')}/>
  </Screen>;
}
