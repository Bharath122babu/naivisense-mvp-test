import React, { useState } from 'react';
import {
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
import { pickDocument, pickImage, type PickedFile } from '../lib/nativePicker';
import type { TherapistDocumentType } from '../data/domain';
import {
  Card,
  InlineError,
  NoticeBanner,
  SectionHeader,
} from './Ui';
import { DocumentCard, MAX_DOCUMENT_UPLOAD_BYTES, MAX_PHOTO_UPLOAD_BYTES, redactMediaSecrets } from './media';
import { borders, colors, radius, space, typography, typographyStyles } from '../theme/tokens';

const PROOF_TYPE_OPTIONS = [
  { key: 'aadhar', label: 'Aadhar Card' },
  { key: 'pan', label: 'PAN Card' },
  { key: 'passport', label: 'Passport' },
  { key: 'driving_license', label: 'Driving Licence' },
];

interface TherapistDocumentManagerProps {
  userId: string;
  userName?: string;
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
  const [feedback, setFeedback] = useState<string | null>(null);
  const [selectedProofType, setSelectedProofType] = useState(identityProofType || 'aadhar');

  const uploadPickedFile = async (docType: TherapistDocumentType, picked: PickedFile) => {
    setActiveUpload(docType);
    setError(null);
    setFeedback(null);

    try {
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

      await data.users.therapistDoc(userId, docType, form);
      if (onUploaded) await onUploaded();
      setFeedback(
        `${
          docType === 'photo'
            ? 'Profile photo'
            : docType === 'degree'
            ? 'Degree qualification certificate'
            : 'Government identity proof'
        } encrypted and stored on record.`
      );
    } catch (e) {
      setError(redactMediaSecrets(asMessage(e)));
    } finally {
      setActiveUpload(null);
    }
  };

  const handleSelectFile = async (docType: TherapistDocumentType) => {
    if (readOnly || activeUpload) return;
    setError(null);
    setFeedback(null);

    try {
      if (docType === 'photo') {
        const picked = await pickImage({ maxSizeBytes: MAX_PHOTO_UPLOAD_BYTES });
        if (picked) {
          await uploadPickedFile(docType, picked);
        }
      } else {
        const picked = await pickDocument({
          allowedMimeTypes: ['application/pdf', 'image/jpeg', 'image/png'],
          maxSizeBytes: MAX_DOCUMENT_UPLOAD_BYTES,
        });
        if (picked) {
          await uploadPickedFile(docType, picked);
        }
      }
    } catch (e) {
      setError(redactMediaSecrets(asMessage(e)));
    }
  };

  const photoUri = photoUrl ? backendMediaUri(api.baseUrl, photoUrl) : null;
  const degreeUri = degreeUrl ? backendMediaUri(api.baseUrl, degreeUrl) : null;
  const identityUri = identityUrl ? backendMediaUri(api.baseUrl, identityUrl) : null;

  return (
    <Card variant="standard">
      <SectionHeader
        title="Clinician Credentials & Documents"
        subtitle="Encrypted credentials accessible only to authorized centre heads and clinical reviewers."
      />

      {feedback ? <NoticeBanner tone="teal" title="Document Recorded" message={feedback} /> : null}
      <InlineError message={error} />

      <View style={localStyles.stack}>
        <DocumentCard
          title="Profile Photo"
          subtitle="JPG or PNG portrait (max 5 MB)"
          icon="users"
          status={photoUrl ? 'verified' : 'missing'}
          statusLabel={photoUrl ? 'Verified' : 'Not Uploaded'}
          uploadLabel={photoUrl ? 'Update Photo' : 'Upload Photo'}
          busy={activeUpload === 'photo'}
          readOnly={readOnly}
          onUpload={() => void handleSelectFile('photo')}
        >
          {photoUri ? (
            <View style={localStyles.mediaPreviewRow}>
              <Image source={{ uri: photoUri }} style={localStyles.photoAvatar} resizeMode="cover" />
              <View style={localStyles.previewMeta}>
                <Text style={localStyles.fileName}>Current clinical avatar</Text>
                <Text style={localStyles.fileHint}>Protected signed media stream</Text>
              </View>
            </View>
          ) : null}
        </DocumentCard>

        <DocumentCard
          title="Degree & Qualification Certificate"
          subtitle="PDF or scanned credential (max 10 MB)"
          icon="file-text"
          status={degreeUrl ? 'on_record' : 'missing'}
          statusLabel={degreeUrl ? 'On Record' : 'Missing'}
          uploadLabel={degreeUrl ? 'Replace Certificate' : 'Upload Certificate'}
          busy={activeUpload === 'degree'}
          readOnly={readOnly}
          onView={degreeUri ? () => void Linking.openURL(degreeUri) : undefined}
          onUpload={() => void handleSelectFile('degree')}
        />

        <DocumentCard
          title="Government Identity Proof"
          subtitle={`Selected type: ${selectedProofType.replace(/_/g, ' ').toUpperCase()}`}
          icon="shield"
          status={identityUrl ? 'on_record' : 'missing'}
          statusLabel={identityUrl ? 'On Record' : 'Missing'}
          uploadLabel={identityUrl ? 'Replace ID Document' : 'Upload ID Document'}
          busy={activeUpload === 'identity'}
          readOnly={readOnly}
          onView={identityUri ? () => void Linking.openURL(identityUri) : undefined}
          onUpload={() => void handleSelectFile('identity')}
        >
          <Text style={localStyles.inputLabel}>Identity Document Type</Text>
          <View style={localStyles.chipGroup}>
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
                  style={[localStyles.typeChip, active && localStyles.typeChipActive]}
                >
                  <Text style={[localStyles.typeChipText, active && localStyles.typeChipTextActive]}>
                    {opt.label}
                  </Text>
                </Pressable>
              );
            })}
          </View>
        </DocumentCard>
      </View>
    </Card>
  );
}

const localStyles = StyleSheet.create({
  stack: {
    gap: space.sm,
  },
  mediaPreviewRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
    paddingVertical: space.xs,
  },
  photoAvatar: {
    width: 52,
    height: 52,
    borderRadius: radius.full,
    borderWidth: borders.thin,
    borderColor: colors.primaryBorder,
  },
  previewMeta: {
    flex: 1,
    gap: 2,
  },
  fileName: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
  },
  fileHint: {
    ...typographyStyles.caption,
  },
  inputLabel: {
    ...typographyStyles.label,
    marginTop: space.xs,
  },
  chipGroup: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
    marginTop: space.xs,
  },
  typeChip: {
    paddingHorizontal: space.md,
    paddingVertical: space.xs,
    borderRadius: radius.sm,
    backgroundColor: colors.surface,
    borderWidth: borders.thin,
    borderColor: colors.border,
  },
  typeChipActive: {
    backgroundColor: colors.primaryPale,
    borderColor: colors.primary,
  },
  typeChipText: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
  },
  typeChipTextActive: {
    color: colors.primary,
    fontFamily: typography.fontFamily.semibold,
    fontWeight: typography.weight.semibold,
  },
});
