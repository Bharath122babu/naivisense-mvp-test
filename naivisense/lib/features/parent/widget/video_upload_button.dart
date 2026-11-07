import 'dart:io' show Platform;

import 'package:file_picker/file_picker.dart';
import 'package:naivisense/core/utils/web_video_picker.dart';
import 'package:naivisense/core/utils/video_type.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/features/parent/providers/parent_provider.dart';
import 'package:naivisense/shared/widgets/app_toast.dart';

class VideoUploadButton extends ConsumerStatefulWidget {
  final String childId;

  const VideoUploadButton({super.key, required this.childId});

  @override
  ConsumerState<VideoUploadButton> createState() => _VideoUploadButtonState();
}

class _VideoUploadButtonState extends ConsumerState<VideoUploadButton> {
  final ImagePicker _picker = ImagePicker();

  Future<void> _upload() async {
    final titleController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final r = Responsive(dialogContext);
        final viewInsets = MediaQuery.viewInsetsOf(dialogContext);

        return AnimatedPadding(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          padding: EdgeInsets.only(bottom: viewInsets.bottom),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: r.formWidth),
              child: StatefulBuilder(
                builder: (context, setDialogState) {
                  return AlertDialog(
                    title: Text(
                      'Upload Observation Video',
                      style: TextStyle(
                        fontSize: r.sp(18, tablet: 20, desktop: 22),
                      ),
                    ),

                    content: SingleChildScrollView(
                      child: TextField(
                        controller: titleController,
                        onChanged: (_) {
                          setDialogState(() {});
                        },
                        decoration: const InputDecoration(
                          labelText: 'Video title',
                          hintText: 'e.g. Morning activity observation',
                        ),
                      ),
                    ),

                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('Cancel'),
                      ),

                      ElevatedButton(
                        onPressed: titleController.text.trim().isEmpty
                            ? null
                            : () => Navigator.pop(dialogContext, true),
                        child: const Text('Choose Video'),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );

    if (confirmed != true || titleController.text.trim().isEmpty) {
      titleController.dispose();
      return;
    }

    String? filePath;
    Uint8List? fileBytes;
    String? fileName;
    int? fileSize;

    try {
      // ---------------- WEB ----------------
      if (kIsWeb) {
        final result = await pickWebVideo();

        if (result == null) {
          titleController.dispose();
          return;
        }

        fileBytes = result.bytes;
        fileName = result.name;
        fileSize = result.bytes.lengthInBytes;
      }
      // -------------- MOBILE --------------
      else if (Platform.isAndroid || Platform.isIOS) {
        final picked = await _picker.pickVideo(source: ImageSource.gallery);

        if (picked == null) {
          titleController.dispose();
          return;
        }

        filePath = picked.path;
        fileName = picked.name;
        fileSize = await picked.length();
      }
      // -------------- DESKTOP -------------
      else {
        final result = await FilePicker.pickFiles(
          type: FileType.video,
          allowMultiple: false,
        );

        if (result == null || result.files.isEmpty) {
          titleController.dispose();
          return;
        }

        final file = result.files.single;

        filePath = file.path;
        fileName = file.name;
        fileSize = file.size;
      }
    } catch (e) {
      titleController.dispose();

      if (mounted) {
        AppToast.showError(
          context,
          'Unable to select video. ${ErrorHandlerService.handle(e).message}',
        );
      }

      return;
    }

    // Client-side preflight size check (< 150 MiB)
    const maxVideoSize = 150 * 1024 * 1024;
    if (fileSize != null && fileSize > maxVideoSize) {
      titleController.dispose();
      final mb = (fileSize / (1024 * 1024)).toStringAsFixed(1);
      if (mounted) {
        AppToast.showError(
          context,
          'Selected video is ${mb} MB, which exceeds the 150 MB limit. Please select a shorter or trimmed clip.',
        );
      }
      return;
    }

    // Client-side preflight format/MIME validation
    final mime = videoMimeType(fileName);
    final validExts = {'.mp4', '.mov', '.avi', '.webm', '.mkv', '.m4v'};
    final ext = fileName != null && fileName.contains('.')
        ? fileName.substring(fileName.lastIndexOf('.')).toLowerCase()
        : '';
    if (!validExts.contains(ext) && !mime.startsWith('video/')) {
      titleController.dispose();
      if (mounted) {
        AppToast.showError(
          context,
          'Unsupported video format ($ext). Please upload MP4, MOV, or WebM.',
        );
      }
      return;
    }

    if (!mounted) {
      titleController.dispose();
      return;
    }
    final success = await ref
        .read(videoUploadProvider.notifier)
        .upload(
          childId: widget.childId,
          title: titleController.text.trim(),
          filePath: filePath,
          fileBytes: fileBytes,
          fileName: fileName,
          mimeType: videoMimeType(fileName),
        );
    titleController.dispose();

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Video uploaded successfully'),
          backgroundColor: AppColors.mintGreen,
        ),
      );
    } else {
      AppToast.showError(
        context,
        ref.read(videoUploadProvider).error ?? 'Upload failed',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final uploadState = ref.watch(videoUploadProvider);

    final isFailed = uploadState.error != null;
    return TextButton.icon(
      onPressed: uploadState.loading ? null : _upload,

      style: TextButton.styleFrom(
        foregroundColor: isFailed ? AppColors.softCoral : AppColors.primaryBlue,
      ),

      icon: uploadState.loading
          ? SizedBox(
              width: r.icon(18, tablet: 20, desktop: 22),
              height: r.icon(18, tablet: 20, desktop: 22),
              child: const CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              isFailed ? Icons.replay : Icons.upload_outlined,
              size: r.icon(22, tablet: 24, desktop: 26),
            ),

      label: Text(
        uploadState.loading
            ? 'Uploading...'
            : isFailed
            ? 'Retry Upload'
            : 'Upload',
        style: TextStyle(fontSize: r.sp(14, tablet: 15, desktop: 16)),
      ),
    );
  }
}
