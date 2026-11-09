import '../../core/utils/appointment_time.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/utils/date_utils.dart';
import '../../data/models/session.dart';
import '../../data/services/api_service.dart';
import '../../data/services/error_handler_service.dart';
import '../auth/providers/auth_provider.dart';
import '../center_head/widgets/google_calendar_card.dart';
import '../parent/widget/session_actions.dart';
import '../therapist/screens/create_session_screen.dart';
import '../therapist/screens/edit_session_screen.dart';

/// Real dated appointments, separate from weekly routine templates.
class AppointmentCalendar extends ConsumerStatefulWidget {
  const AppointmentCalendar({super.key});
  @override
  ConsumerState<AppointmentCalendar> createState() =>
      _AppointmentCalendarState();
}

class _AppointmentCalendarState extends ConsumerState<AppointmentCalendar> {
  Timer? _timer;
  DateTime? _date;
  String _zone = '', _mode = '', _status = '';
  bool _week = false, _loading = false;
  int _generation = 0;
  int? _next;
  String? _error;
  final _rows = <Map<String, dynamic>>[];
  String get _role => ref.read(authProvider).valueOrNull?.user?.role ?? '';
  String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted &&
          !_loading &&
          _date != null &&
          _next == null &&
          ModalRoute.of(context)?.isCurrent == true)
        _load(quiet: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool more = false, bool quiet = false}) async {
    if (more && _loading) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      if (!more && !quiet) {
        _rows.clear();
        _next = null;
      }
    });
    try {
      final api = ref.read(apiServiceProvider);
      if (_date == null) {
        final response = await api.get('/sessions/calendar-context');
        if (!mounted || generation != _generation) return;
        _zone = response.data['timezone'] as String;
        final now = appointmentWallTime(response.data['center_now'] as String);
        _date = DateTime(now.year, now.month, now.day);
      }
      final response = await api.get(
        '/sessions/calendar',
        params: {
          'from_date': _day(_date!),
          'to_date': _day(_date!.add(Duration(days: _week ? 6 : 0))),
          'limit': 50,
          'offset': more ? _next : 0,
          if (_mode.isNotEmpty) 'mode': _mode,
          if (_status.isNotEmpty) 'status': _status,
        },
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        if (!more) _rows.clear();
        _rows.addAll(
          (response.data as List).map(
            (row) => Map<String, dynamic>.from(row as Map),
          ),
        );
        _next = int.tryParse(response.headers.value('x-next-offset') ?? '');
        _loading = false;
      });
    } catch (error) {
      if (mounted && generation == _generation)
        setState(() {
          _loading = false;
          _error = ErrorHandlerService.handle(error).message;
        });
    }
  }

  Future<void> _pickDate() async {
    if (_date == null) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: _date!,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (!mounted || picked == null) return;
    _date = picked;
    await _load();
  }

  Future<void> _detail(String id) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => AppointmentDetail(sessionId: id)),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider, (previous, next) {
      if (previous?.valueOrNull?.user?.id != null &&
          previous?.valueOrNull?.user?.id != next.valueOrNull?.user?.id) {
        ++_generation;
        setState(() {
          _rows.clear();
          _date = null;
          _zone = '';
          _error = 'Account changed. Reopen Calendar from your home screen.';
        });
      }
    });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Appointments'),
        actions: [
          if (_role == 'center_head')
            IconButton(
              tooltip: 'Google Calendar settings',
              icon: const Icon(Icons.sync),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const GoogleCalendarScreen(),
                  ),
                );
                if (mounted) await _load();
              },
            ),
          IconButton(
            tooltip: 'Refresh appointments',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: {'center_head', 'therapist'}.contains(_role)
          ? FloatingActionButton.extended(
              label: const Text('Book appointment'),
              icon: const Icon(Icons.add),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const CreateSessionScreen(),
                  ),
                );
                if (mounted) await _load();
              },
            )
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _zone.isEmpty
                      ? 'Loading centre timezone…'
                      : 'Centre timezone: $_zone',
                ),
                const Text(
                  'Dated bookings only. Weekly routines are shown separately in the care plan.',
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Previous date range',
                      onPressed: _date == null || _loading
                          ? null
                          : () {
                              _date = _date!.subtract(
                                Duration(days: _week ? 7 : 1),
                              );
                              _load();
                            },
                      icon: const Icon(Icons.chevron_left),
                    ),
                    TextButton(
                      onPressed: _loading ? null : _pickDate,
                      child: Text(
                        _date == null
                            ? 'Choose date'
                            : '${AppDateUtils.formatDate(_date!)}${_week ? ' – ${AppDateUtils.formatDate(_date!.add(const Duration(days: 6)))}' : ''}',
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next date range',
                      onPressed: _date == null || _loading
                          ? null
                          : () {
                              _date = _date!.add(Duration(days: _week ? 7 : 1));
                              _load();
                            },
                      icon: const Icon(Icons.chevron_right),
                    ),
                    TextButton(
                      onPressed: _loading
                          ? null
                          : () {
                              _date = null;
                              _load();
                            },
                      child: const Text('Today'),
                    ),
                    ChoiceChip(
                      label: const Text('Day'),
                      selected: !_week,
                      onSelected: _loading
                          ? null
                          : (_) {
                              _week = false;
                              _load();
                            },
                    ),
                    ChoiceChip(
                      label: const Text('7-day agenda'),
                      selected: _week,
                      onSelected: _loading
                          ? null
                          : (_) {
                              _week = true;
                              _load();
                            },
                    ),
                  ],
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    DropdownButton<String>(
                      value: _mode,
                      items: const [
                        DropdownMenuItem(value: '', child: Text('All modes')),
                        DropdownMenuItem(
                          value: 'online',
                          child: Text('Google Meet'),
                        ),
                        DropdownMenuItem(
                          value: 'offline',
                          child: Text('Offline'),
                        ),
                      ],
                      onChanged: _loading
                          ? null
                          : (value) {
                              _mode = value!;
                              _load();
                            },
                    ),
                    DropdownButton<String>(
                      value: _status,
                      items: const [
                        DropdownMenuItem(
                          value: '',
                          child: Text('All statuses'),
                        ),
                        DropdownMenuItem(
                          value: 'scheduled',
                          child: Text('Scheduled'),
                        ),
                        DropdownMenuItem(
                          value: 'completed',
                          child: Text('Completed'),
                        ),
                        DropdownMenuItem(
                          value: 'cancelled',
                          child: Text('Cancelled'),
                        ),
                        DropdownMenuItem(
                          value: 'no_show',
                          child: Text('No-show'),
                        ),
                      ],
                      onChanged: _loading
                          ? null
                          : (value) {
                              _status = value!;
                              _load();
                            },
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_loading)
            const LinearProgressIndicator(
              semanticsLabel: 'Loading appointments',
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(_error!),
                  TextButton(
                    onPressed: () =>
                        _load(more: _rows.isNotEmpty && _next != null),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 100),
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: _rows.isEmpty
                    ? 1
                    : _rows.length + (_next != null ? 1 : 0),
                itemBuilder: (context, index) {
                  if (_rows.isEmpty)
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _loading
                            ? 'Loading…'
                            : _error != null
                            ? 'Appointments could not load.'
                            : 'No booked appointments in this range.',
                      ),
                    );
                  if (index == _rows.length)
                    return TextButton(
                      onPressed: _loading ? null : () => _load(more: true),
                      child: const Text('Load more appointments'),
                    );
                  final row = _rows[index];
                  final session = SessionModel.fromJson(row);
                  final time = session.centerScheduledAt ?? session.scheduledAt;
                  return Card(
                    child: ListTile(
                      isThreeLine: true,
                      leading: Icon(
                        session.mode == 'online'
                            ? Icons.videocam_outlined
                            : Icons.location_on_outlined,
                      ),
                      title: Text(
                        '${row['child_name'] ?? 'Child'} · ${session.typeLabel}',
                      ),
                      subtitle: Text(
                        '${appointmentDate(time)} · ${appointmentTime(time)} · ${session.durationMin} min\n${row['therapist_name'] ?? 'Clinician'} · ${session.mode == 'online' ? 'Google Meet' : 'Offline'} · ${session.status}${session.calendarSyncMessage == null ? '' : '\n${session.calendarSyncMessage}'}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _detail(session.id),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AppointmentDetail extends ConsumerStatefulWidget {
  final String sessionId;
  const AppointmentDetail({super.key, required this.sessionId});
  @override
  ConsumerState<AppointmentDetail> createState() => _AppointmentDetailState();
}

class _AppointmentDetailState extends ConsumerState<AppointmentDetail> {
  Timer? _timer;
  Map<String, dynamic>? _row;
  String? _error;
  bool _busy = false;
  String get _role => ref.read(authProvider).valueOrNull?.user?.role ?? '';
  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted &&
          !_busy &&
          ModalRoute.of(context)?.isCurrent == true &&
          {
            'pending',
            'cancellation_pending',
          }.contains(_row?['calendar_sync_status']))
        _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final actorId = ref.read(authProvider).valueOrNull?.user?.id;
    setState(() => _busy = true);
    try {
      final response = await ref
          .read(apiServiceProvider)
          .get('/sessions/${widget.sessionId}/calendar-detail');
      if (mounted && actorId == ref.read(authProvider).valueOrNull?.user?.id)
        setState(() {
          _row = Map<String, dynamic>.from(response.data as Map);
          _error = null;
        });
    } catch (error) {
      if (mounted && actorId == ref.read(authProvider).valueOrNull?.user?.id)
        setState(() {
          _row = null;
          _error = ErrorHandlerService.handle(error).message;
        });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _action(String action) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          action == 'cancel'
              ? 'Cancel this appointment?'
              : 'Update Google Calendar?',
        ),
        content: Text(
          action == 'cancel'
              ? 'The app appointment will be cancelled. Google cancellation may finish afterward. Clinical records remain saved.'
              : 'Apply the saved app appointment to Google. A restored event may send new invitations to the current family and clinician.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final api = ref.read(apiServiceProvider);
      if (action == 'cancel') {
        await api.delete(
          '/sessions/${widget.sessionId}',
          ifMatch: _row?['updated_at'] as String?,
        );
      } else if (action == 'retry') {
        await api.post(
          '/sessions/${widget.sessionId}/calendar-retry',
          data: {},
        );
      } else if (action == 'restore') {
        await api.post(
          '/sessions/${widget.sessionId}/calendar-restore',
          data: {},
        );
      } else {
        throw StateError('Unsupported calendar action');
      }
      await _load();
    } catch (error) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(error).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    await _load();
    if (!mounted || _error != null || _row == null) return;
    final session = SessionModel.fromJson(_row!);
    final uri = Uri.tryParse(session.meetingLink ?? '');
    if (session.status != 'scheduled' ||
        session.calendarSyncStatus != 'synced' ||
        uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'meet.google.com' ||
        uri.userInfo.isNotEmpty) {
      setState(
        () => _error =
            'Meet is not ready for this appointment. Refresh or contact your centre.',
      );
      return;
    }
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted)
      setState(() => _error = 'Could not open Google Meet.');
  }

  @override
  Widget build(BuildContext context) {
    final row = _row;
    ref.listen(authProvider, (previous, next) {
      if (previous?.valueOrNull?.user?.id != null &&
          previous?.valueOrNull?.user?.id != next.valueOrNull?.user?.id) {
        setState(() {
          _row = null;
          _error =
              'Account changed. Reopen this appointment from your calendar.';
        });
      }
    });
    final session = row == null ? null : SessionModel.fromJson(row);
    final detail = row?['calendar_detail'] as Map? ?? {};
    final editable =
        session != null &&
        session.status == 'scheduled' &&
        {'center_head', 'therapist'}.contains(_role);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Appointment'),
        actions: [
          IconButton(
            tooltip: 'Refresh appointment',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (_error != null) Text(_error!),
                if (session != null) ...[
                  Text(
                    '${row!['child_name'] ?? 'Child'} · ${session.typeLabel}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    'Clinician: ${row['therapist_name'] ?? 'Not available'}',
                  ),
                  Text(
                    '${appointmentDate(session.centerScheduledAt ?? session.scheduledAt)} · ${appointmentTime(session.centerScheduledAt ?? session.scheduledAt)}–${appointmentTime(session.centerEndAt ?? session.endAt)} · ${session.centerTimezone ?? 'local time'}',
                  ),
                  Text('Booking: ${session.status}'),
                  const SizedBox(height: 12),
                  Text(
                    session.mode == 'online'
                        ? 'Online · Google Meet'
                        : 'Offline · ${session.offlineLocation?.isNotEmpty == true ? session.offlineLocation : 'Contact your centre for the room or location'}',
                  ),
                  Text(
                    session.mode == 'offline'
                        ? 'No Meet link is required.'
                        : session.calendarSyncMessage ??
                              (session.calendarSyncStatus == 'synced'
                                  ? 'Google Meet is ready.'
                                  : 'Appointment saved. Meeting setup needs centre attention.'),
                  ),
                  Text(
                    'Calendar sync: ${session.calendarSyncStatus.replaceAll('_', ' ')}',
                  ),
                  if (detail['last_success_at'] != null)
                    Text('Last successful sync: ${detail['last_success_at']}'),
                  if (detail['next_retry_at'] != null)
                    Text('Next automatic retry: ${detail['next_retry_at']}'),
                  if (_role != 'parent' && detail['error_code'] != null)
                    Text('Action code: ${detail['error_code']}'),
                  if (_role == 'center_head')
                    Text(
                      'Invitation recipients: ${(detail['invitation_recipients'] as List? ?? []).join(', ')}',
                    ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      if (session.mode == 'online' &&
                          session.status == 'scheduled' &&
                          session.meetingLink != null)
                        FilledButton.icon(
                          onPressed: _busy ? null : _join,
                          icon: const Icon(Icons.videocam),
                          label: const Text('Join Google Meet'),
                        ),
                      if (editable)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          EditSessionScreen(session: session),
                                    ),
                                  );
                                  if (mounted) await _load();
                                },
                          child: const Text('Edit appointment'),
                        ),
                      if (editable)
                        TextButton(
                          onPressed: _busy ? null : () => _action('cancel'),
                          child: const Text('Cancel appointment'),
                        ),
                      if ({'center_head', 'therapist'}.contains(_role) &&
                          session.calendarSyncStatus != 'synced' &&
                          session.calendarSyncStatus != 'disabled' &&
                          detail['error_code'] != 'GOOGLE_EVENT_REMOVED')
                        OutlinedButton(
                          onPressed: _busy ? null : () => _action('retry'),
                          child: Text(
                            session.calendarSyncStatus == 'drifted'
                                ? 'Apply saved booking to Google'
                                : 'Retry Calendar sync',
                          ),
                        ),
                      if (_role == 'center_head' &&
                          detail['error_code'] == 'GOOGLE_EVENT_REMOVED' &&
                          session.status == 'scheduled')
                        OutlinedButton(
                          onPressed: _busy ? null : () => _action('restore'),
                          child: const Text('Restore deleted Google event'),
                        ),
                    ],
                  ),
                  if (_role == 'parent') SessionActions(session: session),
                  const SizedBox(height: 20),
                  const Text(
                    'Calendar invitations and Meet readiness do not record attendance, clinical progress or payment.',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
