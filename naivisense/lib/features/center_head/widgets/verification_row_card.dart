import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/repositories/verification_repository.dart';
import '../../../data/services/media_service.dart';
import '../../../data/services/error_handler_service.dart';
import '../providers/verification_provider.dart';

class VerificationRowCard extends ConsumerStatefulWidget {
  final VerificationItem item;
  final String childName;
  const VerificationRowCard({
    super.key,
    required this.item,
    required this.childName,
  });
  @override
  ConsumerState<VerificationRowCard> createState() => _VerificationRowState();
}

class _VerificationRowState extends ConsumerState<VerificationRowCard> {
  final _remarks = TextEditingController();
  bool _saving = false;
  bool _showEvidence = false;
  String? _error;
  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _resolve(String status) async {
    if (_saving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          status == 'approved'
              ? 'Approve this submission?'
              : 'Reject this submission?',
        ),
        content: Text(
          '${widget.childName}\n${widget.item.submission['title'] ?? widget.item.typeLabel}\n${widget.item.submission['occurrence_date'] ?? ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm decision'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(verificationRepositoryProvider)
          .verify(
            logId: widget.item.logId,
            status: status,
            remarks: _remarks.text,
          );
      ref.invalidate(verificationListProvider);
    } catch (error) {
      if (mounted)
        setState(() => _error = ErrorHandlerService.handle(error).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final detail = item.submission;
    final instructions = detail['instructions'];
    final evidence = detail['evidence_url'] as String?;
    return Card(
      child: ExpansionTile(
        key: PageStorageKey('verification-card/${item.id}'),
        title: Text(widget.childName),
        subtitle: Text(
          '${item.typeLabel} · ${detail['title'] ?? 'Submission details unavailable'}\n${detail['occurrence_date'] ?? item.createdAt.toIso8601String().split('T').first}',
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        childrenPadding: const EdgeInsets.all(16),
        children: [
          if (detail.isEmpty)
            const Text(
              'Refresh this queue to load the record before reviewing it.',
            ),
          if (detail['status'] != null)
            Text('Reported status: ${detail['status']}'),
          if (detail['session_at'] != null)
            Text('Session: ${detail['session_at']}'),
          if (detail['notes'] != null &&
              detail['notes'].toString().trim().isNotEmpty)
            Text('Caregiver note: ${detail['notes']}'),
          if (instructions is List)
            ...instructions.map((text) => Text('• $text'))
          else if (instructions is String && instructions.isNotEmpty)
            Text(instructions),
          if (evidence != null) ...[
            TextButton.icon(
              onPressed: () => setState(() => _showEvidence = !_showEvidence),
              icon: const Icon(Icons.image_outlined),
              label: const Text('View submitted evidence'),
            ),
            if (_showEvidence)
              Image.network(
                absoluteMediaUrl(evidence),
                height: 240,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Text(
                  'Evidence could not load. Refresh the queue to renew its access link.',
                ),
              ),
          ],
          if (item.isPending) ...[
            const SizedBox(height: 12),
            TextField(
              key: PageStorageKey('verification-remarks/${item.id}'),
              controller: _remarks,
              enabled: !_saving,
              maxLength: 5000,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Review remarks'),
            ),
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: _saving || detail.isEmpty
                      ? null
                      : () => _resolve('rejected'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(120, 48),
                  ),
                  child: const Text('Reject'),
                ),
                FilledButton(
                  onPressed: _saving || detail.isEmpty
                      ? null
                      : () => _resolve('approved'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(120, 48),
                  ),
                  child: Text(_saving ? 'Saving…' : 'Approve'),
                ),
              ],
            ),
          ] else ...[
            Text('Decision: ${item.status}'),
            if (item.remarks != null) Text(item.remarks!),
          ],
        ],
      ),
    );
  }
}
