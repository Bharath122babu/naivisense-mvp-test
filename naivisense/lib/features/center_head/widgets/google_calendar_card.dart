import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../data/repositories/google_calendar_repository.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../shared/widgets/app_toast.dart';

class GoogleCalendarScreen extends StatelessWidget {
  const GoogleCalendarScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Google Calendar')),
    body: const SingleChildScrollView(
      padding: EdgeInsets.all(16),
      child: GoogleCalendarCard(),
    ),
  );
}

class GoogleCalendarCard extends ConsumerStatefulWidget {
  const GoogleCalendarCard({super.key});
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
              : 'Sync upcoming online sessions?',
        ),
        content: Text(
          disconnect
              ? 'Stop centre scheduling access to this Google Calendar. Existing events remain in Google Calendar.'
              : 'Create or update upcoming online session events and Google Meet links in the connected primary calendar.',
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
              content: Text('$count online sessions queued for Calendar sync.'),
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
                'The centre account manages online therapy events and Meet links in its primary Google calendar.',
              ),
              const SizedBox(height: 12),
              if (!connected)
                FilledButton(
                  onPressed: _busy || !configured ? null : _connect,
                  child: const Text('Connect Google Calendar'),
                ),
              if (connected) ...[
                FilledButton(
                  onPressed: _busy ? null : () => _action(disconnect: false),
                  child: const Text('Sync upcoming online sessions'),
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
