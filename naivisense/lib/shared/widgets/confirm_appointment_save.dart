import 'package:flutter/material.dart';
import '../../data/services/api_service.dart';

Future<bool> confirmAppointmentSave(
  BuildContext context,
  ApiService api, {
  required String childId,
  required String mode,
  String? therapistId,
  String? location,
  String? therapyType,
  String? scheduledLocal,
  int? durationMin,
  String? sessionId,
  bool changesMode = false,
}) async {
  final response = await api.get(
    '/sessions/calendar-booking-preview',
    params: {
      'child_id': childId,
      'mode': mode,
      if (therapyType != null) 'therapy_type': therapyType,
      if (scheduledLocal != null) 'scheduled_local': scheduledLocal,
      if (durationMin != null) 'duration_min': durationMin,
      if (sessionId != null) 'session_id': sessionId,
      if (therapistId != null) 'therapist_id': therapistId,
    },
  );
  if (!context.mounted) return false;
  final data = response.data as Map;
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(
            mode == 'online'
                ? 'Save online appointment?'
                : 'Save offline appointment?',
          ),
          content: Text(
            [
              mode == 'online'
                  ? 'Google Meet setup follows the saved booking.'
                  : 'Location: ${location?.isNotEmpty == true ? location : 'Confirm the room or location with your centre.'}',
              if (data['will_export'] == true)
                'Calendar organizer: ${data['organizer'] ?? 'connected centre account'}\nInvitation recipients: ${(data['recipients'] as List? ?? []).join(', ')}\nOnly generic appointment details${mode == 'offline' ? ' and location' : ''} are shared. No diagnosis or clinical notes are sent.'
              else
                mode == 'online'
                    ? 'Google is not connected. The appointment will be saved, with meeting setup required.'
                    : 'This appointment stays in NaiviSense without a Google event.',
              if (changesMode)
                'The previous mode’s Google copy and Meet status will be reconciled after saving. Previously shared links or emails cannot be recalled.',
            ].join('\n\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Continue editing'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save appointment'),
            ),
          ],
        ),
      ) ??
      false;
}
