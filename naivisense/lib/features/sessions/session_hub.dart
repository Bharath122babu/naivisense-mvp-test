import '../../core/utils/date_utils.dart';
import '../../core/utils/string_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/services/api_service.dart';
import '../../data/services/error_handler_service.dart';
import '../../data/models/session.dart';
import '../../data/models/child.dart';
import '../parent/screens/child_detail_screen.dart';
import '../auth/providers/auth_provider.dart';
import '../parent/screens/session_detail_screen.dart';
import '../therapist/screens/session_notes_screen.dart';

class SessionHubButton extends StatelessWidget {
  const SessionHubButton({super.key});
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SessionHub()),
    ),
    icon: const Icon(Icons.rate_review_outlined),
    label: const Text('Session feedback & follow-up'),
  );
}

class SessionHistoryButton extends StatelessWidget {
  final String childId;
  const SessionHistoryButton({super.key, required this.childId});
  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SessionHub(childId: childId, initialTab: 3),
      ),
    ),
    icon: const Icon(Icons.history),
    label: const Text('Browse all sessions'),
  );
}

class SessionHub extends ConsumerStatefulWidget {
  final String? childId;
  final int initialTab;
  final bool feedbackOnly;
  final bool embedded;
  const SessionHub({
    super.key,
    this.childId,
    this.initialTab = 0,
    this.feedbackOnly = false,
    this.embedded = false,
  });
  @override
  ConsumerState<SessionHub> createState() => _SessionHubState();
}

