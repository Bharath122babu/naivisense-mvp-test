import 'package:naivisense/core/utils/appointment_time.dart';
import 'package:flutter/material.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/data/models/session.dart';

class SessionNotesHeader extends StatelessWidget {
  const SessionNotesHeader({
    super.key,
    required this.childName,
    required this.session,
  });

  final String childName;
  final SessionModel session;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.surface,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.primaryBlue.withValues(alpha: .12),
                child: Text(
                  childName.trim().isEmpty ? '?' : childName[0].toUpperCase(),
                  style: const TextStyle(
                    color: AppColors.primaryBlue,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  toTitleCase(childName),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${session.typeLabel} · ${appointmentDate(session.centerScheduledAt ?? session.scheduledAt)} · ${appointmentTime(session.centerScheduledAt ?? session.scheduledAt)} · ${session.durationMin} min',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          Text(
            session.mode == 'online' ? 'Online' : 'In-Person',
            style: const TextStyle(
              color: AppColors.mintGreen,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
