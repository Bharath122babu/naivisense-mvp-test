/**
 * Pure TypeScript specifications for NaiviSense Video & Document Management.
 * Enforces FastAPI 150 MB video limits, MIME validation, RBAC, and media secret redaction.
 * Zero React/Native runtime imports so it runs in Node contract test suites.
 */
import type { Role, VideoItem } from '../../data/domain';

export const MAX_VIDEO_UPLOAD_BYTES = 150 * 1024 * 1024; // 150 MB matching backend settings.video_upload_max_bytes
export const MAX_DOCUMENT_UPLOAD_BYTES = 10 * 1024 * 1024; // 10 MB matching backend upload_max_bytes
export const MAX_PHOTO_UPLOAD_BYTES = 5 * 1024 * 1024; // 5 MB

export const ALLOWED_VIDEO_MIMES: readonly string[] = [
  'video/mp4',
  'video/webm',
  'video/quicktime',
  'video/x-msvideo',
];

export const ALLOWED_VIDEO_EXTENSIONS = ['.mp4', '.mov', '.webm', '.avi'] as const;

export type MediaUploadState =
  | 'idle'
  | 'validating'
  | 'uploading'
  | 'completed'
  | 'failed'
  | 'cancelled';

export interface VideoCategoryOption {
  key: string;
  label: string;
}

export const VIDEO_CATEGORIES: readonly VideoCategoryOption[] = [
  { key: 'all', label: 'All Media' },
  { key: 'clinical_observation', label: 'Clinical Observations' },
  { key: 'session', label: 'Sessions' },
  { key: 'improvement', label: 'Improvements' },
  { key: 'concern', label: 'Concerns' },
  { key: 'education', label: 'Education' },
  { key: 'review', label: 'Reviews' },
] as const;

export function formatMediaBytes(bytes?: number | null): string {
  if (typeof bytes !== 'number' || !Number.isFinite(bytes) || bytes <= 0) {
    return 'Unknown size';
  }
  if (bytes < 1024) return `${bytes} B`;
  const kb = bytes / 1024;
  if (kb < 1024) return `${Math.round(kb)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

export function validateVideoUploadSelection(input: {
  name: string;
  size: number;
  mimeType?: string;
}): { valid: boolean; error?: string; sizeLabel: string } {
  const sizeLabel = formatMediaBytes(input.size);
  if (!input.name || !input.name.trim()) {
    return { valid: false, error: 'Selected video filename is invalid.', sizeLabel };
  }
  if (typeof input.size !== 'number' || input.size <= 0) {
    return { valid: false, error: 'Selected video file appears to be empty.', sizeLabel };
  }
  if (input.size > MAX_VIDEO_UPLOAD_BYTES) {
    return {
      valid: false,
      error: `Video (${sizeLabel}) exceeds the 150 MB clinical upload limit. Trim or compress before uploading.`,
      sizeLabel,
    };
  }
  const mime = (input.mimeType || '').trim().toLowerCase();
  const lowerName = input.name.trim().toLowerCase();
  const hasAllowedExt = ALLOWED_VIDEO_EXTENSIONS.some((ext) => lowerName.endsWith(ext));
  if (mime && !ALLOWED_VIDEO_MIMES.includes(mime)) {
    return {
      valid: false,
      error: 'Unsupported video format. Allowed formats: MP4, MOV, WebM, and AVI.',
      sizeLabel,
    };
  }
  if (!mime && !hasAllowedExt) {
    return {
      valid: false,
      error: 'Unsupported video extension. Choose an MP4, MOV, WebM, or AVI file.',
      sizeLabel,
    };
  }
  return { valid: true, sizeLabel };
}

export function canUploadClinicalVideo(role?: Role | string): boolean {
  return Boolean(
    role &&
      ['parent', 'therapist', 'clinical_psychologist', 'center_head', 'lead_therapist'].includes(
        role
      )
  );
}

/**
 * Matches Backend DELETE/PATCH /videos/{i}:
 * center_head may manage any centre video; other permitted roles may manage videos they uploaded.
 */
export function canManageVideoRecord(
  video: Pick<VideoItem, 'uploaded_by'>,
  userId?: string,
  role?: Role | string
): boolean {
  if (!userId || !role || role === 'platform_admin' || role === 'dietician') return false;
  if (role === 'center_head') return true;
  return video.uploaded_by === userId;
}

export function allowedUploadCategoriesForRole(role?: Role | string): string[] {
  if (role === 'clinical_psychologist') {
    return ['clinical_observation', 'session', 'review', 'education'];
  }
  if (role === 'parent') {
    return ['improvement', 'concern', 'session'];
  }
  return ['session', 'clinical_observation', 'improvement', 'education'];
}

export function formatVideoCategoryLabel(category?: string): string {
  return (category || 'education').replace(/_/g, ' ').replace(/\b\w/g, (c) => c.toUpperCase());
}

/**
 * Redacts signed media query parameters and bearer tokens from diagnostic messages.
 */
export function redactMediaSecrets(text: string): string {
  return text
    .replace(/(Bearer\s+)[A-Za-z0-9\-._~+/]+=*/gi, '$1[REDACTED]')
    .replace(/([?&](?:signature|expires|token|sid)=)[^&\s]+/gi, '$1[REDACTED]');
}
