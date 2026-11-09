import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/services/api_service.dart';
import '../../data/services/error_handler_service.dart';
import '../../features/auth/providers/auth_provider.dart';

class FormDraftController {
  bool completed = false;
}

/// Draft contents stay on the authenticated server, never in browser storage.
class FormDraftGuard extends ConsumerStatefulWidget {
  final String draftKey;
  final FormDraftController controller;
  final Map<String, dynamic> Function() capture;
  final void Function(Map<String, dynamic>) restore;
  final Widget child;
  final bool ready;
  const FormDraftGuard({
    super.key,
    required this.draftKey,
    required this.controller,
    required this.capture,
    required this.restore,
    required this.child,
    this.ready = true,
  });
  @override
  ConsumerState<FormDraftGuard> createState() => _FormDraftGuardState();
}

class _FormDraftGuardState extends ConsumerState<FormDraftGuard> {
  bool _leaving = false, _prompting = false, _loaded = false;
  String? _baseline;
  String? _actor;
  String? _version;
  String get _path => '/form-drafts/${widget.draftKey}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(covariant FormDraftGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ready && !oldWidget.ready)
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted || !widget.ready || _loaded) return;
    _loaded = true;
    _actor = ref.read(authProvider).valueOrNull?.user?.id;
    _baseline = jsonEncode(widget.capture());
    try {
      final response = await ref.read(apiServiceProvider).get(_path);
      if (!mounted || _actor != ref.read(authProvider).valueOrNull?.user?.id)
        return;
      final content = response.data['content'];
      _version = response.data['updated_at'] as String?;
      if (content is! Map || _baseline != jsonEncode(widget.capture())) return;
      final restore = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Resume your private draft?'),
          content: const Text(
            'An unfinished form was saved for your account. Selected upload files must be attached again.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Start fresh'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Resume draft'),
            ),
          ],
        ),
      );
      if (restore == true && mounted)
        widget.restore(Map<String, dynamic>.from(content));
      if (restore == false && mounted) {
        await ref.read(apiServiceProvider).delete(_path);
        _version = null;
      }
    } catch (_) {
      if (mounted && _actor == ref.read(authProvider).valueOrNull?.user?.id) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Saved draft could not load. You can keep editing; check your connection before saving a draft.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _exit() async {
    if (_prompting || _leaving) return;
    _prompting = true;
    try {
      final api = ref.read(apiServiceProvider);
      final changed =
          _baseline != null && _baseline != jsonEncode(widget.capture());
      if (!widget.controller.completed && changed) {
        final action = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: const Text('Keep your unfinished work?'),
            content: const Text(
              'Save a private draft to resume later, or discard these changes.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Continue editing'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, 'discard'),
                child: const Text('Discard'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, 'save'),
                child: const Text('Save draft'),
              ),
            ],
          ),
        );
        if (action == null || !mounted) return;
        if (_actor != ref.read(authProvider).valueOrNull?.user?.id) return;
        if (action == 'save')
          await api.put(
            _path,
            data: {
              'content': widget.capture(),
              'expected_edit_version': _version,
            },
          );
        else
          await api.delete(_path);
      } else if (widget.controller.completed) {
        try {
          await api.delete(_path);
        } catch (_) {
          /* The submitted form remains authoritative. */
        }
      }
      if (!mounted) return;
      setState(() => _leaving = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorHandlerService.handle(error).message)),
        );
    } finally {
      _prompting = false;
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _leaving,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _exit();
    },
    child: widget.child,
  );
}
