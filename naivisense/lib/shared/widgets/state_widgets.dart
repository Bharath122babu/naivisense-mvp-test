import 'package:flutter/material.dart';
import 'app_button.dart';

class LoadingWidget extends StatelessWidget {
  const LoadingWidget({super.key});

  @override
  Widget build(BuildContext context) => const _StateContent(
    children: [
      CircularProgressIndicator(semanticsLabel: 'Loading content'),
      SizedBox(height: 16),
      Text('Loading...', textAlign: TextAlign.center),
    ],
  );
}

class ErrorWidget extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  const ErrorWidget({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) => _StateContent(
    children: [
      ExcludeSemantics(
        child: Icon(
          Icons.error_outline,
          size: 40,
          color: Theme.of(context).colorScheme.error,
        ),
      ),
      const SizedBox(height: 16),
      Semantics(
        liveRegion: true,
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
      if (onRetry != null) ...[
        const SizedBox(height: 20),
        AppButton(label: 'Retry', onPressed: onRetry),
      ],
    ],
  );
}

class EmptyWidget extends StatelessWidget {
  final String message;
  final IconData? icon;
  const EmptyWidget({super.key, required this.message, this.icon});

  @override
  Widget build(BuildContext context) => _StateContent(
    children: [
      ExcludeSemantics(
        child: Icon(
          icon ?? Icons.inbox_outlined,
          size: 40,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 16),
      Text(
        message,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    ],
  );
}

/// Long errors and large text remain reachable in short panes and sheets.
class _StateContent extends StatelessWidget {
  final List<Widget> children;
  const _StateContent({required this.children});

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    ),
  );
}
