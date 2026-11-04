import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/child.dart';
import '../../../data/repositories/chatbot_repository.dart';
import '../../../data/services/error_handler_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../../parent/screens/chatbot_screen.dart';
import '../../sessions/session_hub.dart';
import '../providers/center_head_provider.dart';
import '../widgets/google_calendar_card.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'reference_jobs_screen.dart';
import 'verification_queue_screen.dart';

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
                    : _ChildAiPicker(children: items),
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

class _ChildAiPicker extends StatefulWidget {
  final List<ChildModel> children;
  const _ChildAiPicker({required this.children});
  @override
  State<_ChildAiPicker> createState() => _ChildAiPickerState();
}

class _ChildAiPickerState extends State<_ChildAiPicker> {
  ChildModel? _selected;
  @override
  Widget build(BuildContext context) {
    final valid =
        _selected != null && widget.children.any((c) => c.id == _selected!.id);
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Autocomplete<ChildModel>(
            displayStringForOption: (child) => child.name,
            optionsBuilder: (value) {
              final query = value.text.trim().toLowerCase();
              return widget.children
                  .where(
                    (child) =>
                        child.name.toLowerCase().contains(query) ||
                        (child.parentName?.toLowerCase().contains(query) ??
                            false),
                  )
                  .take(30);
            },
            onSelected: (child) => setState(() => _selected = child),
            fieldViewBuilder: (context, controller, focus, submit) =>
                TextFormField(
                  controller: controller,
                  focusNode: focus,
                  decoration: const InputDecoration(
                    labelText: 'Find a child',
                    hintText: 'Search child or parent name',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (_) => setState(() => _selected = null),
                  onFieldSubmitted: (_) => submit(),
                ),
            optionsViewBuilder: (context, select, options) {
              final items = options.toList();
              return Align(
                alignment: Alignment.topLeft,
                child: Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                    width: constraints.maxWidth,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final child = items[index];
                          return ListTile(
                            selected:
                                AutocompleteHighlightedOption.of(context) ==
                                index,
                            title: Text(child.name),
                            subtitle: Text(
                              child.parentName ?? '${child.ageYears} years',
                            ),
                            onTap: () => select(child),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: valid
                ? () {
                    FocusScope.of(context).unfocus();
                    final child = widget.children.firstWhere(
                      (c) => c.id == _selected!.id,
                    );
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ChatbotScreen(initialChild: child, clinical: true),
                      ),
                    );
                  }
                : null,
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text('Open child AI chat'),
          ),
        ],
      ),
    );
  }
}

class CentreMorePage extends ConsumerWidget {
  const CentreMorePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => CentreWorkspacePage(
    title: 'More',
    subtitle: 'Follow-ups, centre administration and your account.',
    icon: Icons.grid_view_outlined,
    children: [
      _WorkspacePanel(
        child: Column(
          children: [
            _WorkspaceLink(
              icon: Icons.rate_review_outlined,
              title: 'Session feedback & follow-up',
              subtitle: 'Parent feedback, change requests and next actions.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SessionHub()),
              ),
            ),
            const Divider(),
            _WorkspaceLink(
              icon: Icons.notifications_outlined,
              title: 'Notifications',
              subtitle: 'Messages and updates for your centre.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const NotificationsScreen(),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      _WorkspacePanel(
        child: Column(
          children: [
            _WorkspaceLink(
              icon: Icons.calendar_month_outlined,
              title: 'Calendar',
              subtitle: 'Manage your Google Calendar connection.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const GoogleCalendarScreen(),
                ),
              ),
            ),
            _WorkspaceLink(
              icon: Icons.payments_outlined,
              title: 'Payments',
              subtitle: 'Payment records and outstanding balances.',
              onTap: () => context.push('/center-head/payments'),
            ),
            _WorkspaceLink(
              icon: Icons.fact_check_outlined,
              title: 'Verification queue',
              subtitle: 'Review submitted care evidence.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const VerificationQueueScreen(),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      _WorkspacePanel(
        child: Column(
          children: [
            _WorkspaceLink(
              icon: Icons.person_outline,
              title: 'My profile',
              subtitle: 'Your centre-head account details.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CenterHeadProfileScreen(),
                ),
              ),
            ),
            _WorkspaceLink(
              icon: Icons.settings_outlined,
              title: 'Settings',
              subtitle: 'Centre preferences and account security.',
              onTap: () => context.push('/center-head/settings'),
            ),
            const Divider(),
            _WorkspaceLink(
              icon: Icons.logout,
              title: 'Sign out',
              subtitle: 'Securely finish this session.',
              onTap: () => ref.read(authProvider.notifier).logout(),
            ),
          ],
        ),
      ),
    ],
  );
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

class _WorkspaceLink extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  const _WorkspaceLink({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: AppColors.primaryBlue),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}
