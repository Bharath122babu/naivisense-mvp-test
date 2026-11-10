import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';
import 'error_handler_service.dart';

class TherapistDocument {
  final Uint8List bytes;
  final String mime;
  TherapistDocument(this.bytes, this.mime);

  MultipartFile multipart(String name) => MultipartFile.fromBytes(
    bytes,
    filename: name,
    contentType: DioMediaType.parse(mime),
  );
}

/// Match the backend's allowed signatures, independent of gallery filenames.
Future<TherapistDocument> prepareTherapistDocument(
  XFile file, {
  bool photo = false,
}) async {
  const limit = 10 * 1024 * 1024;
  if (await file.length() > limit) {
    throw const AppException(
      'Each document must be at most 10 MB.',
      code: 'FILE_TOO_LARGE',
    );
  }
  final bytes = await file.readAsBytes();
  if (bytes.length > limit) {
    throw const AppException(
      'Each document must be at most 10 MB.',
      code: 'FILE_TOO_LARGE',
    );
  }
  bool starts(List<int> signature) =>
      bytes.length >= signature.length &&
      List.generate(
        signature.length,
        (i) => bytes[i] == signature[i],
      ).every((match) => match);
  final String? mime;
  if (starts([0xff, 0xd8, 0xff])) {
    mime = 'image/jpeg';
  } else if (starts([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
    mime = 'image/png';
  } else if (bytes.length >= 16 &&
      starts('RIFF'.codeUnits) &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP' &&
      [
        'VP8 ',
        'VP8L',
        'VP8X',
      ].contains(String.fromCharCodes(bytes.sublist(12, 16)))) {
    mime = 'image/webp';
  } else if (!photo && starts('%PDF-'.codeUnits)) {
    mime = 'application/pdf';
  } else {
    mime = null;
  }
  if (mime == null) {
    throw AppException(
      photo
          ? 'Choose a JPG, PNG or WebP photo (maximum 10 MB).'
          : 'Choose a PDF, JPG, PNG or WebP document (maximum 10 MB).',
      code: 'UNSUPPORTED_MEDIA_TYPE',
    );
  }
  return TherapistDocument(bytes, mime);
}