class _SessionHubState extends ConsumerState<SessionHub> {
  int _tab = 0;
  int? _next;
  final List<Map<String, dynamic>> _rows = [];
  bool _loading = false, _mutating = false;
  String? _retryPath;
  Map<String, dynamic>? _retryData;
  bool _retryPost = false;
  String? _error;
  Map<String, dynamic>? _summary;
  bool get _parent =>
      ref.read(authProvider).valueOrNull?.user?.role == 'parent';
  List<String> get _paths => widget.feedbackOnly
      ? [
          _parent ? '/session-feedback/pending' : '/session-feedback',
          if (_parent) '/session-feedback/mine',
          '/session-change-requests',
          if (!_parent) '/session-follow-ups',
        ]
      : _parent
      ? [
          '/session-feedback/pending',
          '/session-change-requests',
          '/notifications',
          '/sessions',
        ]
      : [
          '/session-feedback',
          '/session-change-requests',
          '/session-follow-ups',
          '/sessions',
          '/notifications',
        ];
  List<String> get _labels => widget.feedbackOnly
      ? [
          _parent ? 'To review' : 'Reviews',
          if (_parent) 'Submitted reviews',
          'Change requests',
          if (!_parent) 'Follow-ups',
        ]
      : _parent
      ? ['To review', 'Change requests', 'Notifications', 'All sessions']
      : [
          'Feedback',
          'Change requests',
          'Follow-ups',
          'Session outcomes',
          'Notifications',
        ];
  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, _paths.length - 1);
    Future.microtask(() => _load());
  }

  Future<void> _load({bool more = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) {
        _rows.clear();
        _next = null;
        _summary = null;
      }
    });
    try {
      await ref.read(authProvider.future);
      if (!mounted) return;
      _tab = _tab.clamp(0, _paths.length - 1);
      final actor = ref.read(authProvider).valueOrNull?.user?.id;
      if (_paths[_tab] == '/session-feedback') {
        final r = await ref
            .read(apiServiceProvider)
            .get('/session-feedback/summary', params: {'days': 30});
        if (mounted && ref.read(authProvider).valueOrNull?.user?.id == actor)
          _summary = Map<String, dynamic>.from(r.data as Map);
      } else {
        _summary = null;
      }
      final response = await ref
          .read(apiServiceProvider)
          .get(
            _paths[_tab],
            params: {
              'limit': 25,
              'offset': more ? (_next ?? 0) : 0,
              if (widget.childId != null &&
                  (_paths[_tab] == '/sessions' ||
                      _paths[_tab] == '/session-feedback/mine'))
                'childId': widget.childId,
            },
          );
      if (mounted && ref.read(authProvider).valueOrNull?.user?.id == actor)
        setState(() {
          _rows.addAll(
            (response.data as List).map(
              (r) => Map<String, dynamic>.from(r as Map),
            ),
          );
          _next = int.tryParse(response.headers.value('x-next-offset') ?? '');
        });
    } catch (e) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<String?> _text(String title, {String initial = ''}) async {
    final controller = TextEditingController(text: initial);
    final route = DialogRoute<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLength: 2000,
          maxLines: 4,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Back'),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (_, value, _) => FilledButton(
              onPressed: value.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(ctx, value.text.trim()),
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    );
    final value = await Navigator.of(context).push(route);
    await route.completed;
    controller.dispose();
    return value;
  }

  Future<void> _mutation(
    String path,
    Map<String, dynamic> data, {
    bool post = false,
  }) async {
    if (_mutating) return;
    setState(() => _mutating = true);
    _retryPath = path;
    _retryData = Map.from(data);
    _retryPost = post;
    try {
      final api = ref.read(apiServiceProvider);
      if (post) {
        await api.post(path, data: data);
      } else {
        await api.patch(path, data: data);
      }
      _retryPath = null;
      _retryData = null;
      await _load();
    } catch (e) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(e).message);
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  String _date(dynamic value) {
    final d = DateTime.tryParse(value?.toString() ?? '');
    return d == null
        ? ''
        : '${AppDateUtils.formatDate(d)} · ${AppDateUtils.formatTime(d)}';
  }

  Future<void> _open(Map<String, dynamic> row) async {
    final sid =
        row['session_id'] ??
        row['data']?['session_id'] ??
        (_paths[_tab].contains('sessions') ||
                _paths[_tab].contains('pending') ||
                _paths[_tab].contains('follow-ups')
            ? row['_id']
            : null);
    if (sid == null) return;
    try {
      final response = await ref.read(apiServiceProvider).get('/sessions/$sid');
      if (mounted)
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SessionDetailScreen(
              session: SessionModel.fromJson(
                Map<String, dynamic>.from(response.data as Map),
              ),
            ),
          ),
        );
      await _load();
    } catch (e) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(e).message);
    }
  }

  Future<void> _openChild(Map<String, dynamic> row) async {
    final childId = row['data']?['child_id'];
    if (childId == null || !_parent) return;
    final actor = ref.read(authProvider).valueOrNull?.user?.id;
    try {
      final response = await ref
          .read(apiServiceProvider)
          .get('/children/$childId');
      if (mounted && ref.read(authProvider).valueOrNull?.user?.id == actor) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChildDetailScreen(
              child: ChildModel.fromJson(
                Map<String, dynamic>.from(response.data as Map),
              ),
              initialTab: 1,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(e).message);
    }
  }

  Future<void> _notes(Map<String, dynamic> row) async {
    try {
      final response = await ref
          .read(apiServiceProvider)
          .get('/sessions/${row['_id']}');
      final s = SessionModel.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
      if (mounted)
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SessionNotesScreen(
              session: s,
              childName: row['child_name']?.toString() ?? 'Child',
              existingNotes: s.notes,
            ),
          ),
        );
      await _load();
    } catch (e) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(e).message);
    }
  }

  Future<void> _followUp(Map<String, dynamic> row) async {
    final reason = await _text('Follow-up resolution');
    if (reason == null) return;
    await _mutation('/sessions/${row['_id']}/follow-up', {
      'expected_edit_version': row['updated_at'],
      'owner_id': row['follow_up_owner'],
      'due_at': row['follow_up_due'],
      'status': 'resolved',
      'resolution': reason,
    });
  }

  Future<void> _assign(Map<String, dynamic> row) async {
    try {
      final response = await ref
          .read(apiServiceProvider)
          .get('/sessions/${row['_id']}/follow-up-options');
      final users = (response.data as List)
          .where(
            (r) => [
              'therapist',
              'lead_therapist',
              'center_head',
            ].contains(r['role']),
          )
          .toList();
      if (!mounted) return;
      String? owner = row['therapist_id'] as String?;
      DateTime due = DateTime.now().add(const Duration(days: 1));
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, set) => AlertDialog(
            title: const Text('Assign session follow-up'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  itemHeight: null,
                  initialValue: users.any((u) => u['_id'] == owner)
                      ? owner
                      : null,
                  items: users
                      .map(
                        (u) => DropdownMenuItem(
                          value: u['_id'].toString(),
                          child: Text(u['name'].toString()),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => set(() => owner = v),
                  decoration: const InputDecoration(labelText: 'Staff member'),
                ),
                TextButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: due,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (d != null)
                      set(() => due = d.add(const Duration(hours: 17)));
                  },
                  child: Text(
                    'Due ${due.toLocal().toString().split(' ').first}',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Back'),
              ),
              FilledButton(
                onPressed: owner == null
                    ? null
                    : () async {
                        Navigator.pop(ctx);
                        await _mutation('/sessions/${row['_id']}/follow-up', {
                          'expected_edit_version': row['updated_at'],
                          'owner_id': owner,
                          'due_at': due.toUtc().toIso8601String(),
                          'status': 'open',
                        });
                      },
                child: const Text('Assign'),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(e).message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filters = List.generate(
      _labels.length,
      (i) => ChoiceChip(
        label: Text(_labels[i]),
        selected: _tab == i,
        onSelected: _loading
            ? null
            : (_) {
                setState(() => _tab = i);
                _load();
              },
      ),
    );
    ref.listen(authProvider, (previous, next) {
      final old = previous?.valueOrNull?.user?.id;
      final current = next.valueOrNull?.user?.id;
      if (old != null && old != current) {
        setState(() {
          _rows.clear();
          _summary = null;
          _retryPath = null;
          _retryData = null;
          _error = null;
        });
        Future.microtask(() {
          if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
        });
      }
    });
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Text(
          widget.feedbackOnly
              ? (_parent ? 'Feedback & Requests' : 'Reviews & Feedback')
              : 'Session feedback & follow-up',
        ),
      ),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: _mutating,
          child: Column(
            children: [
              if (_mutating || _loading)
                const LinearProgressIndicator(
                  semanticsLabel: 'Loading feedback',
                ),
              if (_retryPath != null && _error != null)
                TextButton(
                  onPressed: () =>
                      _mutation(_retryPath!, _retryData!, post: _retryPost),
                  child: const Text('Retry saved submission'),
                ),
              if (widget.feedbackOnly)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Wrap(spacing: 8, runSpacing: 8, children: filters),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final filter in filters)
                        Padding(
                          padding: const EdgeInsets.all(4),
                          child: filter,
                        ),
                    ],
                  ),
                ),
              if (_summary != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    '${_summary!['count']} reviews · average ${_summary!['average_rating'] ?? '—'} / 5 · last 30 days\nSession experience, separate from child progress.',
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Semantics(liveRegion: true, child: Text(_error!)),
                      TextButton(
                        onPressed: _loading ? null : () => _load(),
                        child: const Text('Retry loading'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => _load(),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (_rows.isEmpty && !_loading && _error == null)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            widget.feedbackOnly && _tab == 0
                                ? (_parent
                                      ? 'No completed sessions are waiting for your review.'
                                      : 'No session reviews yet. Parent feedback will appear here after it is submitted.')
                                : 'No items here yet.',
                          ),
                        ),
                      for (final row in _rows)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (row['child_name'] != null)
                                  Text(
                                    row['child_name'].toString(),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                Text(
                                  row['title']?.toString() ??
                                      ((_paths[_tab] == '/session-feedback' ||
                                              _paths[_tab] ==
                                                  '/session-feedback/mine')
                                          ? '${row['rating']} / 5 stars'
                                          : row['kind'] != null
                                          ? '${toTitleCase(row['kind'].toString())} request'
                                          : row['type'] != null
                                          ? SessionModel.labelForType(
                                              row['type'].toString(),
                                            )
                                          : 'Session'),
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                Text(
                                  [
                                        _date(
                                          row['scheduled_at'] ??
                                              row['created_at'],
                                        ),
                                        if (row['requested_at'] != null)
                                          'Preferred: ${_date(row['requested_at'])}',
                                        if (row['follow_up_due'] != null)
                                          'Follow-up due: ${_date(row['follow_up_due'])}',
                                        if (row['status'] != null)
                                          toTitleCase(
                                            row['status'].toString().replaceAll(
                                              '_',
                                              ' ',
                                            ),
                                          ),
                                        row['comment'] ??
                                            row['reason'] ??
                                            row['body'],
                                        row['resolution'],
                                        row['reply'],
                                      ]
                                      .where(
                                        (s) =>
                                            s != null &&
                                            s.toString().isNotEmpty,
                                      )
                                      .join('\n'),
                                ),
                                if (row['needs_follow_up'] == true)
                                  const Chip(
                                    label: Text('Service follow-up needed'),
                                  ),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    if (_paths[_tab] != '/notifications' ||
                                        row['data']?['session_id'] != null)
                                      TextButton(
                                        onPressed: () => _open(row),
                                        child: const Text('Open session'),
                                      ),
                                    if (_parent &&
                                        _paths[_tab] == '/notifications' &&
                                        row['data']?['child_id'] != null &&
                                        row['data']?['session_id'] == null)
                                      TextButton(
                                        onPressed: () => _openChild(row),
                                        child: const Text(
                                          'Open child progress',
                                        ),
                                      ),
                                    if (!_parent &&
                                        _paths[_tab] == '/session-feedback')
                                      TextButton(
                                        onPressed: () async {
                                          final reply = await _text(
                                            'Reply to parent',
                                            initial:
                                                row['reply']?.toString() ?? '',
                                          );
                                          if (reply != null)
                                            await _mutation(
                                              '/session-feedback/${row['_id']}/reply',
                                              {'reply': reply},
                                            );
                                        },
                                        child: const Text('Reply'),
                                      ),
                                    if (!_parent &&
                                        _paths[_tab] ==
                                            '/session-change-requests' &&
                                        row['status'] == 'pending') ...[
                                      TextButton(
                                        onPressed: () async {
                                          final reason = await _text(
                                            'Accept request — explanation',
                                          );
                                          if (reason != null)
                                            await _mutation(
                                              '/session-change-requests/${row['_id']}',
                                              {
                                                'status': 'accepted',
                                                'resolution': reason,
                                              },
                                            );
                                        },
                                        child: const Text('Accept'),
                                      ),
                                      TextButton(
                                        onPressed: () async {
                                          final reason = await _text(
                                            'Decline request — explanation',
                                          );
                                          if (reason != null)
                                            await _mutation(
                                              '/session-change-requests/${row['_id']}',
                                              {
                                                'status': 'declined',
                                                'resolution': reason,
                                              },
                                            );
                                        },
                                        child: const Text('Decline'),
                                      ),
                                    ],
                                    if (!_parent &&
                                        _paths[_tab] == '/session-follow-ups')
                                      TextButton(
                                        onPressed: () => _followUp(row),
                                        child: const Text('Resolve follow-up'),
                                      ),
                                    if (!_parent &&
                                        _paths[_tab] == '/sessions') ...[
                                      TextButton(
                                        onPressed: () => _assign(row),
                                        child: const Text('Assign follow-up'),
                                      ),
                                      if ([
                                        'scheduled',
                                        'completed',
                                        'no_show',
                                      ].contains(row['status'])) ...[
                                        if (row['status'] != 'no_show')
                                          TextButton(
                                            onPressed: () => _notes(row),
                                            child: const Text('Session notes'),
                                          ),
                                        TextButton(
                                          onPressed: () async {
                                            final reason = await _text(
                                              'Record or correct completion — reason',
                                            );
                                            if (reason != null)
                                              await _mutation(
                                                '/sessions/${row['_id']}/outcome',
                                                {
                                                  'status': 'completed',
                                                  'reason': reason,
                                                  'expected_edit_version':
                                                      row['updated_at'],
                                                },
                                                post: true,
                                              );
                                          },
                                          child: const Text('Completed'),
                                        ),
                                        TextButton(
                                          onPressed: () async {
                                            final reason = await _text(
                                              'Record or correct no-show — reason',
                                            );
                                            if (reason != null)
                                              await _mutation(
                                                '/sessions/${row['_id']}/outcome',
                                                {
                                                  'status': 'no_show',
                                                  'reason': reason,
                                                  'expected_edit_version':
                                                      row['updated_at'],
                                                },
                                                post: true,
                                              );
                                          },
                                          child: const Text('No-show'),
                                        ),
                                      ],
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (_next != null && !_loading && _error == null)
                        TextButton(
                          onPressed: () => _load(more: true),
                          child: const Text('Load more'),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
