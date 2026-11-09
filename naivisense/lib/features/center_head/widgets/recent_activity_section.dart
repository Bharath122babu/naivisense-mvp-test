import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/date_utils.dart';
import '../../../data/services/api_service.dart';
import '../../../data/services/resource_cache.dart';
import '../../../data/services/error_handler_service.dart';
import '../../sessions/session_hub.dart';

final centreRecentSessionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>(
      (ref) => resourceRead(
        ref,
        resource: 'sessions',
        load: () async {
          final response = await ref
              .read(apiServiceProvider)
              .get(
                '/sessions',
                params: {'limit': 5, 'offset': 0, 'recent': true},
              );
          return (response.data as List)
              .map((r) => Map<String, dynamic>.from(r as Map))
              .toList();
        },
      ),
    );

/// Real, bounded care activity, not a system audit trail.
class RecentActivitySection extends ConsumerWidget {
  final bool initiallyExpanded;
  const RecentActivitySection({super.key, this.initiallyExpanded = false});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(centreRecentSessionsProvider);
    return ExpansionTile(
      key: const PageStorageKey('centre-recent-activity'),
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: initiallyExpanded,
      title: const Text(
        'Recent Activity',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      subtitle: const Text(
        'Latest session record updates',
        style: TextStyle(fontSize: 12),
      ),
      children: [
        sessions.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Row(
            children: [
              Expanded(child: Text(ErrorHandlerService.handle(e).message)),
              IconButton(
                tooltip: 'Retry recent activity',
                onPressed: () => ref.invalidate(centreRecentSessionsProvider),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          data: (rows) => rows.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'No sessions recorded yet. New bookings and outcomes will appear here.',
                  ),
                )
              : Column(
                  children: [
                    for (final row in rows)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          row['status'] == 'completed'
                              ? Icons.check_circle_outline
                              : Icons.event_outlined,
                        ),
                        title: Text(
                          row['child_name'] as String? ?? 'Child session',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${row['status'] ?? 'scheduled'} · ${row['therapist_name'] ?? 'Clinician'}',
                        ),
                        trailing: Text(
                          _date(row['updated_at'] ?? row['scheduled_at']),
                          style: const TextStyle(fontSize: 11),
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SessionHub(
                              childId: row['child_id'] as String?,
                              initialTab: 3,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  String _date(dynamic value) {
    final d = DateTime.tryParse(value?.toString() ?? '');
    return d == null ? '' : AppDateUtils.formatDate(d.toLocal());
  }
}
