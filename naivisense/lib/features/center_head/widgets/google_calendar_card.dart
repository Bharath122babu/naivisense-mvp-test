import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../data/repositories/google_calendar_repository.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../shared/widgets/app_toast.dart';

class GoogleCalendarScreen extends StatelessWidget {
  final String? outcome;
  const GoogleCalendarScreen({super.key, this.outcome});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Google Calendar')),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: GoogleCalendarCard(outcome: outcome),
    ),
  );
}

class GoogleCalendarCard extends ConsumerStatefulWidget {
  final String? outcome;
  const GoogleCalendarCard({super.key, this.outcome});
  @override
  ConsumerState<GoogleCalendarCard> createState() => _GoogleCalendarCardState();
}

class _GoogleCalendarCardState extends ConsumerState<GoogleCalendarCard>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _status;
  String? _error;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final status = await ref.read(googleCalendarRepositoryProvider).status();
      if (mounted) setState(() => _status = status);
    } catch (e) {
      if (mounted) {
        setState(() => _error = ErrorHandlerService.handle(e).message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connect() async {
    setState(() => _busy = true);
    try {
      final url = await ref
          .read(googleCalendarRepositoryProvider)
          .getGoogleAuthUrl();
      final uri = Uri.parse(url);
      if (uri.scheme != 'https' || uri.host != 'accounts.google.com') {
        throw const AppException('Google connection URL is invalid.');
      }
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw const AppException('Could not open Google. Please try again.');
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, ErrorHandlerService.handle(e).message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _action({required bool disconnect}) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          disconnect
              ? 'Disconnect Google Calendar?'
              : 'Sync upcoming appointments?',
        ),
        content: Text(
          disconnect
              ? 'Stop centre scheduling access to this Google Calendar. Existing events remain in Google Calendar.'
              : 'Send generic appointment invitations to the current family and clinician. Online appointments include Meet; offline appointments are exported only when enabled. No clinical notes or diagnoses are sent.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(disconnect ? 'Disconnect' : 'Sync'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final repository = ref.read(googleCalendarRepositoryProvider);
      if (disconnect) {
        final revoked = await repository.disconnect();
        if (mounted && !revoked) {
          AppToast.showError(
            context,
            'Disconnected here. Google could not confirm revocation; remove access in your Google Account settings.',
          );
        }
      } else {
        final count = await repository.syncUpcoming();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '$count appointments queued for Calendar review. Queued does not mean synchronized.',
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, ErrorHandlerService.handle(e).message);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _load();
      }
    }
  }

  Future<void> _offlinePreference(bool value) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          value
              ? 'Export offline appointments?'
              : 'Stop exporting offline appointments?',
        ),
        content: Text(
          value
              ? 'Google will receive generic invitations with locations for upcoming offline bookings. Current family and clinician email addresses are recipients. No clinical notes are shared.'
              : 'Managed offline events will be removed from Google. The appointments remain in NaiviSense.',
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
      await ref.read(googleCalendarRepositoryProvider).setOfflineExport(value);
    } catch (error) {
      if (mounted)
        AppToast.showError(context, ErrorHandlerService.handle(error).message);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _load();
      }
    }
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    try {
      final count = await ref
          .read(googleCalendarRepositoryProvider)
          .checkUpcoming();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$count managed events queued for a read-only Google check.',
            ),
          ),
        );
    } catch (error) {
      if (mounted)
        AppToast.showError(context, ErrorHandlerService.handle(error).message);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _load();
      }
    }
  }

  Future<void> _retainOldEvents() async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Leave old events in their original account?'),
        content: const Text(
          'The disconnected account keeps its existing events and invitations. NaiviSense will stop managing those copies. Connecting another account and syncing can send new invitations and create additional copies. App bookings and clinical records stay saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Retain old copies and allow account switch'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(googleCalendarRepositoryProvider).retainOldEvents();
    } catch (error) {
      if (mounted)
        AppToast.showError(context, ErrorHandlerService.handle(error).message);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _load();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final connected = _status?['connected'] == true;
    final configured = _status?['configured'] == true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Google Calendar',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            if (widget.outcome != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(switch (widget.outcome) {
                  'connected' =>
                    'Google account connected. Review the settings below before syncing appointments.',
                  'cancelled' =>
                    'Connection cancelled. Your appointments are unchanged.',
                  'permission_required' =>
                    'Calendar event access was not granted. Reconnect and approve the requested permission.',
                  'account_change_blocked' =>
                    'Reconnect the original Google account. Resolve its existing events before switching accounts.',
                  _ =>
                    'Google could not connect. Start again from this screen.',
                }),
              ),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Text(_error!)
            else if (_status != null) ...[
              Text(
                connected
                    ? 'Connected${_status!['email'] == null ? '' : ' · ${_status!['email']}'}'
                    : configured
                    ? 'Calendar is not connected yet.'
                    : 'Calendar setup is required on the server.',
              ),
              const SizedBox(height: 8),
              const Text(
                'NaiviSense owns the appointment schedule. Google receives a managed copy in the connected primary calendar. Offline appointments always work without Google.',
              ),
              const SizedBox(height: 12),
              if (!connected)
                FilledButton(
                  onPressed: _busy || !configured ? null : _connect,
                  child: const Text('Connect Google Calendar'),
                ),
              if (!connected && _status!['state'] == 'disconnected')
                TextButton(
                  onPressed: _busy ? null : _retainOldEvents,
                  child: const Text(
                    'Resolve old events before switching accounts',
                  ),
                ),
              if (_status!['last_success_at'] != null)
                Text(
                  'Last successful provider sync: ${_status!['last_success_at']}',
                )
              else
                const Text(
                  'No successful Calendar delivery has been recorded yet.',
                ),
              if (_status!['counts'] is Map)
                Text(
                  'Appointment sync states: ${(_status!['counts'] as Map).entries.map((entry) => '${entry.key}: ${entry.value}').join(' · ')}',
                ),
              if (connected) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Export offline appointments too'),
                  subtitle: const Text(
                    'Includes location and invitations, without a Meet link. Turning this off removes managed offline events from Google; app bookings stay saved.',
                  ),
                  value: _status!['sync_offline'] == true,
                  onChanged: _busy ? null : _offlinePreference,
                ),
                TextButton(
                  onPressed: _busy ? null : _check,
                  child: const Text('Check Google for external changes'),
                ),
                FilledButton(
                  onPressed: _busy ? null : () => _action(disconnect: false),
                  child: const Text('Sync upcoming appointments'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _action(disconnect: true),
                  child: const Text('Disconnect'),
                ),
              ],
            ],
            TextButton(
              onPressed: _busy ? null : _load,
              child: Text(_error == null ? 'Refresh connection' : 'Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
