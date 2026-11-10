import 'package:flutter/material.dart';

class FormErrorSummary extends StatelessWidget {
  final String message;
  final VoidCallback onReview;
  const FormErrorSummary({
    super.key,
    required this.message,
    required this.onReview,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
          ),
          TextButton.icon(
            onPressed: onReview,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Review fields'),
          ),
        ],
      ),
    ),
  );
}
