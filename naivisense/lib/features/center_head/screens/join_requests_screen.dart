import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../shared/widgets/invitation_link_dialog.dart';
import '../providers/center_head_provider.dart';

class JoinRequestsScreen extends ConsumerStatefulWidget {
  const JoinRequestsScreen({super.key});
  @override
  ConsumerState<JoinRequestsScreen> createState() => _JoinRequestsState();
}

class _JoinRequestsState extends ConsumerState<JoinRequestsScreen> {
  List<Map<String, dynamic>> _rows = [];
  String? _code;
  String? _error;
  bool _busy = true;
  bool _more = false;
  int _offset = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({int offset = 0}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = ref.read(apiServiceProvider);
      final profile = await api.get('/centre');
      final response = await api.get(
        '/centre/join-requests',
        params: {'limit': 20, 'offset': offset},
      );
      if (!mounted) return;
      setState(() {
        _code = (profile.data as Map)['centre_code'] as String?;
        _rows = (response.data as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList();
        _more = response.headers.value('x-next-offset') != null;
        _offset = offset;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = ErrorHandlerService.handle(error).message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decide(Map<String, dynamic> row, bool approve) async {
    String role = row['requested_role'] == 'parent' ? 'parent' : 'therapist';
    bool confirmed = false;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(approve ? 'Verify and approve' : 'Reject request?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${row['name']}\n${row['phone']}\n${row['email'] ?? ''}'),
                if (approve && row['requested_role'] == 'clinician')
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    itemHeight: null,
                    initialValue: role,
                    decoration: const InputDecoration(
                      labelText: 'Centre-approved role',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'therapist',
                        child: Text('Therapist'),
                      ),
                      DropdownMenuItem(
                        value: 'lead_therapist',
                        child: Text('Lead therapist'),
                      ),
                      DropdownMenuItem(
                        value: 'dietician',
                        child: Text('Dietician'),
                      ),
                      DropdownMenuItem(
                        value: 'clinical_psychologist',
                        child: Text('Clinical psychologist'),
                      ),
                    ],
                    onChanged: (value) => update(() => role = value!),
                  ),
                if (approve)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: confirmed,
                    title: const Text(
                      'I verified this person, their contact details and role. For clinical staff I checked qualifications. The centre ID alone is not proof.',
                    ),
                    onChanged: (value) =>
                        update(() => confirmed = value ?? false),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: approve && !confirmed
                  ? null
                  : () => Navigator.pop(dialog, true),
              child: Text(approve ? 'Approve and create invitation' : 'Reject'),
            ),
          ],
        ),
      ),
    );
    if (proceed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await ref
          .read(apiServiceProvider)
          .post(
            '/centre/join-requests/${row['_id']}/decision',
            data: {
              'decision': approve ? 'approve' : 'reject',
              'identity_confirmed': confirmed,
              if (approve) 'role': role,
            },
          );
      ref.invalidate(allParentsProvider);
      ref.invalidate(therapistsOverviewProvider);
      if (!mounted) return;
      final link = (response.data as Map)['invite_url'] as String?;
      setState(() => _busy = false);
      if (link != null) await showInvitationLink(context, link);
      if (mounted) await _load();
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = ErrorHandlerService.handle(error).message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Membership requests'),
      actions: [
        IconButton(
          tooltip: 'Refresh requests',
          onPressed: _busy ? null : () => _load(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_code != null)
              ListTile(
                title: const Text('Your centre ID'),
                subtitle: SelectableText(_code!),
                trailing: IconButton(
                  tooltip: 'Copy centre ID',
                  icon: const Icon(Icons.copy),
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: _code!)),
                ),
              ),
            const Text(
              'Share this ID to receive requests. Only you can approve membership. Approval does not assign children or grant a password; share the invitation privately afterwards. Pending requests expire after seven days.',
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (!_busy && _error == null && _rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No pending requests on this page.'),
              ),
            for (final row in _rows)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row['name'] as String,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text('${row['requested_role']} · ${row['phone']}'),
                      if (row['email'] != null) Text(row['email'] as String),
                      Text(
                        'Expires: ${DateTime.parse(row['expires_at'] as String).toLocal()}',
                      ),
                      Wrap(
                        spacing: 12,
                        children: [
                          FilledButton(
                            onPressed: _busy ? null : () => _decide(row, true),
                            child: const Text('Review and approve'),
                          ),
                          TextButton(
                            onPressed: _busy ? null : () => _decide(row, false),
                            child: const Text('Reject'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            Wrap(
              spacing: 12,
              children: [
                if (_offset > 0)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _load(offset: _offset - 20),
                    child: const Text('Previous'),
                  ),
                if (_more)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _load(offset: _offset + 20),
                    child: const Text('Next'),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
