import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../data/services/api_service.dart';
import '../../data/services/error_handler_service.dart';
import 'app_toast.dart';

/// Recheck current authorization and booking state before using a saved link.
Future<void> openSessionMeeting(BuildContext context, String sessionId) async {
  try {
    final api = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(apiServiceProvider);
    final response = await api.get('/sessions/$sessionId/calendar-detail');
    if (!context.mounted) return;
    final data = response.data as Map;
    final uri = Uri.tryParse(data['meeting_link'] as String? ?? '');
    if (data['mode'] != 'online' ||
        data['status'] != 'scheduled' ||
        data['calendar_sync_status'] != 'synced' ||
        uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'meet.google.com' ||
        uri.userInfo.isNotEmpty) {
      AppToast.showError(
        context,
        'Meet is not ready. Refresh the appointment or contact your centre.',
      );
      return;
    }
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        context.mounted)
      AppToast.showError(context, 'Could not open Google Meet.');
  } catch (error) {
    if (context.mounted)
      AppToast.showError(context, ErrorHandlerService.handle(error).message);
  }
}
