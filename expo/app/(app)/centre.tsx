import React, { useState } from 'react';
import { Alert } from 'react-native';
import { api } from '../../src/api/session';
import { asMessage } from '../../src/api/client';
import { data } from '../../src/data/repositories';
import { useRemote } from '../../src/hooks/useRemote';
import { Action, Heading, InlineError, Input, Labeled, LoadState, Panel, Screen, SectionHeading } from '../../src/components/Ui';
export default function Centre() {
  const info = useRemote(() => data.centre.profile(), []);
  const [name, setName] = useState<string|null>(null); const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string|null>(null);
  async function save() {
    const value = (name ?? String(info.data?.center_name || '')).trim();
    if (value.length < 2 || value.length > 160) { setError('Centre name must be 2–160 characters.'); return; }
    setBusy(true); setError(null);
    try { await api.patch('/centre', { center_name: value }); await info.reload(); setName(null); }
    catch(e) { setError(asMessage(e)); }
    finally { setBusy(false); }
  }
  return <Screen><Heading title="Centre profile" eyebrow="Administration" description="Centre identity and contact information from FastAPI."/>
    <LoadState loading={info.loading} error={info.error} retry={()=>void info.reload()}>
      {info.data && <Panel>
        <Labeled label="Centre name" value={String(info.data.center_name || '')}/>
        <Labeled label="Status" value={String(info.data.status || '')}/>
        <Labeled label="Centre code" value={String(info.data.centre_code || '')}/>
        <Labeled label="City" value={String(info.data.city || '')}/>
        <Labeled label="Address" value={String(info.data.address || '')}/>
        <Labeled label="Time zone" value={String(info.data.timezone || '')}/>
        <Labeled label="Phone" value={String(info.data.contact_phone || '')}/>
        <Labeled label="Email" value={String(info.data.contact_email || '')}/>
      </Panel>}
      <SectionHeading>Update centre name</SectionHeading>
      <Input label="New centre name" value={name ?? String(info.data?.center_name || '')} onChange={setName}/>
      <InlineError message={error}/><Action label="Save centre name" busy={busy} onPress={()=>Alert.alert('Update centre?', 'This changes the name shown to all members.', [
        {text:'Cancel',style:'cancel'}, {text:'Update', onPress:()=>void save()}])}/>
    </LoadState>
  </Screen>;
}
