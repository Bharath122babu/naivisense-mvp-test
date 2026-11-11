import React, { useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { api } from '../../src/api/session';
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
  SectionHeading,
  Tag,
  styles,
} from '../../src/components/Ui';
import { color, radius, typography } from '../../src/theme/tokens';

export default function JoinCentre() {
  const router = useRouter();
  const [code, setCode] = useState('');
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [email, setEmail] = useState('');
  const [role, setRole] = useState<'parent' | 'clinician'>('parent');
  const [receipt, setReceipt] = useState('');
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const submit = async (statusOnly = false) => {
    if (!statusOnly && (!code.trim() || name.trim().length < 2 || !/^\+[1-9]\d{7,14}$/.test(phone.trim()))) {
      setError('Enter your facility code, full name, and phone number with international country code (e.g. +91).');
      return;
    }
    if (statusOnly && receipt.trim().length < 32) {
      setError('Enter the complete private receipt token.');
      return;
    }
    setBusy(true);
    setError(null);
    setMessage(null);
    try {
      const response = await api.post<{ receipt?: string; message?: string }>(
        statusOnly ? '/auth/join-status' : '/auth/join-requests',
        statusOnly
          ? { receipt: receipt.trim() }
          : {
              centre_code: code.trim().toUpperCase(),
              name: name.trim(),
              phone: phone.trim(),
              ...(email.trim() ? { email: email.trim() } : {}),
              requested_role: role,
            },
        { auth: false, idempotent: false }
      );
      if (response.receipt) setReceipt(response.receipt);
      setMessage(response.message ?? 'Membership application received.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Screen>
      <AppHeader
        title="Join a Centre"
        subtitle="Membership Intake"
        onBack={() => router.replace('/(auth)/login')}
      />

      <Heading
        eyebrow="Centre Affiliation"
        title="Apply for Centre Membership"
        description="Connect with your child’s therapy facility. Membership requests are reviewed and approved directly by facility administrators."
      />

      <Panel style={localStyles.formCard}>
        <SectionHeading>Applicant Information</SectionHeading>
        <Input
          label="Centre Identifier Code"
          value={code}
          onChange={setCode}
          placeholder="e.g. NVS-BEN-0001"
          autoCapitalize="characters"
          hint="Issued by your child's developmental clinic."
        />
        <Input
          label="Full Legal Name"
          value={name}
          onChange={setName}
          placeholder="First and last name"
        />
        <Input
          label="Mobile Phone with Country Code"
          value={phone}
          onChange={setPhone}
          keyboardType="phone-pad"
          placeholder="+919876543210"
          autoCapitalize="none"
          hint="Required format: +<country_code><number>."
        />
        <Input
          label="Email Address (optional)"
          value={email}
          onChange={setEmail}
          keyboardType="email-address"
          placeholder="contact@example.com"
          autoCapitalize="none"
        />

        <Text style={styles.fieldLabel}>Role you are applying for</Text>
        <View style={localStyles.roleRow}>
          <Action
            label={role === 'parent' ? '✓ Parent / Guardian' : 'Parent / Guardian'}
            secondary={role !== 'parent'}
            compact
            onPress={() => setRole('parent')}
          />
          <Action
            label={role === 'clinician' ? '✓ Clinical Specialist' : 'Clinical Specialist'}
            secondary={role !== 'clinician'}
            compact
            onPress={() => setRole('clinician')}
          />
        </View>

        <InlineError message={error} />

        <Action
          label="Submit Application for Review"
          busy={busy}
          disabled={busy}
          onPress={() => void submit(false)}
        />
      </Panel>

      <SectionHeading>Existing Application Status</SectionHeading>
      <Panel style={localStyles.formCard}>
        <NoticeBanner
          tone="info"
          title="Private Receipt Verification"
          message="If you previously submitted a join request, paste your secret receipt token below to retrieve real-time status."
        />

        <Input
          label="Secret Receipt Token"
          value={receipt}
          onChange={setReceipt}
          autoCapitalize="none"
          multiline
          placeholder="Paste your 64-character receipt token..."
        />

        <Action
          label="Check Application Status"
          busy={busy}
          secondary
          disabled={!receipt.trim() || busy}
          onPress={() => void submit(true)}
        />

        {message ? (
          <View style={localStyles.statusMessageBox}>
            <Text style={localStyles.statusMessageText}>{message}</Text>
          </View>
        ) : null}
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
    padding: 16,
    gap: 12,
    marginBottom: 10,
  },
  roleRow: {
    flexDirection: 'row',
    gap: 10,
    marginVertical: 4,
  },
  statusMessageBox: {
    padding: 12,
    borderRadius: radius.md,
    backgroundColor: color.primaryPale,
    borderWidth: 1,
    borderColor: color.primaryBorder,
    marginTop: 4,
  },
  statusMessageText: {
    fontFamily: typography.font,
    fontSize: 14,
    color: color.primaryDeep,
    lineHeight: 20,
  },
});
