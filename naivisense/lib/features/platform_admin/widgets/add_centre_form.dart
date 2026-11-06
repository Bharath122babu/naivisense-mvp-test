import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../shared/widgets/app_button.dart';

/// Operator-only onboarding. Public sign-up never creates a centre tenant.
class AddCentreForm extends ConsumerStatefulWidget {
  const AddCentreForm({super.key});

  @override
  ConsumerState<AddCentreForm> createState() => _AddCentreFormState();
}

class _AddCentreFormState extends ConsumerState<AddCentreForm> {
  final _form = GlobalKey<FormState>();
  final _centre = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _city = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_centre, _name, _phone, _email, _city]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(apiServiceProvider)
          .post(
            '/users/center-heads',
            data: {
              'center_name': _centre.text.trim(),
              'name': _name.text.trim(),
              'phone': _phone.text.trim(),
              'email': _email.text.trim(),
              'city': _city.text.trim(),
            },
          );
      if (mounted)
        Navigator.pop(context, Map<String, dynamic>.from(result.data as Map));
    } catch (error) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(error).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Add centre'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Create the centre after completing its onboarding. The centre head chooses their own password through a private invitation.',
              ),
              const SizedBox(height: 20),
              for (final field in [
                (_centre, 'Centre name'),
                (_name, 'Centre head name'),
              ]) ...[
                TextFormField(
                  controller: field.$1,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.words,
                  maxLength: field.$1 == _centre ? 160 : 100,
                  decoration: InputDecoration(
                    labelText: field.$2,
                    counterText: '',
                  ),
                  validator: (value) => (value?.trim().length ?? 0) < 2
                      ? 'Enter ${field.$2.toLowerCase()}'
                      : null,
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _phone,
                enabled: !_saving,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Mobile number',
                  hintText: '+91 98765 43210',
                  helperText: 'Include the country code',
                ),
                validator: (value) =>
                    RegExp(r'^\+[1-9]\d{9,14}$').hasMatch(
                      (value ?? '').replaceAll(RegExp(r'[\s()\-]'), ''),
                    )
                    ? null
                    : 'Enter a mobile number with country code',
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _email,
                enabled: !_saving,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Centre head email',
                ),
                validator: (value) =>
                    RegExp(
                      r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                    ).hasMatch((value ?? '').trim())
                    ? null
                    : 'Enter a valid email address',
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _city,
                enabled: !_saving,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'City (optional)',
                  counterText: '',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        AppButton(label: 'Create centre', loading: _saving, onPressed: _save),
      ],
    ),
  );
}
