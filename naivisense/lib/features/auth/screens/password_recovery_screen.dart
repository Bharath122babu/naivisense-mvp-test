import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/validators.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/services/error_handler_service.dart';
import '../providers/auth_provider.dart';

class PasswordRecoveryScreen extends ConsumerStatefulWidget {
  final String? token;
  final bool verification;
  const PasswordRecoveryScreen({
    super.key,
    this.token,
    this.verification = false,
  });

  @override
  ConsumerState<PasswordRecoveryScreen> createState() =>
      _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState
    extends ConsumerState<PasswordRecoveryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _done = false;
  String? _error;

  bool get _hasToken => widget.token != null && widget.token!.isNotEmpty;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = ref.read(authRepositoryProvider);
      if (widget.verification) {
        if (_hasToken) {
          await repository.verifyEmail(widget.token!);
        } else {
          await repository.resendVerification(_email.text);
        }
      } else if (_hasToken) {
        await repository.resetPassword(widget.token!, _password.text);
        await ref.read(authProvider.notifier).clearRevokedSession();
      } else {
        await repository.requestPasswordReset(_email.text);
      }
      if (mounted) setState(() => _done = true);
    } catch (error) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(error).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton.icon(
                          onPressed: _busy ? null : () => context.go('/login'),
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('Back to sign in'),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          widget.verification
                              ? 'Verify your email'
                              : (_hasToken
                                    ? 'Set a new password'
                                    : 'Forgot password?'),
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          widget.verification
                              ? (_done
                                    ? (_hasToken
                                          ? 'Email verified. You can now sign in.'
                                          : 'If this account needs verification, an email will arrive shortly. Check your inbox and spam folder.')
                                    : (_hasToken
                                          ? 'Confirm this email address to activate your account.'
                                          : 'Check your inbox for the activation link. You can request a new link using your account email.'))
                              : _done
                              ? (_hasToken
                                    ? 'Your password has been changed. Sign in with the new password.'
                                    : 'If this email is registered, a reset link will arrive shortly. Check your inbox and spam folder.')
                              : (_hasToken
                                    ? 'Enter a new password for your account.'
                                    : 'Enter the email registered with your account. Parents and staff can also ask their center head for help.'),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 16),
                          Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ],
                        if (!_done) ...[
                          const SizedBox(height: 20),
                          if (_hasToken && !widget.verification) ...[
                            TextFormField(
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              controller: _password,
                              obscureText: true,
                              autofillHints: const [AutofillHints.newPassword],
                              decoration: const InputDecoration(
                                labelText: 'New password',
                              ),
                              validator: Validators.password,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              controller: _confirm,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'Confirm new password',
                              ),
                              validator: (value) => value == _password.text
                                  ? null
                                  : 'Passwords do not match',
                            ),
                          ] else if (!_hasToken)
                            TextFormField(
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              decoration: const InputDecoration(
                                labelText: 'Account email',
                              ),
                              validator: Validators.email,
                            ),
                          const SizedBox(height: 24),
                          FilledButton(
                            onPressed: _busy ? null : _submit,
                            child: Text(
                              _busy
                                  ? 'Please wait…'
                                  : widget.verification
                                  ? (_hasToken
                                        ? 'Verify email'
                                        : 'Send verification link')
                                  : (_hasToken
                                        ? 'Reset password'
                                        : 'Send reset link'),
                            ),
                          ),
                        ] else ...[
                          const SizedBox(height: 24),
                          FilledButton(
                            onPressed: () => context.go('/login'),
                            child: const Text('Sign in'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
