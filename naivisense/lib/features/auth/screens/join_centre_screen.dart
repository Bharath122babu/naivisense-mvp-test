import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';

class JoinCentreScreen extends ConsumerStatefulWidget {
  const JoinCentreScreen({super.key});
  @override
  ConsumerState<JoinCentreScreen> createState() => _JoinCentreState();
}

class _JoinCentreState extends ConsumerState<JoinCentreScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _receipt = TextEditingController();
  String _role = 'parent';
  bool _busy = false;
  String? _error;
  String? _message;

  Future<void> _send({bool checking = false}) async {
    if (!checking && !_form.currentState!.validate()) return;
    if (checking && _receipt.text.trim().isEmpty) {
      setState(() => _error = 'Paste your private receipt first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      final response = await ref
          .read(apiServiceProvider)
          .post(
            checking ? '/auth/join-status' : '/auth/join-requests',
            data: checking
                ? {'receipt': _receipt.text.trim()}
                : {
                    'centre_code': _code.text.trim().toUpperCase(),
                    'name': _name.text.trim(),
                    'phone': _phone.text.trim(),
                    if (_email.text.trim().isNotEmpty)
                      'email': _email.text.trim(),
                    'requested_role': _role,
                  },
          );
      if (!mounted) return;
      final data = response.data as Map;
      if (data['receipt'] != null) _receipt.text = data['receipt'] as String;
      setState(() => _message = data['message'] as String);
    } catch (error) {
      if (mounted) {
        setState(() => _error = ErrorHandlerService.handle(error).message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    for (final controller in [_code, _name, _phone, _email, _receipt]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Request to join a centre')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Text(
              'Ask your centre for its ID. Your centre verifies and approves members. Children are enrolled by the centre under their parent; they do not need a login.',
            ),
            const SizedBox(height: 20),
            Form(
              key: _form,
              child: Column(
                children: [
                  _field(_code, 'Centre ID', max: 20, hint: 'NVS-BEN-0001'),
                  _field(_name, 'Your full name', max: 100),
                  _field(
                    _phone,
                    'Mobile number with country code',
                    max: 20,
                    hint: '+919876543210',
                    type: TextInputType.phone,
                  ),
                  _field(
                    _email,
                    'Email (optional)',
                    max: 254,
                    required: false,
                    type: TextInputType.emailAddress,
                  ),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    itemHeight: null,
                    initialValue: _role,
                    decoration: const InputDecoration(labelText: 'Request as'),
                    items: const [
                      DropdownMenuItem(
                        value: 'parent',
                        child: Text('Parent / guardian'),
                      ),
                      DropdownMenuItem(
                        value: 'clinician',
                        child: Text('Therapist / clinical staff'),
                      ),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _role = value!),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : () => _send(),
                    child: const Text('Send for centre approval'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (_message != null)
              Semantics(liveRegion: true, child: Text(_message!)),
            const Divider(height: 32),
            const Text('Check an existing request'),
            const Text(
              'Save your private receipt. It checks status only and cannot sign you in. Pending requests expire in seven days.',
            ),
            TextField(
              controller: _receipt,
              maxLength: 128,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Private receipt'),
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: _busy ? null : () => _send(checking: true),
                  child: const Text('Check status'),
                ),
                TextButton(
                  onPressed: () async {
                    if (_receipt.text.isNotEmpty) {
                      await Clipboard.setData(
                        ClipboardData(text: _receipt.text),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Private receipt copied. Keep it safe.',
                            ),
                          ),
                        );
                      }
                    }
                  },
                  child: const Text('Copy receipt'),
                ),
              ],
            ),
            const Text(
              'After approval, your centre shares a single-use invitation. Open it to set your own password, then sign in with your mobile number.',
            ),
          ],
        ),
      ),
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    int max = 100,
    bool required = true,
    String? hint,
    TextInputType? type,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: controller,
      maxLength: max,
      keyboardType: type,
      decoration: InputDecoration(labelText: label, hintText: hint),
      validator: (value) => required && (value == null || value.trim().isEmpty)
          ? 'Enter $label'
          : null,
    ),
  );
}
