import 'dart:async';
import 'dart:typed_data';
import 'dart:html' as html;
import '../../data/services/error_handler_service.dart';
import 'web_video_result.dart';

Future<WebVideoResult?> pickWebVideo() async {
  final completer = Completer<WebVideoResult?>();
  final input = html.FileUploadInputElement()..accept = 'video/*';
  input.on['cancel'].listen((_) {
    if (!completer.isCompleted) completer.complete(null);
  });
  input.onChange.listen((_) {
    if (completer.isCompleted) return;
    final files = input.files;
    if (files == null || files.isEmpty) {
      completer.complete(null);
      return;
    }
    final file = files.first;
    if (file.size > 150 * 1024 * 1024) {
      completer.completeError(
        const AppException(
          'Video must be at most 150 MB. Trim the clip before uploading.',
          code: 'FILE_TOO_LARGE',
        ),
      );
      return;
    }
    final reader = html.FileReader();
    reader.onLoadEnd.listen((_) {
      if (completer.isCompleted) return;
      if (reader.error != null || reader.result is! List<int>) {
        completer.completeError(
          const AppException(
            'Unable to read the selected video. Please select it again.',
            code: 'FILE_READ_ERROR',
          ),
        );
        return;
      }
      completer.complete(
        WebVideoResult(
          bytes: Uint8List.fromList(reader.result as List<int>),
          name: file.name,
        ),
      );
    });
    reader.readAsArrayBuffer(file);
  });
  input.click();
  return completer.future;
}
