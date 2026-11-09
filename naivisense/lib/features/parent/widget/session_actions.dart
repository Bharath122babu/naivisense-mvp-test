import '../../../core/utils/appointment_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/models/session.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/error_handler_service.dart';
import '../../auth/providers/auth_provider.dart';

/// Session-scoped actions. Authorization and eligibility are enforced again by the server.
class SessionActions extends ConsumerStatefulWidget {
  final SessionModel session;
  const SessionActions({super.key, required this.session});
  @override
  ConsumerState<SessionActions> createState() => _SessionActionsState();
}

class _SessionActionsState extends ConsumerState<SessionActions> {
  Map<String, dynamic>? _feedback;
  final _comment = TextEditingController();
  int? _rating;
  bool _loading = true, _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final auth = await ref.read(authProvider.future);
    if (!mounted) return;
    if (auth.user?.role != 'parent' || widget.session.status != 'completed') {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final response = await ref
          .read(apiServiceProvider)
          .get('/sessions/${widget.session.id}/feedback');
      if (!mounted ||
          ref.read(authProvider).valueOrNull?.user?.id != auth.user?.id)
        return;
      setState(() {
        _feedback = response.data as Map<String, dynamic>?;
        _rating = _feedback?['rating'] as int?;
        _comment.text = _feedback?['comment'] as String? ?? '';
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = ErrorHandlerService.handle(e).message;
        });
    }
  }

  Future<void> _save() async {
    if (_rating == null || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final api = ref.read(apiServiceProvider);
      final path = '/sessions/${widget.session.id}/feedback';
      final data = {'rating': _rating, 'comment': _comment.text};
      final response = _feedback == null
          ? await api.post(path, data: data)
          : await api.patch(path, data: data);
      if (mounted)
        setState(() {
          _feedback = Map<String, dynamic>.from(response.data as Map);
        });
    } catch (e) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _requestChange() async {
    late DateTime centreNow;
    try {
      final response = await ref
          .read(apiServiceProvider)
          .get('/sessions/calendar-context');
      centreNow = appointmentWallTime(response.data['center_now'] as String);
    } catch (error) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(error).message);
      return;
    }
    if (!mounted) return;
    final reason = TextEditingController();
    String kind = 'cancel';
    bool busy = false;
    String? dialogError;
    DateTime? date;
    final route = DialogRoute<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Request a session change'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  itemHeight: null,
                  initialValue: kind,
                  items: const [
                    DropdownMenuItem(
                      value: 'cancel',
                      child: Text('Cancellation'),
                    ),
                    DropdownMenuItem(
                      value: 'reschedule',
                      child: Text('Reschedule'),
                    ),
                  ],
                  onChanged: (v) => set(() => kind = v!),
                  decoration: const InputDecoration(labelText: 'Change type'),
                ),
                if (kind == 'reschedule')
                  TextButton(
                    onPressed: () async {
                      final day = await showDatePicker(
                        context: ctx,
                        initialDate: centreNow.add(const Duration(days: 1)),
                        firstDate: centreNow,
                        lastDate: centreNow.add(const Duration(days: 365)),
                      );
                      if (day == null || !ctx.mounted) return;
                      final time = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay.fromDateTime(
                          widget.session.centerScheduledAt ??
                              widget.session.scheduledAt,
                        ),
                      );
                      if (time != null)
                        set(
                          () => date = DateTime.utc(
                            day.year,
                            day.month,
                            day.day,
                            time.hour,
                            time.minute,
                          ),
                        );
                    },
                    child: Text(
                      date == null
                          ? 'Choose preferred date and time (${widget.session.centerTimezone ?? 'centre time'})'
                          : '${appointmentDate(date!)} · ${appointmentTime(date!)} (${widget.session.centerTimezone ?? 'centre time'})',
                    ),
                  ),
                if (dialogError != null) Text(dialogError!),
                TextField(
                  enabled: !busy,
                  controller: reason,
                  maxLength: 2000,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Reason'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: const Text('Back'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (reason.text.trim().isEmpty ||
                          (kind == 'reschedule' && date == null))
                        return;
                      set(() {
                        busy = true;
                        dialogError = null;
                      });
                      try {
                        await ref
                            .read(apiServiceProvider)
                            .post(
                              '/sessions/${widget.session.id}/change-requests',
                              data: {
                                'kind': kind,
                                'reason': reason.text,
                                if (date != null)
                                  'requested_local': date!
                                      .toIso8601String()
                                      .replaceFirst('Z', ''),
                              },
                            );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted)
                          setState(
                            () => _error =
                                'Request sent. Your centre will confirm the decision.',
                          );
                      } catch (e) {
                        if (ctx.mounted)
                          set(
                            () => dialogError = ErrorHandlerService.handle(
                              e,
                            ).message,
                          );
                      } finally {
                        if (ctx.mounted) set(() => busy = false);
                      }
                    },
              child: Text(busy ? 'Sending…' : 'Send request'),
            ),
          ],
        ),
      ),
    );
    await Navigator.of(context).push(route);
    await route.completed;
    reason.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider, (previous, next) {
      final old = previous?.valueOrNull?.user?.id;
      final current = next.valueOrNull?.user?.id;
      if (old != null && old != current) {
        setState(() {
          _feedback = null;
          _rating = null;
          _comment.clear();
          _error = null;
        });
        Future.microtask(() {
          if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        });
      }
    });
    final parent = ref.watch(authProvider).valueOrNull?.user?.role == 'parent';
    if (!parent) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.session.status == 'completed') ...[
              Text(
                'Your session feedback',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Optional feedback about your session experience. Care concerns can be raised separately.',
              ),
              if (_loading)
                const LinearProgressIndicator()
              else ...[
                Wrap(
                  children: List.generate(
                    5,
                    (i) => Semantics(
                      label: '${i + 1} out of 5 stars',
                      selected: (_rating ?? 0) == i + 1,
                      child: IconButton(
                        onPressed: _saving
                            ? null
                            : () => setState(() => _rating = i + 1),
                        tooltip: '${i + 1} stars',
                        icon: Icon(
                          i < (_rating ?? 0) ? Icons.star : Icons.star_border,
                          color: Colors.amber,
                        ),
                      ),
                    ),
                  ),
                ),
                TextField(
                  controller: _comment,
                  onChanged: (_) => setState(() {}),
                  maxLength: 2000,
                  maxLines: 3,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                    labelText: 'Write a review (optional)',
                  ),
                ),
                FilledButton(
                  onPressed: _rating == null || _saving ? null : _save,
                  child: Text(
                    _saving
                        ? 'Saving…'
                        : _feedback == null
                        ? 'Submit feedback'
                        : 'Update feedback',
                  ),
                ),
                if (_feedback != null)
                  Text(
                    _feedback!['rating'] == _rating &&
                            _feedback!['comment'] == _comment.text.trim()
                        ? 'Your feedback has been saved.'
                        : 'You have unsaved feedback changes.',
                  ),
                if (_feedback?['reply'] != null)
                  Text('Centre response: ${_feedback!['reply']}'),
              ],
            ],
            if (widget.session.status == 'scheduled' &&
                widget.session.scheduledAt.isAfter(DateTime.now()))
              OutlinedButton(
                onPressed: _saving ? null : _requestChange,
                child: const Text('Request cancellation or reschedule'),
              ),
            if (_error != null) ...[
              Text(_error!),
              if (_feedback == null &&
                  !_loading &&
                  widget.session.status == 'completed')
                TextButton(
                  onPressed: _load,
                  child: const Text('Reload feedback'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
