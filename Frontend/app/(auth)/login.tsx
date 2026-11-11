import React, { useState } from 'react';
import { useRouter } from 'expo-router';
import { Image, Pressable, StyleSheet, Text, View } from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { Action, Heading, InlineError, Input, NoticeBanner, Panel, Screen, Tag } from '../../src/components/Ui';
import { Icon } from '../../src/components/Icons';
import { color, round, shadow, space, typography } from '../../src/theme/tokens';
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
  const [showPassword, setShowPassword] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [connectivity, setConnectivity] = useState<{ ok: boolean; message: string } | null>(null);
  const [checking, setChecking] = useState(false);

  const verifyConnection = async () => {
    setChecking(true);
    setConnectivity(null);
    try {
      await checkBackendReady(api.baseUrl);
      setConnectivity({ ok: true, message: 'Connected to NaiviSense server (ready).' });
    } catch (e) {
      setConnectivity({ ok: false, message: asMessage(e) });
    } finally {
      setChecking(false);
    }
  };

  const submit = async () => {
    const formatted = phoneNumber(phone);
    if (!/^\+[1-9]\d{7,14}$/.test(formatted)) {
      setError('Enter a valid mobile number with country code (e.g. 9876543210).');
      return;
    }
    if (password.length < 8 || password.length > 128) {
      setError('Password must contain 8–128 characters.');
      return;
    }
    setError(null);
    setBusy(true);
    try {
      await login(formatted, password);
      router.replace('/(app)');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Screen>
      <View style={styles.loginWrapper}>
        {/* Brand Header */}
        <View style={styles.brandHeader}>
          <Image
            source={require('../../assets/brand/naivisense-logo.png')}
            style={styles.logo}
            resizeMode="contain"
            accessibilityLabel="NaiviSense logo"
          />
          <Text style={styles.brandTagline}>Care, connected.</Text>
        </View>

        {/* Welcome Heading */}
        <Heading
          eyebrow="Secure Sign In"
          title="Welcome back"
          description="Connect with your centre and continue your child’s care journey."
        />

        {/* Credentials Form Panel */}
        <Panel style={styles.cardPanel}>
          <Input
            label="Mobile number"
            placeholder="10-digit number or +91..."
            value={phone}
            keyboardType="phone-pad"
            onChange={setPhone}
            autoCapitalize="none"
            hint="Indian 10-digit numbers automatically prefix +91"
            icon="phone"
          />

          <View style={{ position: 'relative' }}>
            <Input
              label="Password"
              placeholder="Your secure password"
              value={password}
              onChange={setPassword}
              secure={!showPassword}
              autoCapitalize="none"
              icon="lock"
            />
            {password.length > 0 ? (
              <Pressable
                onPress={() => setShowPassword(!showPassword)}
                style={styles.showPasswordBtn}
                accessibilityRole="button"
                accessibilityLabel={showPassword ? 'Hide password' : 'Show password'}
              >
                <Text style={styles.showPasswordText}>{showPassword ? 'Hide' : 'Show'}</Text>
              </Pressable>
            ) : null}
          </View>

          <InlineError message={error ?? state.error} />

          <Action
            label="Sign in"
            busy={busy || state.busy}
            onPress={() => void submit()}
            icon="check"
            style={{ marginTop: space.sm }}
          />

          <View style={styles.dividerRow}>
            <View style={styles.dividerLine} />
            <Text style={styles.dividerText}>or</Text>
            <View style={styles.dividerLine} />
          </View>

          <Action
            label="Forgot password?"
            onPress={() => router.push('/(auth)/recovery')}
            secondary
            compact
          />

          <View style={{ marginTop: space.md }}>
            <Action
              label="Check server connection"
              onPress={() => void verifyConnection()}
              busy={checking}
              secondary
              compact
              icon="refresh"
            />
          </View>

          {connectivity ? (
            <View style={{ marginTop: space.sm }}>
              <NoticeBanner
                tone={connectivity.ok ? 'teal' : 'warning'}
                message={connectivity.message}
              />
            </View>
          ) : null}
        </Panel>

        {/* Join Centre Section */}
        <View style={styles.joinSection}>
          <Text style={styles.joinNoticeText}>
            New to NaiviSense? Your centre must approve membership first.
          </Text>
          <Action
            label="Request to join a centre"
            onPress={() => router.push('/(auth)/join-centre')}
            outline
            compact
            icon="users"
          />
        </View>

        {/* Security Badge */}
        <View style={styles.securityBadge}>
          <Icon name="shield" size={14} color={color.inkMuted} />
          <Text style={styles.securityText}>
            End-to-end protected · Role-scoped clinical access
          </Text>
        </View>
      </View>
    </Screen>
  );
}

const styles = StyleSheet.create({
  loginWrapper: {
    width: '100%',
    maxWidth: 460,
    alignSelf: 'center',
    paddingVertical: space.md,
  },
  brandHeader: {
    alignItems: 'center',
    marginTop: space.lg,
    marginBottom: space.xl,
  },
  logo: {
    height: 70,
    width: 150,
  },
  brandTagline: {
    color: color.inkMuted,
    fontSize: typography.size.small,
    fontWeight: typography.weight.medium,
    marginTop: 6,
    letterSpacing: 0.3,
  },
  cardPanel: {
    padding: space.xl,
    borderRadius: round.lg,
  },
  showPasswordBtn: {
    position: 'absolute',
    right: 14,
    top: 36,
    padding: 6,
  },
  showPasswordText: {
    color: color.primary,
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
  },
  dividerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    marginVertical: space.md,
    gap: space.md,
  },
  dividerLine: {
    flex: 1,
    height: 1,
    backgroundColor: color.divider,
  },
  dividerText: {
    color: color.inkSubtle,
    fontSize: typography.size.tiny,
    textTransform: 'uppercase',
  },
  joinSection: {
    marginTop: space.lg,
    alignItems: 'center',
    gap: space.sm,
  },
  joinNoticeText: {
    color: color.inkSecondary,
    fontSize: typography.size.small,
    textAlign: 'center',
  },
  securityBadge: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 6,
    marginTop: space.xxl,
  },
  securityText: {
    color: color.inkMuted,
    fontSize: typography.size.tiny,
  },
});
