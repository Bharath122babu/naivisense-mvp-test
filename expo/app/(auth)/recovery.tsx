import React, { useState } from 'react';
import { useRouter } from 'expo-router';
import { Text } from 'react-native';
import { api } from '../../src/api/session';
import { asMessage } from '../../src/api/client';
import { Action, Heading, InlineError, Input, Panel, Screen, styles } from '../../src/components/Ui';
export default function Recovery() {
  const router = useRouter();
  const [email, setEmail] = useState('');
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const submit = async () => {
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email.trim())) { setError('Enter a valid email address.'); return; }
    setBusy(true); setError(null);
    try { await api.post('/auth/forgot-password', { email: email.trim() }, { auth: false }); setDone(true); }
    catch (e) { setError(asMessage(e)); } finally { setBusy(false); }
  };
  return <Screen>
    <Heading title="Password recovery" eyebrow="Account access" description="Use the email registered with your centre account." />
    <Panel>{done ? <Text style={styles.body}>If your email is registered, a password-reset link will arrive. Check your inbox and spam folder.</Text> : <>
      <Input label="Email address" value={email} onChange={setEmail} placeholder="you@example.com" keyboardType="email-address" autoCapitalize="none"/>
      <InlineError message={error}/><Action label="Request reset link" busy={busy} onPress={() => void submit()}/>
    </>}</Panel>
    <Action label="Back to sign in" onPress={() => router.replace('/(auth)/login')} secondary />
  </Screen>;
}
