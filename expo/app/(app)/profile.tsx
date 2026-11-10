import React, { useState } from 'react';
import { Alert } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { data } from '../../src/data/repositories';
import { Action, Heading, InlineError, Input, Labeled, LoadState, Panel, Screen, SectionHeading } from '../../src/components/Ui';
import { useRemote } from '../../src/hooks/useRemote';
export default function Profile() {
  const { state, updateUser, logout } = useAuth(); const router = useRouter();
  const current = useRemote(() => data.users.profile(), [state.user?._id]);
  const [name, setName] = useState<string | null>(null); const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string|null>(null);
  async function saveName() {
    const value = (name ?? current.data?.name ?? '').trim();
    if (value.length < 2 || value.length > 100) { setError('Name must be between 2 and 100 characters.'); return; }
    setError(null); setBusy(true);
    try { const updated = await data.users.updateName(value); updateUser(updated); await current.reload(); setName(null); }
    catch(e) { setError(asMessage(e)); }
    finally { setBusy(false); }
  }
  async function signOut() {
    setBusy(true); setError(null);
    try { await logout(); router.replace('/(auth)/login'); }
    catch(e) { setError(asMessage(e)); }
    finally { setBusy(false); }
  }
  return <Screen><Heading title="My profile" eyebrow="Account" description="Manage your details and sign-in."/>
    <LoadState loading={current.loading} error={current.error} retry={()=>void current.reload()}>
      {current.data && <Panel>
        <Labeled label="Full name" value={current.data.name}/>
        <Labeled label="Phone" value={current.data.phone}/>
        <Labeled label="Role" value={current.data.role.replace(/_/g, ' ')}/>
        <Labeled label="Email" value={current.data.email || 'Not provided'}/>
        <Input label="Change name" value={name ?? current.data.name} onChange={setName}/>
        <InlineError message={error}/><Action label="Save profile" onPress={()=>void saveName()} busy={busy}/>
      </Panel>}
    </LoadState>
    <SectionHeading>Security</SectionHeading>
    <Action label="Change password" secondary onPress={()=>router.push('/(auth)/change-password')}/>
    <Action label="Sign out securely" danger onPress={()=>Alert.alert('Sign out?', 'Your current device session will be revoked on the server.', [
      { text:'Cancel', style:'cancel' }, { text:'Sign out', style:'destructive', onPress:()=>void signOut() }
    ])} busy={busy}/>
    <InlineError message={error}/>
  </Screen>;
}
