import React, { useState } from 'react';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { Action, Heading, InlineError, Input, Panel, Screen } from '../../src/components/Ui';
export default function ChangePassword() {
  const router = useRouter(); const { changePassword } = useAuth();
  const [oldValue, setOld] = useState(''); const [next, setNext] = useState(''); const [confirm, setConfirm] = useState('');
  const [error, setError] = useState<string | null>(null); const [busy, setBusy] = useState(false);
  const submit = async () => {
    if (next.length < 8 || next.length > 128 || next !== confirm || !oldValue) { setError('Check the current password and matching new password (8–128 characters).'); return; }
    setBusy(true); setError(null);
    try { await changePassword(oldValue, next); router.replace('/(app)'); }
    catch (e) { setError(asMessage(e)); } finally { setBusy(false); }
  };
  return <Screen><Heading title="Change your password" description="You must update your password to continue."/>
    <Panel><Input label="Current password" value={oldValue} secure onChange={setOld} autoCapitalize="none"/>
      <Input label="New password" value={next} secure onChange={setNext} autoCapitalize="none"/>
      <Input label="Confirm new password" value={confirm} secure onChange={setConfirm} autoCapitalize="none"/>
      <InlineError message={error}/><Action label="Save password" busy={busy} onPress={() => void submit()}/>
    </Panel>
  </Screen>;
}
