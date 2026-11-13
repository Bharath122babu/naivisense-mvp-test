import React, { useEffect, useState } from 'react';
import { View, Text, StyleSheet } from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { api } from '../../src/api/session';
import { asMessage } from '../../src/api/client';
import { Button } from '../../src/components/ui/Button';
import { Card } from '../../src/components/ui/Card';
import { colors, space, typographyStyles } from '../../src/theme/tokens';

export default function VerifyEmailScreen() {
  const { token } = useLocalSearchParams<{ token?: string }>();
  const router = useRouter();
  const [status, setStatus] = useState<'verifying' | 'success' | 'error'>('verifying');
  const [message, setMessage] = useState('Verifying your email address...');

  useEffect(() => {
    let active = true;
    if (!token || typeof token !== 'string') {
      setStatus('error');
      setMessage('Verification token is missing from this link.');
      return;
    }
    api.post<{ message?: string }>('/auth/verify-email', { token })
      .then((res) => {
        if (!active) return;
        setStatus('success');
        setMessage(res?.message || 'Email verified. You can now sign in.');
      })
      .catch((err: unknown) => {
        if (!active) return;
        setStatus('error');
        setMessage(asMessage(err) || 'This verification link is invalid or expired.');
      });
    return () => { active = false; };
  }, [token]);

  return (
    <View style={localStyles.container}>
      <Card>
        <Text style={localStyles.title}>
          {status === 'verifying' ? 'Checking Verification Link' : status === 'success' ? 'Email Verified' : 'Verification Failed'}
        </Text>
        <Text style={localStyles.message}>{message}</Text>
        {status !== 'verifying' && (
          <Button label="Return to Sign In" onPress={() => router.replace('/(auth)/login')} />
        )}
      </Card>
    </View>
  );
}

const localStyles = StyleSheet.create({
  container: {
    flex: 1,
    justifyContent: 'center',
    padding: space.xl,
    backgroundColor: colors.backgroundSubtle,
  },
  title: {
    ...typographyStyles.pageTitle,
    marginBottom: space.sm,
  },
  message: {
    ...typographyStyles.body,
    color: colors.textSecondary,
    marginBottom: space.lg,
  },
});
