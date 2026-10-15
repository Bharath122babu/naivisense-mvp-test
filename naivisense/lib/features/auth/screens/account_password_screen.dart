import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../data/services/error_handler_service.dart';
import '../providers/auth_provider.dart';

class AccountPasswordScreen extends ConsumerStatefulWidget {
  final String? invitationToken;
  final bool acceptingInvite;
  const AccountPasswordScreen({
    super.key,
    this.invitationToken,
    this.acceptingInvite = false,
  });
  @override
  ConsumerState<AccountPasswordScreen> createState() => _AccountPasswordState();
}

class _AccountPasswordState extends ConsumerState<AccountPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final notifier = ref.read(authProvider.notifier);
      if (widget.acceptingInvite) {
        if (widget.invitationToken?.isNotEmpty != true)
          throw const AppException(
            'Open the complete invitation link.',
            code: 'INVALID_INVITATION',
          );
        await notifier.acceptInvitation(
          widget.invitationToken!,
          _password.text,
        );
      } else {
        await notifier.changePassword(_current.text, _password.text);
      }
      if (mounted)
        context.go(
          '/login',
        ); // The account guard chooses the correct home/status page.
    } catch (error) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(error).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.acceptingInvite ? 'Accept invitation' : 'Change password',
      ),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.acceptingInvite
                      ? 'Choose your own password to activate your account.'
                      : 'Choose a new password. Other devices will be signed out.',
                ),
                if (!widget.acceptingInvite &&
                    ref
                            .watch(authProvider)
                            .valueOrNull
                            ?.user
                            ?.mustChangePassword ==
                        true)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'Change the temporary password before using your account.',
                    ),
                  ),
                const SizedBox(height: 20),
                if (!widget.acceptingInvite)
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: _current,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'Current password',
                    ),
                    validator: (value) => value?.isNotEmpty == true
                        ? null
                        : 'Enter your current password',
                  ),
                const SizedBox(height: 16),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _password,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(labelText: 'New password'),
                  validator: (value) =>
                      value != null && value.length >= 12 && value.length <= 128
                      ? null
                      : 'Use 12–128 characters',
                ),
                const SizedBox(height: 16),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _confirm,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'Confirm new password',
                  ),
                  validator: (value) =>
                      value == _password.text ? null : 'Passwords do not match',
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(
                    _busy
                        ? 'Saving…'
                        : widget.acceptingInvite
                        ? 'Activate account'
                        : 'Save password',
                  ),
                ),
                if (!widget.acceptingInvite)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => ref.read(authProvider.notifier).logout(),
                    child: const Text('Sign out'),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
