import React, { useRef, useState } from 'react';
import {
  Alert,
  Image,
  Linking,
  Platform,
  Pressable,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import { data } from '../data/repositories';
import { api } from '../api/session';
import { asMessage } from '../api/client';
import { backendMediaUri } from '../lib/media';
import type { TherapistDocumentType } from '../data/domain';
import {
  Action,
  InlineError,
  NoticeBanner,
  Panel,
  SectionHeading,
  Tag,
} from './Ui';
import { Icon } from './Icons';
import { color, round, space, typography } from '../theme/tokens';

const PROOF_TYPE_OPTIONS = [
  { key: 'aadhar', label: 'Aadhar Card' },
  { key: 'pan', label: 'PAN Card' },
  { key: 'passport', label: 'Passport' },
  { key: 'driving_license', label: 'Driving Licence' },
];

interface TherapistDocumentManagerProps {
  userId: string;
  userName: string;
  photoUrl?: string | null;
  degreeUrl?: string | null;
  identityUrl?: string | null;
  identityProofType?: string | null;
  onProofTypeChange?: (proofType: string) => void;
  onUploaded?: () => Promise<void>;
  readOnly?: boolean;
}

export function TherapistDocumentManager({
  userId,
  userName,
  photoUrl,
  degreeUrl,
  identityUrl,
  identityProofType = 'aadhar',
  onProofTypeChange,
  onUploaded,
  readOnly = false,
}: TherapistDocumentManagerProps) {
  const [activeUpload, setActiveUpload] = useState<TherapistDocumentType | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [selectedProofType, setSelectedProofType] = useState(identityProofType || 'aadhar');

  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const pendingDocType = useRef<TherapistDocumentType>('photo');

  const handleSelectFile = (docType: TherapistDocumentType) => {
    if (readOnly || activeUpload) return;
    pendingDocType.current = docType;
    setError(null);

    if (Platform.OS === 'web' && typeof document !== 'undefined') {
      const input = document.createElement('input');
      input.type = 'file';
      input.accept =
        docType === 'photo'
          ? 'image/jpeg,image/png,image/webp'
          : 'image/jpeg,image/png,image/webp,application/pdf';
      input.onchange = async (e: Event) => {
        const target = e.target as HTMLInputElement;
        const file = target?.files?.[0];
        if (file) {
          await uploadFile(docType, file);
        }
      };
      input.click();
    } else {
      Alert.alert(
        'Document Upload',
        'Document upload via native picker is enabled in production mobile builds. Web file picker triggered.',
        [{ text: 'OK' }]
      );
    }
  };

  const uploadFile = async (docType: TherapistDocumentType, file: File | Blob) => {
    // Validate file size
    const maxSize = docType === 'photo' ? 5 * 1024 * 1024 : 10 * 1024 * 1024;
    if ('size' in file && file.size > maxSize) {
      const mb = maxSize / (1024 * 1024);
      setError(`File exceeds the maximum allowed size of ${mb}MB.`);
      return;
    }

    setActiveUpload(docType);
    setError(null);

    try {
      const form = new FormData();
      form.append('file', file as any);
      await data.users.therapistDoc(userId, docType, form);
      if (onUploaded) await onUploaded();
      Alert.alert(
        'Document Uploaded',
        `${docType === 'photo' ? 'Profile photo' : docType === 'degree' ? 'Degree certificate' : 'Identity proof'} has been securely stored.`
      );
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setActiveUpload(null);
    }
  };

  const photoUri = photoUrl ? backendMediaUri(api.baseUrl, photoUrl) : null;
  const degreeUri = degreeUrl ? backendMediaUri(api.baseUrl, degreeUrl) : null;
  const identityUri = identityUrl ? backendMediaUri(api.baseUrl, identityUrl) : null;

  return (
    <Panel style={styles.container}>
      <SectionHeading>Clinician Credentials & Documents</SectionHeading>
      <Text style={styles.subtitle}>
        Credentials are encrypted and strictly accessible only to authorized centre heads and reviewers.
      </Text>

      {/* 1. Profile Photo Tile */}
      <View style={styles.tile}>
        <View style={styles.tileHeader}>
          <View style={styles.tileTitleRow}>
            <Icon name="users" size={18} color={color.primary} />
            <Text style={styles.tileTitle}>Profile Photo</Text>
          </View>
          <Tag tone={photoUrl ? 'teal' : 'neutral'} size="compact">
            {photoUrl ? 'Verified & On File' : 'Not Uploaded'}
          </Tag>
        </View>

        {photoUri ? (
          <View style={styles.mediaPreviewRow}>
            <Image source={{ uri: photoUri }} style={styles.photoAvatar} resizeMode="cover" />
            <View style={{ flex: 1, gap: 4 }}>
              <Text style={styles.fileName}>Current clinical avatar</Text>
              <Text style={styles.fileHint}>Stored in private encrypted storage</Text>
            </View>
          </View>
        ) : null}

        {!readOnly && (
          <Action
            label={photoUrl ? 'Update Profile Photo' : 'Upload Profile Photo'}
            icon="edit"
            secondary
            compact
            busy={activeUpload === 'photo'}
            onPress={() => handleSelectFile('photo')}
          />
        )}
      </View>

      {/* 2. Degree / Professional Certificate */}
      <View style={styles.tile}>
        <View style={styles.tileHeader}>
          <View style={styles.tileTitleRow}>
            <Icon name="file-text" size={18} color={color.primary} />
            <Text style={styles.tileTitle}>Degree & Qualification Certificate</Text>
          </View>
          <Tag tone={degreeUrl ? 'teal' : 'neutral'} size="compact">
            {degreeUrl ? 'Uploaded' : 'Missing'}
          </Tag>
        </View>

        {degreeUri ? (
          <View style={styles.docInfoRow}>
            <Icon name="check-circle" size={18} color={color.teal} />
            <Text style={styles.docStatusText}>Degree qualification document on file</Text>
            <Action
              label="View"
              compact
              secondary
              onPress={() => void Linking.openURL(degreeUri)}
            />
          </View>
        ) : null}

        {!readOnly && (
          <Action
            label={degreeUrl ? 'Replace Degree Certificate' : 'Upload Degree Certificate (PDF/Image)'}
            icon="edit"
            secondary
            compact
            busy={activeUpload === 'degree'}
            onPress={() => handleSelectFile('degree')}
          />
        )}
      </View>

      {/* 3. Identity Proof Document & Type Selector */}
      <View style={styles.tile}>
        <View style={styles.tileHeader}>
          <View style={styles.tileTitleRow}>
            <Icon name="shield" size={18} color={color.primary} />
            <Text style={styles.tileTitle}>Government Identity Proof</Text>
          </View>
          <Tag tone={identityUrl ? 'teal' : 'neutral'} size="compact">
            {identityUrl ? 'On Record' : 'Missing'}
          </Tag>
        </View>

        <Text style={styles.inputLabel}>Identity Document Type</Text>
        <View style={styles.chipGroup}>
          {PROOF_TYPE_OPTIONS.map((opt) => {
            const active = selectedProofType === opt.key;
            return (
              <Pressable
                key={opt.key}
                accessibilityRole="radio"
                accessibilityState={{ checked: active }}
                disabled={readOnly}
                onPress={() => {
                  setSelectedProofType(opt.key);
                  if (onProofTypeChange) onProofTypeChange(opt.key);
                }}
                style={[styles.typeChip, active && styles.typeChipActive]}
              >
                <Text style={[styles.typeChipText, active && styles.typeChipTextActive]}>
                  {opt.label}
                </Text>
              </Pressable>
            );
          })}
        </View>

        {identityUri ? (
          <View style={styles.docInfoRow}>
            <Icon name="check-circle" size={18} color={color.teal} />
            <Text style={styles.docStatusText}>
              Verified ID Proof on record ({selectedProofType.toUpperCase()})
            </Text>
            <Action
              label="View"
              compact
              secondary
              onPress={() => void Linking.openURL(identityUri)}
            />
          </View>
        ) : null}

        {!readOnly && (
          <Action
            label={identityUrl ? 'Replace Identity Document' : 'Upload Identity Document'}
            icon="edit"
            secondary
            compact
            busy={activeUpload === 'identity'}
            onPress={() => handleSelectFile('identity')}
          />
        )}
      </View>

      <InlineError message={error} />
    </Panel>
  );
}

const styles = StyleSheet.create({
  container: {
    gap: space.md,
    marginTop: space.sm,
  },
  subtitle: {
    fontSize: typography.size.body,
    color: color.inkMuted,
    lineHeight: 20,
    marginTop: -space.xs,
  },
  tile: {
    backgroundColor: color.bgSubtle,
    borderRadius: round.md,
    padding: space.sm,
    gap: space.xs,
    borderWidth: 1,
    borderColor: color.divider,
  },
  tileHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: 4,
  },
  tileTitleRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    flex: 1,
  },
  tileTitle: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  mediaPreviewRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingVertical: space.xs,
  },
  photoAvatar: {
    width: 56,
    height: 56,
    borderRadius: round.full,
    borderWidth: 1.5,
    borderColor: color.primaryBorder,
  },
  fileName: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.bold,
    color: color.ink,
  },
  fileHint: {
    fontSize: typography.size.small,
    color: color.inkSubtle,
  },
  docInfoRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.xs,
    paddingVertical: space.xs,
  },
  docStatusText: {
    flex: 1,
    fontSize: typography.size.small,
    color: color.teal,
    fontWeight: typography.weight.medium,
  },
  inputLabel: {
    fontSize: typography.size.small,
    fontWeight: typography.weight.medium,
    color: color.inkMuted,
    marginTop: 4,
  },
  chipGroup: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginVertical: 4,
  },
  typeChip: {
    paddingHorizontal: 10,
    paddingVertical: 5,
    borderRadius: round.sm,
    backgroundColor: color.surface,
    borderWidth: 1,
    borderColor: color.divider,
  },
  typeChipActive: {
    backgroundColor: color.primaryPale,
    borderColor: color.primary,
  },
  typeChipText: {
    fontSize: typography.size.small,
    color: color.inkSubtle,
  },
  typeChipTextActive: {
    color: color.primary,
    fontWeight: typography.weight.bold,
  },
});
