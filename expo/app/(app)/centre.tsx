import React, { useEffect, useState } from 'react';
import {
  Alert,
  Linking,
  Platform,
  Pressable,
  RefreshControl,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { data } from '../../src/data/repositories';
import { useRemote } from '../../src/hooks/useRemote';
import { asMessage } from '../../src/api/client';
import type { CentreProfile } from '../../src/data/domain';
import { backendMediaUri } from '../../src/lib/media';
import { api } from '../../src/api/session';
import {
  Action,
  AppHeader,
  Empty,
  Heading,
  InlineError,
  Input,
  Labeled,
  LoadState,
  NoticeBanner,
  Panel,
  Screen,
  SectionHeading,
  Tag,
} from '../../src/components/Ui';
import { Icon } from '../../src/components/Icons';
import { color, round, shadow, space, typography } from '../../src/theme/tokens';

export default function CentreProfileScreen() {
  const router = useRouter();
  const { state } = useAuth();
  const role = state.user?.role;
  const isCenterHead = role === 'center_head';

  const profile = useRemote<CentreProfile>(() => data.centre.profile(), []);

  // Form State
  const [centerName, setCenterName] = useState('');
  const [registrationNumber, setRegistrationNumber] = useState('');
  const [address, setAddress] = useState('');
  const [city, setCity] = useState('');
  const [contactPhone, setContactPhone] = useState('');
  const [contactEmail, setContactEmail] = useState('');
  const [timezone, setTimezone] = useState('Asia/Kolkata');
  const [latitude, setLatitude] = useState('');
  const [longitude, setLongitude] = useState('');
  const [geofenceM, setGeofenceM] = useState('500');

  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [success, setSuccess] = useState<string | null>(null);
  const [detectingLocation, setDetectingLocation] = useState(false);

  // Sync profile data into form state
  useEffect(() => {
    if (profile.data) {
      const p = profile.data;
      setCenterName(p.center_name || '');
      setRegistrationNumber(p.registration_number || '');
      setAddress(p.address || '');
      setCity(p.city || '');
      setContactPhone(p.contact_phone || '');
      setContactEmail(p.contact_email || '');
      setTimezone(p.timezone || 'Asia/Kolkata');
      setLatitude(p.latitude !== null && p.latitude !== undefined ? String(p.latitude) : '');
      setLongitude(p.longitude !== null && p.longitude !== undefined ? String(p.longitude) : '');
      setGeofenceM(p.geofence_m !== null && p.geofence_m !== undefined ? String(p.geofence_m) : '500');
    }
  }, [profile.data]);

  // Geolocation detection handler
  const handleDetectLocation = () => {
    if (typeof navigator !== 'undefined' && navigator.geolocation) {
      setDetectingLocation(true);
      setError(null);
      navigator.geolocation.getCurrentPosition(
        (pos) => {
          setLatitude(pos.coords.latitude.toFixed(6));
          setLongitude(pos.coords.longitude.toFixed(6));
          setDetectingLocation(false);
          Alert.alert('Location Detected', `Coordinates set to ${pos.coords.latitude.toFixed(4)}, ${pos.coords.longitude.toFixed(4)}.`);
        },
        (err) => {
          setDetectingLocation(false);
          setError(`Location error: ${err.message}. Enter coordinates manually.`);
        },
        { enableHighAccuracy: true, timeout: 15000, maximumAge: 10000 }
      );
    } else {
      Alert.alert('Geolocation Unavailable', 'Location services are not available in this environment. Please enter latitude and longitude manually.');
    }
  };

  const handleSave = async () => {
    const trimmedName = centerName.trim();
    if (trimmedName.length < 2 || trimmedName.length > 160) {
      setError('Centre name must be between 2 and 160 characters.');
      return;
    }

    const trimmedTz = timezone.trim();
    if (!trimmedTz) {
      setError('Operational timezone cannot be empty (e.g. Asia/Kolkata).');
      return;
    }

    const trimmedLat = latitude.trim();
    const trimmedLng = longitude.trim();
    if ((trimmedLat && !trimmedLng) || (!trimmedLat && trimmedLng)) {
      setError('Latitude and longitude must be supplied together, or both left empty.');
      return;
    }

    let parsedLat: number | null = null;
    let parsedLng: number | null = null;
    if (trimmedLat && trimmedLng) {
      parsedLat = parseFloat(trimmedLat);
      parsedLng = parseFloat(trimmedLng);
      if (Number.isNaN(parsedLat) || parsedLat < -90 || parsedLat > 90) {
        setError('Latitude must be a valid number between -90 and 90.');
        return;
      }
      if (Number.isNaN(parsedLng) || parsedLng < -180 || parsedLng > 180) {
        setError('Longitude must be a valid number between -180 and 180.');
        return;
      }
    }

    const radius = parseInt(geofenceM.trim(), 10);
    if (Number.isNaN(radius) || radius < 100 || radius > 5000) {
      setError('Check-in geofence radius must be between 100 and 5000 metres.');
      return;
    }

    setBusy(true);
    setError(null);
    setSuccess(null);

    const payload: Record<string, unknown> = {
      center_name: trimmedName,
      timezone: trimmedTz,
      geofence_m: radius,
      address: address.trim() || null,
      city: city.trim() || null,
      contact_phone: contactPhone.trim() || null,
      contact_email: contactEmail.trim() || null,
      registration_number: registrationNumber.trim() || null,
      latitude: parsedLat,
      longitude: parsedLng,
    };

    try {
      await data.centre.update(payload);
      await profile.reload();
      setSuccess('Centre configuration and operational profile saved successfully.');
      Alert.alert('Profile Saved', 'Centre operations and geolocation settings have been updated.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const isActive = profile.data?.status === 'active';
  const signedDocUrl = profile.data?.registration_doc_url_signed || profile.data?.registration_doc_url;
  const docMediaUri = signedDocUrl ? backendMediaUri(api.baseUrl, signedDocUrl) : null;

  return (
    <Screen
      refreshControl={
        <RefreshControl
          refreshing={profile.loading}
          onRefresh={() => void profile.reload()}
          tintColor={color.primary}
        />
      }
    >
      <AppHeader
        title="Centre Operations"
        subtitle="Facility Identity, Geofence & Governance"
        onBack={() => router.back()}
      />

      <Heading
        eyebrow="Administrative Profile"
        title="Centre Operations & Profile"
        description="Comprehensive facility credentials, geographic boundaries for clinical attendance check-in, and contact identity."
      />

      <LoadState loading={profile.loading} error={profile.error} retry={() => void profile.reload()}>
        {profile.data ? (
          <>
            {/* Status & Identification Banner */}
            <Panel style={styles.heroPanel}>
              <View style={styles.heroHeader}>
                <View style={{ flex: 1 }}>
                  <Text style={styles.centreTitle}>
                    {profile.data.center_name || 'Healthcare Facility'}
                  </Text>
                  <Text style={styles.centreCode}>
                    Centre Unique Code: {profile.data.centre_code || '—'}
                  </Text>
                </View>
                <Tag tone={isActive ? 'teal' : 'amber'}>
                  {String(profile.data.status || 'Active').toUpperCase()}
                </Tag>
              </View>

              {profile.data.status_reason ? (
                <Text style={styles.statusReason}>{profile.data.status_reason}</Text>
              ) : null}

              <View style={styles.summaryGrid}>
                <Labeled label="Operating City" value={profile.data.city || 'Not configured'} icon="home" />
                <Labeled label="Facility Timezone" value={profile.data.timezone || 'Asia/Kolkata'} icon="clock" />
                <Labeled label="Attendance Radius" value={`${profile.data.geofence_m ?? 500} metres`} icon="shield" />
              </View>
            </Panel>

            {/* Profile Management Form */}
            <Panel style={styles.formPanel}>
              <SectionHeading>Facility Identity</SectionHeading>

              <Input
                label="Centre Name *"
                value={centerName}
                onChange={setCenterName}
                placeholder="e.g. Hope Child Therapy Centre"
                hint="Between 2 and 160 characters"
                editable={isCenterHead && !busy}
              />

              <Input
                label="Registration / License Number"
                value={registrationNumber}
                onChange={setRegistrationNumber}
                placeholder="e.g. REG-KA-2024-8842"
                editable={isCenterHead && !busy}
              />

              <SectionHeading>Contact Information</SectionHeading>

              <Input
                label="Facility Address"
                value={address}
                onChange={setAddress}
                placeholder="Street address, building, floor"
                editable={isCenterHead && !busy}
              />

              <Input
                label="City"
                value={city}
                onChange={setCity}
                placeholder="e.g. Bengaluru"
                editable={isCenterHead && !busy}
              />

              <Input
                label="Primary Contact Phone"
                value={contactPhone}
                onChange={setContactPhone}
                placeholder="+919876543210 or 10-digit number"
                keyboardType="phone-pad"
                editable={isCenterHead && !busy}
              />

              <Input
                label="Administrative Email"
                value={contactEmail}
                onChange={setContactEmail}
                placeholder="admin@centre.org"
                keyboardType="email-address"
                autoCapitalize="none"
                editable={isCenterHead && !busy}
              />

              <SectionHeading>Timezone & Attendance Geofence</SectionHeading>

              <Input
                label="Operational Timezone *"
                value={timezone}
                onChange={setTimezone}
                placeholder="e.g. Asia/Kolkata"
                hint="Authoritative timezone for all appointments and attendance"
                editable={isCenterHead && !busy}
              />

              <View style={styles.coordRow}>
                <View style={{ flex: 1 }}>
                  <Input
                    label="Latitude"
                    value={latitude}
                    onChange={setLatitude}
                    placeholder="e.g. 12.9716"
                    keyboardType="numeric"
                    editable={isCenterHead && !busy}
                  />
                </View>
                <View style={{ flex: 1 }}>
                  <Input
                    label="Longitude"
                    value={longitude}
                    onChange={setLongitude}
                    placeholder="e.g. 77.5946"
                    keyboardType="numeric"
                    editable={isCenterHead && !busy}
                  />
                </View>
              </View>

              {isCenterHead && (
                <Action
                  label="Detect & Use Current GPS Location"
                  icon="refresh"
                  secondary
                  compact
                  busy={detectingLocation}
                  onPress={handleDetectLocation}
                />
              )}

              <Input
                label="Attendance Check-in Radius (Metres) *"
                value={geofenceM}
                onChange={setGeofenceM}
                placeholder="500"
                keyboardType="numeric"
                hint="Allowed distance from centre coordinates for valid attendance (100–5000m)"
                editable={isCenterHead && !busy}
              />

              {/* Registration Proof Section */}
              <SectionHeading>Registration Proof Document</SectionHeading>
              {signedDocUrl ? (
                <View style={styles.docRow}>
                  <Icon name="file-text" size={18} color={color.primary} />
                  <Text style={styles.docText}>Official Registration Proof Uploaded</Text>
                  {docMediaUri ? (
                    <Action
                      label="View"
                      compact
                      secondary
                      onPress={() => void Linking.openURL(docMediaUri)}
                    />
                  ) : null}
                </View>
              ) : (
                <Text style={styles.noDocText}>No registration proof document uploaded yet.</Text>
              )}

              {success && (
                <NoticeBanner tone="teal" title="Saved" message={success} />
              )}

              <InlineError message={error} />

              {isCenterHead ? (
                <Action
                  label="Save Centre Profile"
                  icon="check"
                  busy={busy}
                  onPress={() => void handleSave()}
                  style={{ marginTop: space.sm }}
                />
              ) : (
                <NoticeBanner
                  tone="warning"
                  title="Read Only"
                  message="Only the designated Centre Head may modify facility coordinates and operational parameters."
                />
              )}
            </Panel>
          </>
        ) : (
          <Empty title="Centre Information Unavailable" />
        )}
      </LoadState>
    </Screen>
  );
}

const styles = StyleSheet.create({
  heroPanel: {
    gap: space.sm,
    marginBottom: space.sm,
  },
  heroHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  centreTitle: {
    fontSize: typography.size.titleSm,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  centreCode: {
    fontSize: typography.size.small,
    color: color.inkSubtle,
    marginTop: 2,
  },
  statusReason: {
    fontSize: typography.size.small,
    color: color.inkMuted,
    fontStyle: 'italic',
  },
  summaryGrid: {
    backgroundColor: color.bgSubtle,
    borderRadius: round.md,
    padding: space.sm,
    gap: space.xs,
    marginTop: space.xs,
  },
  formPanel: {
    gap: space.sm,
  },
  coordRow: {
    flexDirection: 'row',
    gap: space.sm,
  },
  docRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    padding: space.sm,
    backgroundColor: color.bgSubtle,
    borderRadius: round.md,
  },
  docText: {
    flex: 1,
    fontSize: typography.size.body,
    color: color.ink,
  },
  noDocText: {
    fontSize: typography.size.small,
    color: color.inkSubtle,
    fontStyle: 'italic',
    paddingVertical: space.xs,
  },
});
