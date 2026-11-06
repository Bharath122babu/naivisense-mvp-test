import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';

class ReferenceJobsScreen extends ConsumerStatefulWidget {
  const ReferenceJobsScreen({super.key});
  @override
  ConsumerState<ReferenceJobsScreen> createState() => _ReferenceJobsState();
}

class _ReferenceJobsState extends ConsumerState<ReferenceJobsScreen> {
  final _title = TextEditingController(), _content = TextEditingController();
  String _audience = 'clinical';
  String? _error;
  bool _busy = false;
  bool _reading = false;
  bool _refreshQueued = false;
  int? _next;
  final List<Map<String, dynamic>> _jobs = [];
  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (_reading) {
      if (!more) _refreshQueued = true;
      return;
    }
    if (more && _next == null) return;
    _reading = true;
    try {
      final r = await ref
          .read(apiServiceProvider)
          .get(
            '/rag/jobs',
            params: {'limit': 25, 'offset': more ? (_next ?? 0) : 0},
          );
      if (mounted)
        setState(() {
          if (!more) _jobs.clear();
          _jobs.addAll(
            (r.data as List).map((x) => Map<String, dynamic>.from(x as Map)),
          );
          _next = int.tryParse(r.headers.value('x-next-offset') ?? '');
          _error = null;
        });
    } catch (e) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(e).message);
    } finally {
      _reading = false;
      if (_refreshQueued && mounted) {
        _refreshQueued = false;
        await _load();
      }
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_title.text.trim().isEmpty || _content.text.trim().length < 10) {
      setState(
        () => _error =
            'Enter a title and at least 10 characters of reference text.',
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(apiServiceProvider)
          .post(
            '/rag/jobs',
            data: {
              'title': _title.text.trim(),
              'content': _content.text.trim(),
              'audience': _audience,
              'category': 'general',
            },
          );
      if (mounted) {
        _title.clear();
        _content.clear();
        await _load();
      }
    } catch (e) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _retry(String id) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiServiceProvider).post('/rag/jobs/$id/retry');
      await _load();
    } catch (e) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('AI reference guidance')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Upload reviewed reference text. Clinical guidance stays within clinician AI; parent guidance must be explicitly selected. Reference text does not change a child’s care plan.',
          ),
          TextField(
            controller: _title,
            maxLength: 255,
            enabled: !_busy,
            decoration: const InputDecoration(labelText: 'Reference title'),
          ),
          TextField(
            controller: _content,
            maxLength: 90000,
            maxLines: 8,
            enabled: !_busy,
            decoration: const InputDecoration(
              labelText: 'Reviewed reference text',
            ),
          ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            itemHeight: null,
            initialValue: _audience,
            items: const [
              DropdownMenuItem(
                value: 'clinical',
                child: Text('Clinical team only'),
              ),
              DropdownMenuItem(
                value: 'parent',
                child: Text('Approved caregiver guidance'),
              ),
            ],
            onChanged: _busy ? null : (v) => setState(() => _audience = v!),
            decoration: const InputDecoration(labelText: 'AI audience'),
          ),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(
              _busy ? 'Processing request…' : 'Queue reference processing',
            ),
          ),
          if (_error != null) Text(_error!),
          TextButton(
            onPressed: _busy ? null : () => _load(),
            child: const Text('Refresh job status'),
          ),
          for (final job in _jobs)
            Card(
              child: ListTile(
                title: Text(job['title'].toString()),
                subtitle: Text(
                  '${job['status']} · ${job['attempts']} attempts${job['error_code'] == null ? '' : ' · ${job['error_code']}'}',
                ),
                trailing: job['status'] == 'failed'
                    ? TextButton(
                        onPressed: _busy
                            ? null
                            : () => _retry(job['_id'].toString()),
                        child: const Text('Retry'),
                      )
                    : null,
              ),
            ),
          if (_next != null)
            TextButton(
              onPressed: _busy ? null : () => _load(more: true),
              child: const Text('Load more jobs'),
            ),
        ],
      ),
    ),
  );
}
