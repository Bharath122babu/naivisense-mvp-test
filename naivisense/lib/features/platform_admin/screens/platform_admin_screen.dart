import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../data/services/media_service.dart';
import '../../../shared/widgets/account_menu.dart';
import '../../../shared/widgets/app_top_bar.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import '../../../shared/widgets/app_card.dart';
import '../../auth/providers/auth_provider.dart';
import '../widgets/add_centre_form.dart';

class PlatformAdminScreen extends ConsumerStatefulWidget {
  const PlatformAdminScreen({super.key});
  @override
  ConsumerState<PlatformAdminScreen> createState() => _PlatformAdminState();
}

class _PlatformAdminState extends ConsumerState<PlatformAdminScreen> {
  String _status = 'active';
  List<Map<String, dynamic>> _centres = [];
  String? _error;
  bool _loading = true;
  bool _acting = false;
  int _loadGeneration = 0;

  Future<void> _addCentre() async {
    final created = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const AddCentreForm(),
    );
    if (created == null || !mounted) return;
    _status = 'active';
    await _load();
    if (!mounted) return;
    final profile = Map<String, dynamic>.from(created['profile'] as Map);
    final invitation = created['invite_url'] as String?;
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Centre added'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText('Centre ID: ${profile['centre_code']}'),
            const SizedBox(height: 16),
            const Text(
              'Send this private invitation to the centre head so they can choose their password. The link expires in seven days.',
            ),
            if (invitation != null) ...[
              const SizedBox(height: 12),
              SelectableText(invitation),
            ],
          ],
        ),
        actions: [
          if (invitation != null)
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: invitation));
                if (dialog.mounted)
                  ScaffoldMessenger.of(dialog).showSnackBar(
                    const SnackBar(content: Text('Invitation copied')),
                  );
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copy invitation'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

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
    appBar: const AppTopBar(
      title: 'Platform Administration',
      subtitle: 'Registered centres and system access',
      showBackButton: false,
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: _acting || _loading ? null : _addCentre,
                  icon: const Icon(Icons.add),
                  label: const Text('Add centre'),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      itemHeight: null,
                      key: ValueKey(_status),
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
                  ? const SingleChildScrollView(
                      padding: EdgeInsets.all(16),
                      child: sw.CardSkeleton(contentLines: 4),
                    )
                  : _centres.isEmpty
                  ? sw.AppEmptyState(
                      title: 'No Centres Found',
                      description: 'No clinic centres match status "$_status".',
                      icon: Icons.business_outlined,
                    )
                  : ListView.builder(
                      itemCount: _centres.length,
                      itemBuilder: (context, index) {
                        final centre = _centres[index];
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          child: AppCard(
                            variant: AppCardVariant.outlined,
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
                                  runSpacing: 8,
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
