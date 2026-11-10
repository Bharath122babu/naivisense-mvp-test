import React, { useState } from 'react';
import { useRouter } from 'expo-router';
import { Text } from 'react-native';
import { api } from '../../src/api/session';
import { asMessage } from '../../src/api/client';
import { Action, Heading, InlineError, Input, Panel, Screen, Tag, styles } from '../../src/components/Ui';
export default function JoinCentre() {
  const router = useRouter();
  const [code, setCode] = useState(''); const [name, setName] = useState(''); const [phone, setPhone] = useState('');
  const [email, setEmail] = useState(''); const [role, setRole] = useState<'parent' | 'clinician'>('parent');
  const [receipt, setReceipt] = useState(''); const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null); const [busy, setBusy] = useState(false);
  const submit = async (statusOnly = false) => {
    if (!statusOnly && (!code.trim() || name.trim().length < 2 || !/^\+[1-9]\d{7,14}$/.test(phone.trim()))) {
      setError('Enter your centre ID, name, and phone with country code.'); return;
    }
    if (statusOnly && receipt.trim().length < 32) { setError('Enter the complete private receipt.'); return; }
    setBusy(true); setError(null); setMessage(null);
    try {
      const response = await api.post<{ receipt?: string; message?: string }> (
        statusOnly ? '/auth/join-status' : '/auth/join-requests',
        statusOnly ? { receipt: receipt.trim() } : { centre_code: code.trim().toUpperCase(), name: name.trim(),
          phone: phone.trim(), ...(email.trim() ? { email: email.trim() } : {}), requested_role: role }, { auth: false, idempotent: false });
      if (response.receipt) setReceipt(response.receipt);
      setMessage(response.message ?? 'Request received.');
    } catch (e) { setError(asMessage(e)); } finally { setBusy(false); }
  };
  return <Screen><Heading eyebrow="Centre membership" title="Join NaiviSense"
    description="Membership is approved by your centre. A request does not create an account or give access to clinical records."/>
    <Panel><Input label="Centre ID" value={code} onChange={setCode} placeholder="NVS-BEN-0001" autoCapitalize="characters"/>
      <Input label="Full name" value={name} onChange={setName}/>
      <Input label="Mobile with country code" value={phone} onChange={setPhone} keyboardType="phone-pad" placeholder="+919876543210" autoCapitalize="none"/>
      <Input label="Email (optional)" value={email} onChange={setEmail} keyboardType="email-address" autoCapitalize="none"/>
      <Text style={styles.fieldLabel}>Apply as</Text>
      <Action label={role === 'parent' ? '✓ Parent / guardian' : 'Parent / guardian'} secondary onPress={() => setRole('parent')}/>
      <Action label={role === 'clinician' ? '✓ Clinical staff' : 'Clinical staff'} secondary onPress={() => setRole('clinician')}/>
      <InlineError message={error}/>
      <Action label="Submit for centre review" busy={busy} onPress={() => void submit()}/>
    </Panel>
    <Panel><Tag>Private receipt</Tag><Text style={[styles.body, { marginVertical: 10 }]}>Keep this receipt securely. Anyone with it can check your request status.</Text>
      <Input label="Receipt" value={receipt} onChange={setReceipt} autoCapitalize="none" multiline />
      <Action label="Check request status" busy={busy} secondary onPress={() => void submit(true)}/>
    </Panel>
    {message ? <Panel><Text style={{ color: '#174E8A', lineHeight: 21 }}>{message}</Text></Panel> : null}
    <Action label="Back to sign in" secondary onPress={() => router.replace('/(auth)/login')}/>
  </Screen>;
}
