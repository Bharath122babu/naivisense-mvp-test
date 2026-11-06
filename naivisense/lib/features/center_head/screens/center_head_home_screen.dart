import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/providers/auth_provider.dart';
import '../../sessions/session_hub.dart';
import 'centre_overview_screen.dart';
import 'centre_workspace_pages.dart';

/// Destinations retain scroll/form state and are created only on first use.
class CenterHeadHomeScreen extends ConsumerWidget {
  const CenterHeadHomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => _CentreNavigation(
    key: ValueKey(ref.watch(authProvider).valueOrNull?.user?.id),
  );
}

class _CentreNavigation extends StatefulWidget {
  const _CentreNavigation({super.key});
  @override
  State<_CentreNavigation> createState() => _CentreNavigationState();
}

class _CentreNavigationState extends State<_CentreNavigation> {
  int _selected = 0;
  final _visited = <int>{0};
  void _select(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _selected = index;
      _visited.add(index);
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _selected == 0,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop && _selected != 0) _select(0);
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
                  0 => const CentreOverviewScreen(),
                  1 => const CentreAiWorkspace(),
                  _ => const SessionHub(feedbackOnly: true, embedded: true),
                },
              ),
            ),
        ],
      ),
      bottomNavigationBar: MediaQuery.sizeOf(context).width >= 1024
          ? null
          : DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.divider)),
              ),
              child: NavigationBar(
                selectedIndex: _selected,
                onDestinationSelected: _select,
                backgroundColor: AppColors.surface,
                indicatorColor: AppColors.primaryBlue.withValues(alpha: .12),
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home),
                    label: 'Home',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.auto_awesome_outlined),
                    selectedIcon: Icon(Icons.auto_awesome),
                    label: 'AI Workspace',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.rate_review_outlined),
                    selectedIcon: Icon(Icons.rate_review),
                    label: 'Reviews & Feedback',
                  ),
                ],
              ),
            ),
    ),
  );
}
