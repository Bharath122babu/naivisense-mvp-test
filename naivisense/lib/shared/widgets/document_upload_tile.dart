import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../../data/services/error_handler_service.dart';
import '../../core/theme/app_colors.dart';

class DocumentUploadTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final Uint8List? bytes;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  final String? filename;
  final String? status;
  final bool enabled;
  const DocumentUploadTile({
    super.key,
    required this.label,
    required this.icon,
    required this.bytes,
    required this.onTap,
    this.onRemove,
    this.filename,
    this.status,
    this.enabled = true,
  });

  bool get _pdf =>
      bytes != null &&
      bytes!.length >= 5 &&
      String.fromCharCodes(bytes!.take(5)) == '%PDF-';
  Future<void> _preview(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(filename ?? label),
        content: SizedBox(
          width: 720,
          child: _pdf
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.picture_as_pdf, size: 64),
                    const Text(
                      'PDF document selected. Save a copy to review it in your PDF viewer.',
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.save_alt),
                      label: const Text('Save PDF for review'),
                      onPressed: () async {
                        try {
                          await FilePicker.saveFile(
                            dialogTitle: 'Save PDF for review',
                            fileName: filename ?? 'document.pdf',
                            bytes: bytes!,
                            type: FileType.custom,
                            allowedExtensions: ['pdf'],
                          );
                        } catch (error) {
                          if (context.mounted)
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ErrorHandlerService.handle(error).message,
                                ),
                              ),
                            );
                        }
                      },
                    ),
                  ],
                )
              : SizedBox(
                  height: MediaQuery.sizeOf(context).height * .6,
                  child: InteractiveViewer(
                    minScale: .5,
                    maxScale: 5,
                    child: Image.memory(
                      bytes!,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Center(
                        child: Text(
                          'This image could not be displayed. Select another file.',
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = bytes != null;
    return Semantics(
      container: true,
      label: label,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.background,
          border: Border.all(
            color: selected ? AppColors.primaryBlue : AppColors.divider,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (selected) ...[
              if (_pdf)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Icon(Icons.picture_as_pdf, size: 48),
                )
              else
                SizedBox(
                  height: 160,
                  child: Image.memory(
                    bytes!,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Center(
                      child: Icon(Icons.insert_drive_file_outlined, size: 48),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Text(filename ?? label, softWrap: true),
              Text(
                '${_pdf ? 'PDF' : 'Image'} · ${(bytes!.length / 1024).toStringAsFixed(1)} KB · ${status ?? (enabled ? 'Selected, not saved yet' : 'Saving…')}',
              ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: enabled ? () => _preview(context) : null,
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('Review'),
                  ),
                  OutlinedButton.icon(
                    onPressed: enabled ? onTap : null,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Replace'),
                  ),
                  if (onRemove != null)
                    TextButton.icon(
                      onPressed: enabled ? onRemove : null,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Remove'),
                    ),
                ],
              ),
            ] else
              OutlinedButton.icon(
                onPressed: enabled ? onTap : null,
                icon: Icon(icon),
                label: Text('Choose $label'),
              ),
          ],
        ),
      ),
    );
  }
}
