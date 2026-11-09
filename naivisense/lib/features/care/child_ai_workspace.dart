import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/services/error_handler_service.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/parent/providers/parent_provider.dart';
import '../../features/therapist/providers/therapist_provider.dart';
import '../../shared/widgets/child_ai_picker.dart';

/// Each role receives its existing authorized directory; the server rechecks
/// child access when opening a conversation and on every request.
class ChildAiWorkspace extends ConsumerWidget {
  final bool clinical;
  const ChildAiWorkspace({super.key, required this.clinical});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final children = clinical
        ? ref.watch(therapistChildrenProvider)
        : ref.watch(parentChildrenProvider);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('AI Workspace'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Start with a child',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        clinical
                            ? 'Choose an assigned child for clinical support. Suggestions require clinician review.'
                            : 'Choose your child for help understanding their published care plan and home practice.',
                      ),
                      const SizedBox(height: 20),
                      children.when(
                        loading: () => const LinearProgressIndicator(
                          semanticsLabel: 'Loading children',
                        ),
                        error: (error, _) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(ErrorHandlerService.handle(error).message),
                            TextButton(
                              onPressed: () {
                                if (clinical) {
                                  ref.invalidate(therapistChildrenProvider);
                                } else {
                                  ref.invalidate(parentChildrenProvider);
                                }
                              },
                              child: const Text('Retry child list'),
                            ),
                          ],
                        ),
                        data: (items) => items.isEmpty
                            ? const Text(
                                'No children are available for your account yet.',
                              )
                            : ChildAiPicker(
                                key: ValueKey(
                                  ref.watch(authProvider).valueOrNull?.user?.id,
                                ),
                                children: items,
                                clinical: clinical,
                              ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'AI access and availability are checked for each request. You can continue using care plans and session records when AI is unavailable.',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
