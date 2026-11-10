import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> showInvitationLink(
  BuildContext context,
  String link,
) => showDialog<void>(
  context: context,
  builder: (dialog) => AlertDialog(
    scrollable: true,
    title: const Text('Share the invitation'),
    content: SizedBox(
      width: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'The recipient chooses their own password. This link expires in seven days.',
          ),
          const SizedBox(height: 16),
          SelectableText(link),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(dialog),
        child: const Text('Done'),
      ),
      FilledButton.icon(
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: link));
          if (dialog.mounted)
            ScaffoldMessenger.of(dialog).showSnackBar(
              const SnackBar(content: Text('Invitation link copied')),
            );
        },
        icon: const Icon(Icons.copy),
        label: const Text('Copy invitation link'),
      ),
    ],
  ),
);
