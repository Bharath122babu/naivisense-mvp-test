import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:naivisense/data/services/therapist_document.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/shared/widgets/document_upload_tile.dart';

void main() {
  for (final (header, mime) in [
    ([255, 216, 255], 'image/jpeg'),
    ([137, 80, 78, 71, 13, 10, 26, 10], 'image/png'),
    ('RIFFxxxxWEBPVP8 '.codeUnits, 'image/webp'),
    ('%PDF-1.7'.codeUnits, 'application/pdf'),
  ]) {
    test('recognizes $mime regardless of filename', () async {
      final document = await prepareTherapistDocument(
        XFile.fromData(Uint8List.fromList(header), name: 'download'),
      );
      expect(document.mime, mime);
    });
  }
  test('rejects empty, fake WebP, HEIC and PDF used as a photo', () async {
    for (final data in ['', 'RIFFxxxxWEBPFAKE', 'xxxxftypheic', '%PDF-1.7']) {
      await expectLater(
        prepareTherapistDocument(
          XFile.fromData(Uint8List.fromList(data.codeUnits)),
          photo: true,
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            'UNSUPPORTED_MEDIA_TYPE',
          ),
        ),
      );
    }
  });
  test('rejects documents over the backend 10 MB limit', () async {
    await expectLater(
      prepareTherapistDocument(XFile.fromData(Uint8List(10 * 1024 * 1024 + 1))),
      throwsA(
        isA<AppException>().having((e) => e.code, 'code', 'FILE_TOO_LARGE'),
      ),
    );
  });
  testWidgets('PDF tile shows a document icon without an image decoder error', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentUploadTile(
            label: 'Degree',
            icon: Icons.upload_file,
            bytes: Uint8List.fromList('%PDF-1.7'.codeUnits),
            onTap: () {},
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.picture_as_pdf), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
