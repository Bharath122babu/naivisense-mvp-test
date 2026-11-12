import React, { useEffect, useState } from 'react';
import {
  Linking,
  Platform,
  RefreshControl,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import { useAuth } from '../../src/auth/AuthProvider';
import { data } from '../../src/data/repositories';
import { useRemote } from '../../src/hooks/useRemote';
import { asMessage } from '../../src/api/client';
import type { CentreProfile } from '../../src/data/domain';
import { backendMediaUri } from '../../src/lib/media';
import { api } from '../../src/api/session';
import { locationService } from '../../src/services/LocationService';
import { pickDocument } from '../../src/lib/nativePicker';
import {
  Button,
  Card,
  EmptyState,
  FormField,
  InlineError,
  Labeled,
  LoadState,
  NoticeBanner,
  PageHeader,
  Screen,
  SectionHeader,
  Tag,
} from '../../src/components/Ui';
import { DocumentCard, MAX_DOCUMENT_UPLOAD_BYTES, redactMediaSecrets } from '../../src/components/media';
import { borders, colors, radius, space, typographyStyles } from '../../src/theme/tokens';
import { useSafeBack } from '../../src/navigation/back';

export default function CentreProfileScreen() {
  const goBack = useSafeBack();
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
  const [docBusy, setDocBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [success, setSuccess] = useState<string | null>(null);
  const [detectingLocation, setDetectingLocation] = useState(false);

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

  const handleDetectLocation = async () => {
    setDetectingLocation(true);
    setError(null);
    setSuccess(null);
    try {
      const coords = await locationService.getCurrentPosition();
      setLatitude(coords.latitude.toFixed(6));
      setLongitude(coords.longitude.toFixed(6));
      setSuccess(
        `GPS coordinates detected (${coords.latitude.toFixed(4)}, ${coords.longitude.toFixed(4)}). Save profile to apply.`
      );
    } catch (err) {
      setError(`Location error: ${asMessage(err)}. Enter coordinates manually.`);
    } finally {
      setDetectingLocation(false);
    }
  };

  const handleUploadRegistrationDoc = async () => {
    if (!isCenterHead || docBusy) return;
    setError(null);
    setSuccess(null);
    try {
      const picked = await pickDocument({
        allowedMimeTypes: ['application/pdf', 'image/jpeg', 'image/png'],
        maxSizeBytes: MAX_DOCUMENT_UPLOAD_BYTES,
      });
      if (!picked) return;
      setDocBusy(true);
      const form = new FormData();
      if (Platform.OS === 'web' && typeof fetch !== 'undefined') {
        const res = await fetch(picked.uri);
        const blob = await res.blob();
        form.append('file', blob, picked.name);
      } else {
        form.append('file', {
          uri: picked.uri,
          name: picked.name,
          type: picked.mimeType,
        } as unknown as Blob);
      }
      await data.centre.uploadDoc(form);
      await profile.reload();
      setSuccess('Centre registration document securely uploaded and verified.');
    } catch (e) {
      setError(redactMediaSecrets(asMessage(e)));
    } finally {
      setDocBusy(false);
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

    const parsedRadius = parseInt(geofenceM.trim(), 10);
    if (Number.isNaN(parsedRadius) || parsedRadius < 100 || parsedRadius > 5000) {
      setError('Check-in geofence radius must be between 100 and 5000 metres.');
      return;
    }

    setBusy(true);
    setError(null);
    setSuccess(null);

    const payload: Record<string, unknown> = {
      center_name: trimmedName,
      timezone: trimmedTz,
      geofence_m: parsedRadius,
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
      setSuccess('Centre configuration, geolocation, and operational profile saved.');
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
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <PageHeader
        eyebrow="Administrative Profile"
        title="Centre Operations"
        subtitle="Facility Identity, Geofence & Governance"
        onBack={goBack}
      />

      <LoadState loading={profile.loading} error={profile.error} retry={() => void profile.reload()}>
        {profile.data ? (
          <>
            <Card variant="clinical">
              <View style={localStyles.heroHeader}>
                <View style={localStyles.heroTitleCol}>
                  <Text style={localStyles.centreTitle}>
                    {profile.data.center_name || 'Healthcare Facility'}
                  </Text>
                  <Text style={localStyles.centreCode}>
                    Centre Unique Code: {profile.data.centre_code || '—'}
                  </Text>
                </View>
                <Tag tone={isActive ? 'teal' : 'amber'} size="compact">
                  {String(profile.data.status || 'Active').toUpperCase()}
                </Tag>
              </View>

              {profile.data.status_reason ? (
                <Text style={localStyles.statusReason}>{profile.data.status_reason}</Text>
              ) : null}

              <View style={localStyles.summaryGrid}>
                <Labeled label="Operating City" value={profile.data.city || 'Not configured'} icon="home" />
                <Labeled label="Facility Timezone" value={profile.data.timezone || 'Asia/Kolkata'} icon="clock" />
                <Labeled label="Attendance Radius" value={`${profile.data.geofence_m ?? 500} metres`} icon="shield" />
              </View>
            </Card>

            <Card variant="standard">
              <SectionHeader title="Facility Identity" />

              <FormField
                label="Centre Name"
                value={centerName}
                onChange={setCenterName}
                placeholder="e.g. Hope Child Therapy Centre"
                helperText="Between 2 and 160 characters"
                disabled={!isCenterHead || busy}
                required
              />

              <FormField
                label="Registration / License Number"
                value={registrationNumber}
                onChange={setRegistrationNumber}
                placeholder="e.g. REG-KA-2024-8842"
                disabled={!isCenterHead || busy}
              />

              <SectionHeader title="Contact Information" />

              <FormField
                label="Facility Address"
                value={address}
                onChange={setAddress}
                placeholder="Street address, building, floor"
                disabled={!isCenterHead || busy}
              />

              <FormField
                label="City"
                value={city}
                onChange={setCity}
                placeholder="e.g. Bengaluru"
                disabled={!isCenterHead || busy}
              />

              <FormField
                label="Primary Contact Phone"
                value={contactPhone}
                onChange={setContactPhone}
                placeholder="+919876543210 or 10-digit number"
                type="phone"
                disabled={!isCenterHead || busy}
              />

              <FormField
                label="Administrative Email"
                value={contactEmail}
                onChange={setContactEmail}
                placeholder="admin@centre.org"
                type="email"
                disabled={!isCenterHead || busy}
              />

              <SectionHeader title="Timezone & Attendance Geofence" />

              <FormField
                label="Operational Timezone"
                value={timezone}
                onChange={setTimezone}
                placeholder="e.g. Asia/Kolkata"
                helperText="Authoritative timezone for all appointments and attendance"
                disabled={!isCenterHead || busy}
                required
              />

              <View style={localStyles.coordRow}>
                <View style={localStyles.coordCol}>
                  <FormField
                    label="Latitude"
                    value={latitude}
                    onChange={setLatitude}
                    placeholder="e.g. 12.9716"
                    type="number"
                    disabled={!isCenterHead || busy}
                  />
                </View>
                <View style={localStyles.coordCol}>
                  <FormField
                    label="Longitude"
                    value={longitude}
                    onChange={setLongitude}
                    placeholder="e.g. 77.5946"
                    type="number"
                    disabled={!isCenterHead || busy}
                  />
                </View>
              </View>

              {isCenterHead ? (
                <Button
                  label="Detect Current GPS Coordinates"
                  variant="secondary"
                  size="small"
                  leadingIcon="refresh"
                  fullWidth={false}
                  loading={detectingLocation}
                  onPress={() => void handleDetectLocation()}
                />
              ) : null}

              <FormField
                label="Attendance Check-in Radius (Metres)"
                value={geofenceM}
                onChange={setGeofenceM}
                placeholder="500"
                type="number"
                helperText="Allowed distance from centre coordinates for valid attendance (100–5000 m)"
                disabled={!isCenterHead || busy}
                required
              />

              <SectionHeader title="Registration Proof Document" />
              <DocumentCard
                title="Centre Registration Proof"
                subtitle="PDF or scanned registration certificate (max 10 MB)"
                icon="shield"
                status={signedDocUrl ? 'verified' : 'missing'}
                statusLabel={signedDocUrl ? 'On Record' : 'Missing'}
                uploadLabel={signedDocUrl ? 'Replace Registration Proof' : 'Upload Registration Proof'}
                busy={docBusy}
                readOnly={!isCenterHead}
                onView={docMediaUri ? () => void Linking.openURL(docMediaUri) : undefined}
                onUpload={() => void handleUploadRegistrationDoc()}
              />

              {success ? <NoticeBanner tone="teal" title="Saved" message={success} /> : null}
              <InlineError message={error} />

              {isCenterHead ? (
                <Button
                  label="Save Centre Profile"
                  variant="primary"
                  leadingIcon="check"
                  loading={busy}
                  onPress={() => void handleSave()}
                />
              ) : (
                <NoticeBanner
                  tone="warning"
                  title="Read Only"
                  message="Only the designated Centre Head may modify facility coordinates and operational parameters."
                />
              )}
            </Card>
          </>
        ) : (
          <EmptyState title="Centre Information Unavailable" icon="home" />
        )}
      </LoadState>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  heroHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    gap: space.sm,
  },
  heroTitleCol: {
    flex: 1,
    minWidth: 0,
  },
  centreTitle: {
    ...typographyStyles.sectionTitle,
    color: colors.textPrimary,
  },
  centreCode: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    marginTop: 2,
  },
  statusReason: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    fontStyle: 'italic',
    marginTop: space.xs,
  },
  summaryGrid: {
    backgroundColor: colors.surfaceMuted,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    padding: space.sm,
    gap: space.xs,
    marginTop: space.sm,
  },
  coordRow: {
    flexDirection: 'row',
    gap: space.sm,
  },
  coordCol: {
    flex: 1,
  },
});
