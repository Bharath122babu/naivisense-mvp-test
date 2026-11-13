import React, { useState } from 'react';
import { useRouter } from 'expo-router';
import {
  Animated,
  Image,
  KeyboardAvoidingView,
  Platform,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  useWindowDimensions,
  View,
} from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { useAuth } from '../../src/auth/AuthProvider';
import {
  Button,
  Card,
  Divider,
  FormField,
  InlineError,
  NoticeBanner,
} from '../../src/components/Ui';
import { Icon } from '../../src/components/Icons';
import {
  borders,
  colors,
  layout,
  radius,
  shadow,
  space,
  typographyStyles,
} from '../../src/theme/tokens';
import { useScreenEntrance } from '../../src/motion/hooks';
import { asMessage } from '../../src/api/client';
import { api } from '../../src/api/session';
import { checkBackendReady } from '../../src/api/connectivity';

function phoneNumber(raw: string): string {
  const trimmed = raw.trim().replace(/[\s()-]/g, '');
  return /^\d{10}$/.test(trimmed) ? '+91' + trimmed : trimmed;
}

export default function Login() {
  const router = useRouter();
  const { width } = useWindowDimensions();
  const { login, state } = useAuth();
  const { animatedStyle } = useScreenEntrance(true);

  const [phone, setPhone] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [connectivity, setConnectivity] = useState<{ ok: boolean; message: string } | null>(null);
  const [checking, setChecking] = useState(false);
  const [showConnectivity, setShowConnectivity] = useState(false);

  // Responsive breakpoints
  const isSmallMobile = width < 360;
  const isDesktop = width >= 960;
  const isTablet = width >= 768 && width < 960;

  const verifyConnection = async () => {
    setChecking(true);
    setConnectivity(null);
    try {
      await checkBackendReady(api.baseUrl);
      setConnectivity({ ok: true, message: 'Connected to NaiviSense clinical server (ready).' });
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
    <SafeAreaView style={styles.safeArea} edges={['top', 'left', 'right', 'bottom']}>
      <KeyboardAvoidingView
        style={styles.keyboardContainer}
        behavior={Platform.OS === 'ios' ? 'padding' : undefined}
      >
        <ScrollView
          contentContainerStyle={[
            styles.scrollContent,
            isSmallMobile && styles.scrollContentSmall,
            isDesktop && styles.scrollContentDesktop,
          ]}
          keyboardShouldPersistTaps="handled"
          showsVerticalScrollIndicator={false}
        >
          <Animated.View
            style={[
              styles.mainContainer,
              isDesktop && styles.mainContainerDesktop,
              animatedStyle,
            ]}
          >
            {/* Desktop Brand Showcase Column */}
            {isDesktop ? (
              <View style={styles.heroColumn}>
                <View style={styles.heroHeader}>
                  <View style={styles.heroLogoWrapper}>
                    <Image
                      source={require('../../assets/brand/naivisense-logo.png')}
                      style={styles.heroLogo}
                      resizeMode="contain"
                      accessibilityLabel="NaiviSense logo"
                    />
                  </View>
                  <View style={styles.heroTitleGroup}>
                    <Text style={styles.heroBrandName}>NaiviSense</Text>
                    <Text style={styles.heroTagline}>Care, connected.</Text>
                  </View>
                </View>

                <View style={styles.heroBody}>
                  <Text style={styles.heroHeading}>
                    Integrated Pediatric Clinical Platform
                  </Text>
                  <Text style={styles.heroSubheading}>
                    Unifying multidisciplinary therapy, longitudinal assessments, and caregiver collaboration.
                  </Text>

                  <View style={styles.pillarList}>
                    <View style={styles.pillarItem}>
                      <View style={styles.pillarIconWrap}>
                        <Icon name="users" size={18} color={colors.accentLight} />
                      </View>
                      <View style={styles.pillarTextGroup}>
                        <Text style={styles.pillarTitle}>Multidisciplinary Care</Text>
                        <Text style={styles.pillarDesc}>
                          Seamless synchronization between Speech, OT, PT, Behavioral, and Nutrition therapists.
                        </Text>
                      </View>
                    </View>

                    <View style={styles.pillarItem}>
                      <View style={styles.pillarIconWrap}>
                        <Icon name="activity" size={18} color={colors.accentLight} />
                      </View>
                      <View style={styles.pillarTextGroup}>
                        <Text style={styles.pillarTitle}>Clinical Intelligence</Text>
                        <Text style={styles.pillarDesc}>
                          15-domain developmental assessments, milestone telemetry, and automated progress charting.
                        </Text>
                      </View>
                    </View>

                    <View style={styles.pillarItem}>
                      <View style={styles.pillarIconWrap}>
                        <Icon name="shield" size={18} color={colors.accentLight} />
                      </View>
                      <View style={styles.pillarTextGroup}>
                        <Text style={styles.pillarTitle}>Compliance & Privacy</Text>
                        <Text style={styles.pillarDesc}>
                          Role-scoped access control, field-level encryption, and full DPDP & HIPAA data governance.
                        </Text>
                      </View>
                    </View>
                  </View>
                </View>

                <View style={styles.heroFooter}>
                  <View style={styles.statusPulseDot} />
                  <Text style={styles.heroFooterText}>
                    Active Clinic Network · High Availability
                  </Text>
                </View>
              </View>
            ) : null}

            {/* Sign In Credentials Card */}
            <View
              style={[
                styles.authCardColumn,
                isSmallMobile && styles.authCardColumnSmall,
                isTablet && styles.authCardColumnTablet,
                isDesktop && styles.authCardColumnDesktop,
              ]}
            >
              {/* Mobile/Tablet Brand Header */}
              {!isDesktop ? (
                <View style={[styles.mobileBrandHeader, isSmallMobile && styles.mobileBrandHeaderSmall]}>
                  <View style={[styles.mobileLogoBox, isSmallMobile && styles.mobileLogoBoxSmall]}>
                    <Image
                      source={require('../../assets/brand/naivisense-logo.png')}
                      style={[styles.mobileLogo, isSmallMobile && styles.mobileLogoSmall]}
                      resizeMode="contain"
                      accessibilityLabel="NaiviSense logo"
                    />
                  </View>
                  <Text style={styles.mobileBrandName}>NaiviSense</Text>
                  <Text style={styles.mobileTagline}>Care, connected.</Text>
                </View>
              ) : null}

              {/* Form Surface */}
              <Card
                style={[
                  styles.formCard,
                  isSmallMobile && styles.formCardSmall,
                  isDesktop && styles.formCardDesktop,
                ]}
                padding={isSmallMobile ? 'compact' : 'default'}
              >
                {/* Header inside Card */}
                <View style={styles.formHeader}>
                  <View style={styles.headerBadge}>
                    <Icon name="shield" size={12} color={colors.accent} />
                    <Text style={styles.headerBadgeText}>Clinical Sign In</Text>
                  </View>
                  <Text style={[styles.formTitle, isSmallMobile && styles.formTitleSmall]}>
                    Welcome back
                  </Text>
                  <Text style={styles.formSubtitle}>
                    Sign in to your care portal or clinic workspace.
                  </Text>
                </View>

                {/* Form Fields */}
                <View style={styles.fieldsContainer}>
                  <FormField
                    label="Mobile number"
                    placeholder="10-digit number (e.g. 9876543210)"
                    value={phone}
                    keyboardType="phone-pad"
                    onChangeText={(val) => {
                      setPhone(val);
                      if (error) setError(null);
                    }}
                    autoCapitalize="none"
                    autoCorrect={false}
                    hint="Indian 10-digit numbers automatically prefix +91"
                    icon="phone"
                    required
                    accessibilityLabel="Mobile number input"
                  />

                  <View style={styles.passwordFieldWrapper}>
                    <FormField
                      label="Password"
                      placeholder="Your secure password"
                      value={password}
                      onChangeText={(val) => {
                        setPassword(val);
                        if (error) setError(null);
                      }}
                      type="password"
                      autoCapitalize="none"
                      autoCorrect={false}
                      icon="lock"
                      showPasswordToggle
                      required
                      returnKeyType="go"
                      onSubmitEditing={() => void submit()}
                      accessibilityLabel="Password input"
                    />
                  </View>

                  {/* Forgot Password Row */}
                  <View style={styles.forgotPasswordRow}>
                    <Pressable
                      onPress={() => router.push('/(auth)/recovery')}
                      accessibilityRole="button"
                      accessibilityLabel="Forgot password link"
                      hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }}
                      style={styles.forgotPasswordPressable}
                    >
                      <Text style={styles.forgotPasswordText}>Forgot password?</Text>
                    </Pressable>
                  </View>

                  {/* Error Feedback */}
                  {(error || state.error) ? (
                    <View style={styles.errorBox}>
                      <InlineError message={error ?? state.error} />
                    </View>
                  ) : null}

                  {/* Submit Action */}
                  <Button
                    label={busy || state.busy ? 'Signing in...' : 'Sign in'}
                    loading={busy || state.busy}
                    disabled={busy || state.busy}
                    onPress={() => void submit()}
                    leadingIcon="check"
                    size={isSmallMobile ? 'medium' : 'large'}
                    style={styles.signInButton}
                  />

                  {/* Divider */}
                  <View style={styles.dividerRow}>
                    <Divider style={styles.dividerFlex} />
                    <Text style={styles.dividerLabel}>Need access?</Text>
                    <Divider style={styles.dividerFlex} />
                  </View>

                  {/* Join Centre Section */}
                  <View style={styles.joinContainer}>
                    <Text style={styles.joinNoticeText}>
                      New caregiver or clinician? Your centre must approve access first.
                    </Text>
                    <Button
                      label="Request to join a centre"
                      onPress={() => router.push('/(auth)/join-centre')}
                      variant="outline"
                      size="small"
                      leadingIcon="users"
                    />
                  </View>

                  {/* Diagnostics & Connectivity Toggle */}
                  <View style={styles.diagnosticsContainer}>
                    <Pressable
                      onPress={() => {
                        const next = !showConnectivity;
                        setShowConnectivity(next);
                        if (next && !connectivity) {
                          void verifyConnection();
                        }
                      }}
                      accessibilityRole="button"
                      accessibilityLabel="Toggle server connectivity diagnostic"
                      hitSlop={{ top: 6, bottom: 6, left: 8, right: 8 }}
                      style={styles.diagnosticsToggle}
                    >
                      <Icon
                        name={checking ? 'refresh' : 'activity'}
                        size={14}
                        color={colors.textSecondary}
                      />
                      <Text style={styles.diagnosticsToggleText}>
                        {checking
                          ? 'Checking server...'
                          : connectivity?.ok
                            ? 'Server connected'
                            : 'Check server connection'}
                      </Text>
                      <Icon
                        name={showConnectivity ? 'chevron-up' : 'chevron-down'}
                        size={12}
                        color={colors.textSecondary}
                      />
                    </Pressable>

                    {showConnectivity ? (
                      <View style={styles.diagnosticsPanel}>
                        {connectivity ? (
                          <NoticeBanner
                            tone={connectivity.ok ? 'teal' : 'warning'}
                            message={connectivity.message}
                          />
                        ) : null}
                        <Button
                          label="Recheck connection"
                          onPress={() => void verifyConnection()}
                          loading={checking}
                          variant="ghost"
                          size="small"
                          leadingIcon="refresh"
                          style={styles.recheckButton}
                        />
                      </View>
                    ) : null}
                  </View>
                </View>
              </Card>

              {/* Security & Compliance Footer */}
              <View style={styles.securityFooter}>
                <Icon name="shield" size={13} color={colors.textSecondary} />
                <Text style={styles.securityFooterText}>
                  End-to-end encrypted · Role-scoped clinical access
                </Text>
              </View>
            </View>
          </Animated.View>
        </ScrollView>
      </KeyboardAvoidingView>
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  safeArea: {
    flex: 1,
    backgroundColor: colors.background,
  },
  keyboardContainer: {
    flex: 1,
  },
  scrollContent: {
    flexGrow: 1,
    justifyContent: 'center',
    alignItems: 'center',
    paddingHorizontal: space.lg,
    paddingVertical: space.xl,
  },
  scrollContentSmall: {
    paddingHorizontal: space.md,
    paddingVertical: space.md,
  },
  scrollContentDesktop: {
    paddingVertical: space.xxxl,
  },
  mainContainer: {
    width: '100%',
    maxWidth: 480,
    alignItems: 'center',
  },
  mainContainerDesktop: {
    maxWidth: 960,
    flexDirection: 'row',
    alignItems: 'stretch',
    backgroundColor: colors.surface,
    borderRadius: radius.card,
    borderWidth: borders.thin,
    borderColor: colors.border,
    ...shadow.lg,
    overflow: 'hidden',
  },

  /* Desktop Hero Column */
  heroColumn: {
    flex: 1,
    backgroundColor: colors.primary,
    padding: space.xxxl,
    justifyContent: 'space-between',
  },
  heroHeader: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
  },
  heroLogoWrapper: {
    width: 48,
    height: 48,
    borderRadius: radius.md,
    backgroundColor: colors.surface,
    padding: 6,
    justifyContent: 'center',
    alignItems: 'center',
  },
  heroLogo: {
    width: '100%',
    height: '100%',
  },
  heroTitleGroup: {
    justifyContent: 'center',
  },
  heroBrandName: {
    fontFamily: typographyStyles.pageTitle.fontFamily,
    fontSize: 20,
    lineHeight: 24,
    fontWeight: '700',
    color: colors.primaryForeground,
    letterSpacing: -0.3,
  },
  heroTagline: {
    fontFamily: typographyStyles.caption.fontFamily,
    fontSize: 12,
    lineHeight: 16,
    color: colors.primaryPale,
    letterSpacing: 0.2,
  },
  heroBody: {
    marginVertical: space.xxl,
    gap: space.lg,
  },
  heroHeading: {
    fontFamily: typographyStyles.pageTitle.fontFamily,
    fontSize: 24,
    lineHeight: 30,
    fontWeight: '700',
    color: colors.primaryForeground,
    letterSpacing: -0.4,
  },
  heroSubheading: {
    fontFamily: typographyStyles.body.fontFamily,
    fontSize: 14,
    lineHeight: 21,
    color: colors.primaryPale,
  },
  pillarList: {
    marginTop: space.sm,
    gap: space.lg,
  },
  pillarItem: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: space.md,
  },
  pillarIconWrap: {
    width: 32,
    height: 32,
    borderRadius: radius.sm,
    backgroundColor: colors.primaryLight,
    justifyContent: 'center',
    alignItems: 'center',
    marginTop: 2,
  },
  pillarTextGroup: {
    flex: 1,
  },
  pillarTitle: {
    fontFamily: typographyStyles.cardTitle.fontFamily,
    fontSize: 14,
    lineHeight: 18,
    fontWeight: '600',
    color: colors.primaryForeground,
  },
  pillarDesc: {
    fontFamily: typographyStyles.caption.fontFamily,
    fontSize: 12,
    lineHeight: 17,
    color: colors.primaryPale,
    marginTop: 2,
  },
  heroFooter: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingTop: space.lg,
    borderTopWidth: borders.thin,
    borderTopColor: colors.primaryLight,
  },
  statusPulseDot: {
    width: 8,
    height: 8,
    borderRadius: radius.full,
    backgroundColor: colors.accentLight,
  },
  heroFooterText: {
    fontFamily: typographyStyles.caption.fontFamily,
    fontSize: 12,
    lineHeight: 16,
    color: colors.primaryPale,
  },

  /* Auth Card Column */
  authCardColumn: {
    width: '100%',
    maxWidth: 480,
    alignItems: 'center',
  },
  authCardColumnSmall: {
    maxWidth: '100%',
  },
  authCardColumnTablet: {
    maxWidth: 500,
  },
  authCardColumnDesktop: {
    flex: 1.15,
    maxWidth: 'none',
    justifyContent: 'center',
    padding: space.xxxl,
    backgroundColor: colors.surface,
  },

  /* Mobile Brand Header */
  mobileBrandHeader: {
    alignItems: 'center',
    marginBottom: space.lg,
  },
  mobileBrandHeaderSmall: {
    marginBottom: space.md,
  },
  mobileLogoBox: {
    width: 64,
    height: 64,
    borderRadius: radius.lg,
    backgroundColor: colors.surface,
    padding: 8,
    justifyContent: 'center',
    alignItems: 'center',
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    ...shadow.sm,
    marginBottom: space.sm,
  },
  mobileLogoBoxSmall: {
    width: 52,
    height: 52,
    padding: 6,
    marginBottom: space.xs,
  },
  mobileLogo: {
    width: '100%',
    height: '100%',
  },
  mobileLogoSmall: {
    width: '100%',
    height: '100%',
  },
  mobileBrandName: {
    fontFamily: typographyStyles.pageTitle.fontFamily,
    fontSize: 22,
    lineHeight: 28,
    fontWeight: '700',
    color: colors.primary,
    letterSpacing: -0.3,
  },
  mobileTagline: {
    fontFamily: typographyStyles.caption.fontFamily,
    fontSize: 13,
    lineHeight: 18,
    color: colors.textSecondary,
    marginTop: 2,
    letterSpacing: 0.2,
  },

  /* Form Card Surface */
  formCard: {
    width: '100%',
    borderRadius: radius.card,
    borderWidth: borders.thin,
    borderColor: colors.border,
    backgroundColor: colors.surface,
    ...shadow.md,
  },
  formCardSmall: {
    borderRadius: radius.md,
    ...shadow.sm,
  },
  formCardDesktop: {
    borderWidth: 0,
    borderRadius: 0,
    backgroundColor: 'transparent',
    ...shadow.none,
  },

  /* Header inside Card */
  formHeader: {
    marginBottom: space.lg,
  },
  headerBadge: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
    alignSelf: 'flex-start',
    backgroundColor: colors.surfaceSoftTeal,
    paddingHorizontal: space.sm,
    paddingVertical: 3,
    borderRadius: radius.chip,
    borderWidth: borders.hairline,
    borderColor: colors.accentBorder,
    marginBottom: space.xs,
  },
  headerBadgeText: {
    fontFamily: typographyStyles.caption.fontFamily,
    fontSize: 11,
    lineHeight: 15,
    fontWeight: '600',
    color: colors.accent,
    textTransform: 'uppercase',
    letterSpacing: 0.3,
  },
  formTitle: {
    ...typographyStyles.pageTitle,
    color: colors.textPrimary,
  },
  formTitleSmall: {
    fontSize: 20,
    lineHeight: 26,
  },
  formSubtitle: {
    ...typographyStyles.bodySecondary,
    color: colors.textSecondary,
    marginTop: 4,
  },

  /* Fields Container */
  fieldsContainer: {
    gap: space.md,
  },
  passwordFieldWrapper: {
    marginTop: space.xs,
  },
  forgotPasswordRow: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    marginTop: -space.xs,
    marginBottom: space.xs,
  },
  forgotPasswordPressable: {
    paddingVertical: 4,
  },
  forgotPasswordText: {
    fontFamily: typographyStyles.caption.fontFamily,
    fontSize: 13,
    lineHeight: 18,
    fontWeight: '600',
    color: colors.accent,
  },

  errorBox: {
    marginTop: space.xs,
  },
  signInButton: {
    marginTop: space.sm,
  },

  /* Divider */
  dividerRow: {
    flexDirection: 'row',
    alignItems: 'center',
    marginVertical: space.sm,
    gap: space.md,
  },
  dividerFlex: {
    flex: 1,
  },
  dividerLabel: {
    fontFamily: typographyStyles.caption.fontFamily,
    fontSize: 12,
    lineHeight: 16,
    color: colors.textSecondary,
    textTransform: 'uppercase',
    letterSpacing: 0.4,
  },

  /* Join Centre */
  joinContainer: {
    alignItems: 'center',
    gap: space.sm,
    backgroundColor: colors.backgroundSubtle,
    borderRadius: radius.md,
    padding: space.md,
    borderWidth: borders.hairline,
    borderColor: colors.borderSubtle,
  },
  joinNoticeText: {
    fontFamily: typographyStyles.caption.fontFamily,
    fontSize: 12,
    lineHeight: 17,
    color: colors.textSecondary,
    textAlign: 'center',
  },

  /* Diagnostics */
  diagnosticsContainer: {
    marginTop: space.xs,
    alignItems: 'center',
  },
  diagnosticsToggle: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
    paddingVertical: space.xs,
    paddingHorizontal: space.sm,
  },
  diagnosticsToggleText: {
    fontFamily: typographyStyles.caption.fontFamily,
    fontSize: 12,
    lineHeight: 16,
    color: colors.textSecondary,
  },
  diagnosticsPanel: {
    width: '100%',
    marginTop: space.sm,
    gap: space.sm,
  },
  recheckButton: {
    alignSelf: 'center',
  },

  /* Security Footer */
  securityFooter: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 6,
    marginTop: space.xl,
    paddingHorizontal: space.md,
  },
  securityFooterText: {
    fontFamily: typographyStyles.caption.fontFamily,
    fontSize: 12,
    lineHeight: 16,
    color: colors.textSecondary,
    textAlign: 'center',
  },
});
