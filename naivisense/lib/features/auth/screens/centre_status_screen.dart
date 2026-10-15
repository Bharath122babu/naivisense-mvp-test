import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:dio/dio.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';
import '../../center_head/screens/centre_profile_screen.dart';
import '../providers/auth_provider.dart';
import '../../../shared/widgets/account_menu.dart';

class CentreStatusScreen extends ConsumerStatefulWidget {
  const CentreStatusScreen({super.key});
  @override
  ConsumerState<CentreStatusScreen> createState() => _CentreStatusState();
}

class _CentreStatusState extends ConsumerState<CentreStatusScreen> {
  bool _busy = false;
  String? _message;
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) _message = ErrorHandlerService.handle(error).message;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _upload() async {
    final selection = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      withData: kIsWeb,
    );
    if (selection == null) return;
    final file = selection.files.single;
    if (file.size > 25 * 1024 * 1024)
      throw const AppException(
        'Certificate must be at most 25 MB.',
        code: 'FILE_TOO_LARGE',
      );
    if (kIsWeb ? file.bytes == null : file.path == null)
      throw const AppException(
        'Please select the certificate again.',
        code: 'FILE_REQUIRED',
      );
    final mime = file.extension?.toLowerCase() == 'pdf'
        ? 'application/pdf'
        : file.extension?.toLowerCase() == 'png'
        ? 'image/png'
        : 'image/jpeg';
    final document = kIsWeb
        ? MultipartFile.fromBytes(
            file.bytes!,
            filename: file.name,
            contentType: DioMediaType.parse(mime),
          )
        : await MultipartFile.fromFile(
            file.path!,
            filename: file.name,
            contentType: DioMediaType.parse(mime),
          );
    await ref
        .read(apiServiceProvider)
        .postForm(
          '/centre/registration-doc',
          FormData.fromMap({'document': document}),
        );
    if (mounted) _message = 'Registration certificate uploaded for review.';
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).valueOrNull?.user;
    final title = switch (user?.centreStatus) {
      'suspended' => 'Centre suspended',
      'rejected' => 'Centre registration rejected',
      _ => 'Awaiting centre approval',
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Centre status'),
        actions: const [AccountMenu()],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 16),
                Text(
                  user?.centreReason ??
                      'Your centre must be approved before clinical records and enrolments are available.',
                ),
                if (user?.centreCode != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SelectableText('Centre ID: ${user!.centreCode}'),
                  ),
                const SizedBox(height: 20),
                if (user?.role == 'center_head') ...[
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const CentreProfileScreen(),
                              ),
                            );
                            await ref.read(authProvider.notifier).refreshUser();
                          }),
                    child: const Text('Edit centre details'),
                  ),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _run(_upload),
                    child: const Text('Upload registration certificate'),
                  ),
                ],
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () => ref.read(authProvider.notifier).refreshUser(),
                        ),
                  child: Text(_busy ? 'Please wait…' : 'Check approval status'),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => ref.read(authProvider.notifier).logout(),
                  child: const Text('Sign out'),
                ),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(_message!),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
