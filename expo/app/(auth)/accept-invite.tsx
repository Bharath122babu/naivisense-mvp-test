import React, { useState } from 'react';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { Action, Heading, InlineError, Input, Panel, Screen } from '../../src/components/Ui';
export default function AcceptInvite() {
  const params = useLocalSearchParams<{ token?: string }>();
  const router = useRouter(); const { acceptInvitation } = useAuth();
  const [password, setPassword] = useState(''); const [confirm, setConfirm] = useState('');
  const [error, setError] = useState<string | null>(null); const [busy, setBusy] = useState(false);
  const submit = async () => {
    if (!params.token || params.token.length < 20) { setError('Invitation token is missing.'); return; }
    if (password.length < 8 || password.length > 128 || password !== confirm) { setError('Enter a matching password of 8–128 characters.'); return; }
    setBusy(true); setError(null);
    try { await acceptInvitation(params.token, password); router.replace('/(app)'); }
    catch (e) { setError(asMessage(e)); } finally { setBusy(false); }
  };
  return <Screen><Heading title="Activate your account" description="Only proceed if this invitation came from your centre."/>
    <Panel><Input label="Choose a password" value={password} secure onChange={setPassword} autoCapitalize="none"/>
    <Input label="Confirm password" value={confirm} secure onChange={setConfirm} autoCapitalize="none"/>
    <InlineError message={error}/><Action label="Accept invitation" busy={busy} onPress={() => void submit()}/></Panel>
    <Action label="Back to sign in" secondary onPress={() => router.replace('/(auth)/login')}/>
  </Screen>;
}
