import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/chatbot_repository.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../shared/widgets/child_ai_picker.dart';
import '../providers/center_head_provider.dart';
import 'reference_jobs_screen.dart';

final centreAiStatusProvider = FutureProvider.autoDispose<Map<String, dynamic>>(
  (ref) => ref.read(chatbotRepositoryProvider).status(),
);

class CentreAiWorkspace extends ConsumerWidget {
  const CentreAiWorkspace({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final children = ref.watch(centerChildrenProvider);
    final status = ref.watch(centreAiStatusProvider);
    return CentreWorkspacePage(
      title: 'AI Workspace',
      subtitle: 'Child-focused support and your centre’s reference library.',
      icon: Icons.auto_awesome_outlined,
      children: [
        _WorkspacePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Start with a child',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Choose a child to open their clinical AI conversation. Responses use the records you are allowed to access.',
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
                      onPressed: () => ref.invalidate(centerChildrenProvider),
                      child: const Text('Retry child list'),
                    ),
                  ],
                ),
                data: (items) => items.isEmpty
                    ? const Text(
                        'Enrol a child from Home to start a child-specific conversation.',
                      )
                    : ChildAiPicker(children: items, clinical: true),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _WorkspacePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _PanelHeading(
                icon: Icons.menu_book_outlined,
                title: 'Reference library',
              ),
              const SizedBox(height: 8),
              const Text(
                'Add reviewed reference material and check processing progress. Keep clinical and caregiver guidance in the right audience.',
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ReferenceJobsScreen(),
                  ),
                ),
                icon: const Icon(Icons.library_books_outlined),
                label: const Text('Manage references'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _WorkspacePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _PanelHeading(
                icon: Icons.cloud_outlined,
                title: 'AI availability',
              ),
              const SizedBox(height: 8),
              status.when(
                loading: () => const Text('Checking the AI service…'),
                error: (error, _) =>
                    Text(ErrorHandlerService.handle(error).message),
                data: (value) => Text(
                  value['configured'] == true &&
                          value['clinical_tasks_enabled'] == true
                      ? 'The service is configured. Each request checks access and availability.'
                      : 'AI assistance is currently unavailable. You can continue managing care manually.',
                ),
              ),
              TextButton.icon(
                onPressed: () => ref.invalidate(centreAiStatusProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('Check again'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class CentreWorkspacePage extends StatelessWidget {
  final String title, subtitle;
  final IconData icon;
  final List<Widget> children;
  const CentreWorkspacePage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.children,
  });
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(
          padding: const EdgeInsets.all(20),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Icon(icon, color: AppColors.primaryBlue, size: 28),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(subtitle, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 24),
            ...children,
          ],
        ),
      ),
    ),
  );
}

class _WorkspacePanel extends StatelessWidget {
  final Widget child;
  const _WorkspacePanel({required this.child});
  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: AppColors.divider),
    ),
    child: Padding(padding: const EdgeInsets.all(20), child: child),
  );
}

class _PanelHeading extends StatelessWidget {
  final IconData icon;
  final String title;
  const _PanelHeading({required this.icon, required this.title});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: AppColors.primaryBlue),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    ],
  );
}
