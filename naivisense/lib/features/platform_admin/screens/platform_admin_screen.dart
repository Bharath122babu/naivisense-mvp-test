import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../data/services/media_service.dart';
import '../../../shared/widgets/account_menu.dart';
import '../../auth/providers/auth_provider.dart';

class PlatformAdminScreen extends ConsumerStatefulWidget {
  const PlatformAdminScreen({super.key});
  @override
  ConsumerState<PlatformAdminScreen> createState() => _PlatformAdminState();
}

class _PlatformAdminState extends ConsumerState<PlatformAdminScreen> {
  String _status = 'pending';
  List<Map<String, dynamic>> _centres = [];
  String? _error;
  bool _loading = true;
  bool _acting = false;
  int _loadGeneration = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(apiServiceProvider)
          .get('/admin/centres', params: {'status': _status});
      if (mounted && generation == _loadGeneration)
        _centres = (result.data as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
    } catch (error) {
      if (mounted && generation == _loadGeneration)
        _error = ErrorHandlerService.handle(error).message;
    }
    if (mounted && generation == _loadGeneration)
      setState(() => _loading = false);
  }

  Future<void> _act(Map<String, dynamic> centre, String action) async {
    String? reason;
    if (action == 'reject' || action == 'suspend') {
      final controller = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(action == 'reject' ? 'Reject centre' : 'Suspend centre'),
          content: TextField(
            controller: controller,
            maxLength: 1000,
            decoration: const InputDecoration(
              labelText: 'Reason (at least 5 characters)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().length >= 5)
                  Navigator.pop(dialog, controller.text.trim());
              },
              child: const Text('Confirm'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (reason == null) return;
    }
    if (!mounted || _acting) return;
    setState(() => _acting = true);
    try {
      await ref
          .read(apiServiceProvider)
          .post(
            '/admin/centres/${centre['_id']}/$action',
            data: reason == null ? {} : {'reason': reason},
          );
      if (mounted) await _load();
    } catch (error) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(error).message);
    }
    if (mounted) setState(() => _acting = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Centre approvals'),
      actions: [
        const AccountMenu(),
        IconButton(
          tooltip: 'Sign out',
          icon: const Icon(Icons.logout),
          onPressed: () => ref.read(authProvider.notifier).logout(),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _status,
                      decoration: const InputDecoration(
                        labelText: 'Centre status',
                      ),
                      items:
                          const ['pending', 'active', 'suspended', 'rejected']
                              .map(
                                (status) => DropdownMenuItem(
                                  value: status,
                                  child: Text(status),
                                ),
                              )
                              .toList(),
                      onChanged: _acting
                          ? null
                          : (status) {
                              if (status != null) {
                                _status = status;
                                _load();
                              }
                            },
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh',
                    onPressed: _acting ? null : _load,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _centres.isEmpty
                  ? const Center(child: Text('No centres with this status'))
                  : ListView.builder(
                      itemCount: _centres.length,
                      itemBuilder: (context, index) {
                        final centre = _centres[index];
                        return Card(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  centre['center_name']?.toString() ?? 'Centre',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                Text(
                                  '${centre['head_name']} · ${centre['city'] ?? ''}',
                                ),
                                SelectableText(
                                  '${centre['phone']}\n${centre['email'] ?? ''}',
                                ),
                                if (centre['centre_code'] != null)
                                  SelectableText(
                                    'Centre ID: ${centre['centre_code']}',
                                  ),
                                if (centre['registration_number'] != null)
                                  Text(
                                    'Registration: ${centre['registration_number']}',
                                  ),
                                if (centre['status_reason'] != null)
                                  Text('Reason: ${centre['status_reason']}'),
                                if (centre['registration_doc_url_signed'] !=
                                    null)
                                  TextButton(
                                    onPressed: () async {
                                      try {
                                        final opened = await launchUrl(
                                          Uri.parse(
                                            absoluteMediaUrl(
                                              centre['registration_doc_url_signed']
                                                  as String,
                                            ),
                                          ),
                                          mode: LaunchMode.externalApplication,
                                        );
                                        if (!opened && mounted)
                                          setState(
                                            () => _error =
                                                'Could not open the certificate.',
                                          );
                                      } catch (_) {
                                        if (mounted)
                                          setState(
                                            () => _error =
                                                'Could not open the certificate.',
                                          );
                                      }
                                    },
                                    child: const Text(
                                      'View registration certificate',
                                    ),
                                  ),
                                Wrap(
                                  spacing: 12,
                                  children: [
                                    if (_status == 'pending') ...[
                                      FilledButton(
                                        onPressed: _acting
                                            ? null
                                            : () => _act(centre, 'approve'),
                                        child: const Text('Approve'),
                                      ),
                                      OutlinedButton(
                                        onPressed: _acting
                                            ? null
                                            : () => _act(centre, 'reject'),
                                        child: const Text('Reject'),
                                      ),
                                    ],
                                    if (_status == 'active')
                                      OutlinedButton(
                                        onPressed: _acting
                                            ? null
                                            : () => _act(centre, 'suspend'),
                                        child: const Text('Suspend'),
                                      ),
                                    if (_status == 'suspended')
                                      FilledButton(
                                        onPressed: _acting
                                            ? null
                                            : () => _act(centre, 'reactivate'),
                                        child: const Text('Reactivate'),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}
