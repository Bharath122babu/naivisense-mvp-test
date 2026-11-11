import { Platform } from 'react-native';
import * as ImagePicker from 'expo-image-picker';
import * as DocumentPicker from 'expo-document-picker';

export interface PickedFile {
  uri: string;
  name: string;
  mimeType: string;
  size: number;
}

export interface PickImageOptions {
  fromCamera?: boolean;
  maxSizeBytes?: number; // Default: 5MB for images
  aspect?: [number, number];
  quality?: number;
}

export interface PickDocumentOptions {
  allowedMimeTypes?: string[];
  maxSizeBytes?: number; // Default: 10MB for documents
}

export interface PickVideoOptions {
  fromCamera?: boolean;
  maxSizeBytes?: number; // Default: 150MB matching Flutter
}

const DEFAULT_IMAGE_MAX_SIZE = 5 * 1024 * 1024; // 5 MB
const DEFAULT_DOC_MAX_SIZE = 10 * 1024 * 1024; // 10 MB
const DEFAULT_VIDEO_MAX_SIZE = 150 * 1024 * 1024; // 150 MB

/**
 * Pick an image using native camera/gallery with permission checks and file size validation.
 */
export async function pickImage(options: PickImageOptions = {}): Promise<PickedFile | null> {
  const maxSize = options.maxSizeBytes ?? DEFAULT_IMAGE_MAX_SIZE;

  if (options.fromCamera) {
    const { status } = await ImagePicker.requestCameraPermissionsAsync();
    if (status !== 'granted') {
      throw new Error('Camera permission is required to capture photos.');
    }

    const result = await ImagePicker.launchCameraAsync({
      mediaTypes: ['images'],
      allowsEditing: true,
      quality: options.quality ?? 0.8,
      aspect: options.aspect,
    });

    if (result.canceled || !result.assets || result.assets.length === 0) {
      return null;
    }

    const asset = result.assets[0];
    if (!asset) return null;
    const size = asset.fileSize ?? 0;
    if (size > maxSize) {
      const mbLimit = Math.round(maxSize / (1024 * 1024));
      throw new Error(`The selected image exceeds the maximum size limit of ${mbLimit} MB.`);
    }

    return {
      uri: asset.uri,
      name: asset.fileName || `photo_${Date.now()}.jpg`,
      mimeType: asset.mimeType || 'image/jpeg',
      size: size || 1024 * 500,
    };
  } else {
    const { status } = await ImagePicker.requestMediaLibraryPermissionsAsync();
    if (status !== 'granted') {
      throw new Error('Media library permission is required to select photos.');
    }

    const result = await ImagePicker.launchImageLibraryAsync({
      mediaTypes: ['images'],
      allowsEditing: true,
      quality: options.quality ?? 0.8,
      aspect: options.aspect,
    });

    if (result.canceled || !result.assets || result.assets.length === 0) {
      return null;
    }

    const asset = result.assets[0];
    if (!asset) return null;
    const size = asset.fileSize ?? 0;
    if (size > maxSize) {
      const mbLimit = Math.round(maxSize / (1024 * 1024));
      throw new Error(`The selected image exceeds the maximum size limit of ${mbLimit} MB.`);
    }

    return {
      uri: asset.uri,
      name: asset.fileName || `image_${Date.now()}.jpg`,
      mimeType: asset.mimeType || 'image/jpeg',
      size: size || 1024 * 500,
    };
  }
}

/**
 * Pick a document (PDF, DOC, Images) with validation and size restrictions.
 */
export async function pickDocument(options: PickDocumentOptions = {}): Promise<PickedFile | null> {
  const maxSize = options.maxSizeBytes ?? DEFAULT_DOC_MAX_SIZE;
  const mimeTypes = options.allowedMimeTypes ?? ['application/pdf', 'image/jpeg', 'image/png'];

  const result = await DocumentPicker.getDocumentAsync({
    type: mimeTypes,
    copyToCacheDirectory: true,
  });

  if (result.canceled || !result.assets || result.assets.length === 0) {
    return null;
  }

  const asset = result.assets[0];
  if (!asset) return null;
  const size = asset.size ?? 0;

  if (size > maxSize) {
    const mbLimit = Math.round(maxSize / (1024 * 1024));
    throw new Error(`The selected document exceeds the maximum size limit of ${mbLimit} MB.`);
  }

  return {
    uri: asset.uri,
    name: asset.name,
    mimeType: asset.mimeType || 'application/octet-stream',
    size,
  };
}

/**
 * Pick or record a video with Flutter's 150 MB maximum restriction.
 */
export async function pickVideo(options: PickVideoOptions = {}): Promise<PickedFile | null> {
  const maxSize = options.maxSizeBytes ?? DEFAULT_VIDEO_MAX_SIZE;

  const { status } = await ImagePicker.requestMediaLibraryPermissionsAsync();
  if (status !== 'granted') {
    throw new Error('Media library permission is required to select videos.');
  }

  const result = await ImagePicker.launchImageLibraryAsync({
    mediaTypes: ['videos'],
    allowsEditing: true,
    quality: 1,
  });

  if (result.canceled || !result.assets || result.assets.length === 0) {
    return null;
  }

  const asset = result.assets[0];
  if (!asset) return null;
  const size = asset.fileSize ?? 0;

  if (size > maxSize) {
    throw new Error('Video file size exceeds the 150 MB clinical limit. Please trim or compress the video.');
  }

  return {
    uri: asset.uri,
    name: asset.fileName || `video_${Date.now()}.mp4`,
    mimeType: asset.mimeType || 'video/mp4',
    size: size || 1024 * 1024 * 10,
  };
}
