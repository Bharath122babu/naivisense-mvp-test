import React, { useState } from 'react';
import { useRouter } from 'expo-router';
import { Image, Text, View } from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { Action, Heading, InlineError, Input, Panel, Screen, styles } from '../../src/components/Ui';
import { color } from '../../src/theme/tokens';
import { asMessage } from '../../src/api/client';
import { api } from '../../src/api/session';
import { checkBackendReady } from '../../src/api/connectivity';

function phoneNumber(raw: string): string {
  const trimmed = raw.trim().replace(/[\s()-]/g, '');
  return /^\d{10}$/.test(trimmed) ? '+91' + trimmed : trimmed;
}
export default function Login() {
  const router = useRouter();
  const { login, state } = useAuth();
  const [phone, setPhone] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [connectivity, setConnectivity] = useState<string | null>(null);
  const [checking, setChecking] = useState(false);
  const verifyConnection = async () => {
    setChecking(true);setConnectivity(null);
    try { await checkBackendReady(api.baseUrl); setConnectivity('Backend connection verified.'); }
    catch (e) { setConnectivity(asMessage(e)); }
    finally { setChecking(false); }
  };
  const submit = async () => {
    const formatted = phoneNumber(phone);
    if (!/^\+[1-9]\d{7,14}$/.test(formatted)) { setError('Enter a valid mobile number with country code.'); return; }
    if (password.length < 8 || password.length > 128) { setError('Password must contain 8–128 characters.'); return; }
    setError(null); setBusy(true);
    try { await login(formatted, password); router.replace('/(app)'); }
    catch (e) { setError(asMessage(e)); }
    finally { setBusy(false); }
  };
  return <Screen>
    <View style={{ alignItems: 'center', marginTop: 24, marginBottom: 27 }}>
      <Image source={require('../../assets/brand/naivisense-logo.png')}
        style={{ height: 78, width: 146 }} resizeMode="contain" accessibilityLabel="NaiviSense logo"/>
      <Text style={{ color: color.muted, marginTop: 4 }}>Care, connected.</Text>
    </View>
    <Heading eyebrow="Secure sign in" title="Welcome back" description="Connect with your centre and continue your child’s care journey." />
    <Panel>
      <Input label="Mobile number" placeholder="10-digit number or +country code" value={phone}
        keyboardType="phone-pad" onChange={setPhone} autoCapitalize="none" hint="Indian 10-digit numbers are automatically prefixed with +91."/>
      <Input label="Password" placeholder="Your password" value={password} onChange={setPassword}
        secure autoCapitalize="none" />
      <InlineError message={error ?? state.error}/>
      <Action label="Sign in" busy={busy || state.busy} onPress={() => void submit()} />
      <Action label="Check server connection" onPress={() => void verifyConnection()} busy={checking} secondary />
      {connectivity ? <Text accessibilityRole="text" accessibilityLiveRegion="polite" style={styles.small}>{connectivity}</Text> : null}
      <Action label="Forgot password?" onPress={() => router.push('/(auth)/recovery')} secondary />
    </Panel>
    <Text style={[styles.body, { textAlign: 'center' }]}>New to NaiviSense? Your centre must approve membership first.</Text>
    <Action label="Request to join a centre" onPress={() => router.push('/(auth)/join-centre')} secondary />
  </Screen>;
}
