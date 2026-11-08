import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/sessions/session_hub.dart';
import 'child_ai_workspace.dart';

class CareWorkspace extends ConsumerWidget {
  final Widget home;
  final bool clinical;
  const CareWorkspace({super.key, required this.home, required this.clinical});
  @override
  Widget build(BuildContext context, WidgetRef ref) => _CareNavigation(
    key: ValueKey('${ref.watch(authProvider).valueOrNull?.user?.id}/$clinical'),
    home: home,
    clinical: clinical,
  );
}

class _CareNavigation extends StatefulWidget {
  final Widget home;
  final bool clinical;
  const _CareNavigation({
    super.key,
    required this.home,
    required this.clinical,
  });
  @override
  State<_CareNavigation> createState() => _CareNavigationState();
}

class _CareNavigationState extends State<_CareNavigation> {
  int _selected = 0;
  final _visited = <int>{0};
  void _select(int value) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _selected = value;
      _visited.add(value);
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _selected == 0,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) _select(0);
    },
    child: Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          for (final index in _visited)
            Offstage(
              offstage: index != _selected,
              child: TickerMode(
                enabled: index == _selected,
                child: switch (index) {
                  0 => widget.home,
                  1 => ChildAiWorkspace(clinical: widget.clinical),
                  _ => const SessionHub(feedbackOnly: true, embedded: true),
                },
              ),
            ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        height: MediaQuery.textScalerOf(context).scale(1) > 1.3 ? 104 : 80,
        selectedIndex: _selected,
        onDestinationSelected: _select,
        backgroundColor: AppColors.surface,
        indicatorColor:
            (widget.clinical ? AppColors.primaryBlue : AppColors.mintGreen)
                .withValues(alpha: .12),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome),
            label: 'AI Workspace',
          ),
          NavigationDestination(
            icon: const Icon(Icons.rate_review_outlined),
            selectedIcon: const Icon(Icons.rate_review),
            label: widget.clinical ? 'Reviews' : 'Feedback',
          ),
        ],
      ),
    ),
  );
}
