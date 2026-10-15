import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl_phone_field/intl_phone_field.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_button.dart';
import '../providers/auth_provider.dart';
import '../widgets/responsive_error_banner.dart';

/// Public registration creates a new center and its center-head account.
/// Parents and staff are enrolled by their center head after sign-in.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _centerName = TextEditingController();
  final _adminName = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  String _completePhone = '';
  String? _phoneError;
  bool _showPassword = false;

  @override
  void dispose() {
    _centerName.dispose();
    _adminName.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final validForm = _formKey.currentState!.validate();
    final hasPhone = _phone.text.trim().isNotEmpty;
    setState(() => _phoneError = hasPhone ? null : 'Mobile number is required');
    if (!validForm || !hasPhone) return;
    await ref
        .read(authProvider.notifier)
        .register(
          name: _adminName.text.trim(),
          centerName: _centerName.text.trim(),
          phone: _completePhone,
          email: _email.text.trim(),
          password: _password.text,
        );
    if (mounted &&
        ref.read(authProvider).valueOrNull?.verificationRequired == true) {
      context.go('/verify-email');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final loading = auth.isLoading || (auth.valueOrNull?.loading ?? false);
    final error = auth.valueOrNull?.error;

    ref.listen(authProvider, (_, next) {
      if (next.valueOrNull?.status == AuthStatus.authenticated && mounted) {
        context.go('/center-head');
      }
    });

    return Scaffold(
      backgroundColor: AppColors.background,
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
                          onPressed: loading
                              ? null
                              : () => context.go('/login'),
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('Back to sign in'),
                          style: TextButton.styleFrom(
                            alignment: Alignment.centerLeft,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Create your center account',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'This creates a new center and a center-head account. '
                          'Your centre must be approved before it can enroll members. '
                          'Parents and staff are added by invitation or centre-approved join requests.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 24),
                        if (error != null)
                          ResponsiveErrorBanner(message: error),
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: _centerName,
                          textCapitalization: TextCapitalization.words,
                          autofillHints: const [AutofillHints.organizationName],
                          decoration: const InputDecoration(
                            labelText: 'Center name',
                          ),
                          validator: (value) =>
                              Validators.required(value, 'Center name'),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: _adminName,
                          textCapitalization: TextCapitalization.words,
                          autofillHints: const [AutofillHints.name],
                          decoration: const InputDecoration(
                            labelText: 'Your full name',
                          ),
                          validator: Validators.name,
                        ),
                        const SizedBox(height: 16),
                        IntlPhoneField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: _phone,
                          initialCountryCode: 'IN',
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Mobile number',
                          ),
                          onChanged: (phone) {
                            _completePhone = phone.completeNumber;
                            if (_phoneError != null &&
                                phone.number.isNotEmpty) {
                              setState(() => _phoneError = null);
                            }
                          },
                          validator: (phone) {
                            if (phone == null || phone.number.trim().isEmpty) {
                              return 'Mobile number is required';
                            }
                            _completePhone = phone.completeNumber;
                            return null;
                          },
                        ),
                        if (_phoneError != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 16),
                            child: Text(
                              _phoneError!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        const SizedBox(height: 4),
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(
                            labelText: 'Recovery email',
                            helperText: 'Used to reset your password',
                          ),
                          validator: Validators.email,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: _password,
                          obscureText: !_showPassword,
                          autofillHints: const [AutofillHints.newPassword],
                          decoration: InputDecoration(
                            labelText: 'Password',
                            helperText: 'At least 8 characters',
                            suffixIcon: IconButton(
                              tooltip: _showPassword
                                  ? 'Hide password'
                                  : 'Show password',
                              onPressed: () => setState(
                                () => _showPassword = !_showPassword,
                              ),
                              icon: Icon(
                                _showPassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                            ),
                          ),
                          validator: Validators.password,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: _confirmPassword,
                          obscureText: !_showPassword,
                          autofillHints: const [AutofillHints.newPassword],
                          decoration: const InputDecoration(
                            labelText: 'Confirm password',
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Confirm your password';
                            }
                            if (value != _password.text) {
                              return 'Passwords do not match';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 24),
                        AppButton(
                          label: 'Create center account',
                          loading: loading,
                          onPressed: _submit,
                        ),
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
