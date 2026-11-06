import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/auth_provider.dart';

/// Contains no account details and never restores cached clinical screens.
class SessionRecoveryScreen extends ConsumerWidget {
  const SessionRecoveryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authProvider);
    final auth = state.valueOrNull;
    final pending = auth?.status == AuthStatus.signOutPending;
    final busy =
        state.isLoading ||
        auth?.loading == true ||
        auth?.status == AuthStatus.unknown;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    pending ? Icons.lock_outline : Icons.cloud_off_outlined,
                    size: 40,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    pending
                        ? 'Account screens locked'
                        : 'Checking your session',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      auth?.error ??
                          (pending
                              ? 'Finish signing out on the server before using this app again.'
                              : 'Your saved session has not been verified. No account data is shown.'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (busy)
                    const CircularProgressIndicator(
                      semanticsLabel: 'Checking session',
                    )
                  else ...[
                    FilledButton(
                      onPressed: () {
                        if (pending) {
                          ref.read(authProvider.notifier).logout();
                        } else {
                          ref.invalidate(authProvider);
                        }
                      },
                      child: Text(
                        pending ? 'Retry sign-out' : 'Retry session check',
                      ),
                    ),
                    if (!pending)
                      TextButton(
                        onPressed: () =>
                            ref.read(authProvider.notifier).logout(),
                        child: const Text('Sign out'),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
