import '../../sessions/session_hub.dart';
import 'package:naivisense/shared/widgets/account_menu.dart';
import 'package:naivisense/shared/widgets/app_top_bar.dart';
import 'package:naivisense/shared/widgets/state_widgets.dart' as sw;
import 'package:naivisense/shared/widgets/section_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/child.dart';
import '../../../data/models/concern.dart';
import '../../../features/auth/providers/auth_provider.dart';
import '../providers/lead_therapist_provider.dart';

class LeadTherapistHomeScreen extends ConsumerWidget {
  const LeadTherapistHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).valueOrNull?.user;
    final children = ref.watch(ltChildrenProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Responsive breakpoints
        final isMobile = constraints.maxWidth < 600;

        final horizontalPadding = isMobile ? 16.0 : 24.0;
        final sectionSpacing = isMobile ? 12.0 : 16.0;

        Widget body = NaiviRefreshIndicator(
          onRefresh: () async {
            ref.invalidate(ltAllOpenConcernsProvider);
            ref.invalidate(ltChildrenProvider);
            await Future.wait(
              [
                ref.read(ltChildrenProvider.future),
                ref.read(ltAllOpenConcernsProvider.future),
              ].map(
                (read) => read.then<void>(
                  (_) {},
                  onError: (Object _, StackTrace _) {},
                ),
              ),
            );
          },
          child: children.when(
            skipLoadingOnReload: true,
            loading: () => const SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: sw.ChildGridSkeleton(count: 3),
            ),
            error: (e, _) => sw.AppErrorState.fromException(
              e,
              onRetry: () => ref.invalidate(ltChildrenProvider),
            ),
            data: (list) {
              if (list.isEmpty) {
                return sw.AppEmptyState.noChildren(
                  onAction: () => ref.invalidate(ltChildrenProvider),
                  actionLabel: 'Refresh Roster',
                );
              }

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(horizontalPadding),
                children: [
                  const Center(child: SessionHubButton()),
                  const SizedBox(height: 16),
                  const AppSectionHeader(
                    title: 'Concern Review Queue',
                    subtitle: 'Open therapist flags and clinical review requests',
                    icon: Icons.assignment_late_outlined,
                  ),
                  SizedBox(height: sectionSpacing),
                  ...list.map(
                    (c) => _ChildConcernCard(child: c, isMobile: isMobile),
                  ),
                ],
              );
            },
          ),
        );

        // Center and constrain content on tablet/desktop
        if (!isMobile) {
          body = Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: body,
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.background,
          resizeToAvoidBottomInset: true,
          appBar: AppTopBar(
            title: 'Lead Therapist Dashboard',
            subtitle: 'Hi, ${user?.name.split(' ').first ?? 'Lead Therapist'} · Care coordination',
            showBackButton: false,
          ),
          body: body,
          bottomNavigationBar: isMobile
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 8,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: NavigationBar(
                    selectedIndex: 0,
                    elevation: 0,
                    backgroundColor: Colors.transparent,
                    indicatorColor: AppColors.primaryBlue.withValues(alpha: 0.12),
                    onDestinationSelected: (index) {
                      if (index == 0) {
                        // Current Concerns Queue
                      } else if (index == 1) {
                        ref.invalidate(ltAllOpenConcernsProvider);
                        ref.invalidate(ltChildrenProvider);
                      }
                    },
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.assignment_late_outlined),
                        selectedIcon: Icon(Icons.assignment_late, color: AppColors.primaryBlue),
                        label: 'Concerns',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.refresh_rounded),
                        selectedIcon: Icon(Icons.refresh_rounded, color: AppColors.primaryBlue),
                        label: 'Refresh',
                      ),
                    ],
                  ),
                )
              : null,
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool isMobile;

  const _SectionHeader({
    required this.title,
    required this.icon,
    required this.isMobile,
  });

  @override
  Widget build(BuildContext context) {
    final fontSize = isMobile ? 16.0 : 18.0;
    final iconSize = isMobile ? 20.0 : 24.0;

    return Row(
      children: [
        Icon(icon, color: AppColors.primaryBlue, size: iconSize),
        SizedBox(width: isMobile ? 8 : 10),
        Expanded(
          child: Text(
            title,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _ChildConcernCard extends ConsumerWidget {
  final ChildModel child;
  final bool isMobile;

  const _ChildConcernCard({required this.child, required this.isMobile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final concerns = ref.watch(ltAllOpenConcernsProvider(child.id));

    return concerns.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => ListTile(
        title: Text('Could not load concerns for ${child.name}'),
        trailing: TextButton(
          onPressed: () => ref.invalidate(ltAllOpenConcernsProvider(child.id)),
          child: const Text('Retry'),
        ),
      ),
      data: (list) {
        if (list.isEmpty)
          return ListTile(title: Text('${child.name}: No open concerns'));

        final avatarRadius = isMobile ? 16.0 : 20.0;
        final avatarFontSize = isMobile ? 13.0 : 15.0;
        final nameFontSize = isMobile ? 14.0 : 16.0;

        return Container(
          margin: EdgeInsets.only(bottom: isMobile ? 12 : 16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  isMobile ? 14 : 18,
                  isMobile ? 12 : 16,
                  isMobile ? 14 : 18,
                  8,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: avatarRadius,
                      backgroundColor: AppColors.primaryBlue.withValues(
                        alpha: 0.12,
                      ),
                      child: Text(
                        child.name[0].toUpperCase(),
                        style: TextStyle(
                          color: AppColors.primaryBlue,
                          fontWeight: FontWeight.w700,
                          fontSize: avatarFontSize,
                        ),
                      ),
                    ),

                    SizedBox(width: isMobile ? 10 : 14),

                    // Prevent overflow on long names
                    Expanded(
                      child: Text(
                        child.name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: nameFontSize,
                        ),
                      ),
                    ),

                    SizedBox(width: 8),

                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: isMobile ? 8 : 10,
                        vertical: isMobile ? 2 : 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.softCoral.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${list.length} open',
                        style: TextStyle(
                          fontSize: isMobile ? 11 : 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.softCoral,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const Divider(height: 1),

              ...list.map(
                (c) => _ConcernRow(
                  key: ValueKey(c.id),
                  concern: c,
                  childId: child.id,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ConcernRow extends ConsumerStatefulWidget {
  final ConcernModel concern;
  final String childId;

  const _ConcernRow({super.key, required this.concern, required this.childId});

  @override
  ConsumerState<_ConcernRow> createState() => _ConcernRowState();
}

class _ConcernRowState extends ConsumerState<_ConcernRow> {
  final _resolutionCtrl = TextEditingController();
  bool _expanded = false;

  @override
  void dispose() {
    _resolutionCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(resolveConcernProvider);

    // Responsive breakpoints
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 600;

    // Responsive values
    final horizontalPadding = isMobile ? 14.0 : 18.0;
    final topPadding = isMobile ? 10.0 : 14.0;
    final iconSize = isMobile ? 15.0 : 18.0;
    final categoryFontSize = isMobile ? 10.0 : 11.0;
    final descriptionFontSize = isMobile ? 13.0 : 14.0;
    final buttonFontSize = isMobile ? 12.0 : 14.0;
    final buttonPaddingH = isMobile ? 14.0 : 18.0;
    final buttonPaddingV = isMobile ? 8.0 : 10.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        topPadding,
        horizontalPadding,
        4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.report_problem_outlined,
                  size: iconSize,
                  color: AppColors.softCoral,
                ),

                const SizedBox(width: 8),

                // Expanded prevents text overflow
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.concern.category.toUpperCase(),
                        style: TextStyle(
                          fontSize: categoryFontSize,
                          fontWeight: FontWeight.w600,
                          color: AppColors.softCoral,
                        ),
                      ),

                      Text(
                        widget.concern.description,
                        maxLines: _expanded ? null : 1,
                        overflow: _expanded ? null : TextOverflow.ellipsis,
                        style: TextStyle(fontSize: descriptionFontSize),
                      ),
                    ],
                  ),
                ),

                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: isMobile ? 16 : 18,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),

          if (_expanded) ...[
            const SizedBox(height: 8),

            // Responsive form field
            TextFormField(
              controller: _resolutionCtrl,
              decoration: const InputDecoration(
                hintText: 'Add guidance note...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              maxLines: 2,
              textInputAction: TextInputAction.done,
            ),

            const SizedBox(height: 8),

            // Prevent button overflow on smaller screens
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: state.loading
                    ? null
                    : () async {
                        if (_resolutionCtrl.text.trim().isEmpty) return;

                        final ok = await ref
                            .read(resolveConcernProvider.notifier)
                            .resolve(
                              widget.concern.id,
                              widget.childId,
                              _resolutionCtrl.text.trim(),
                            );

                        if (ok && mounted) {
                          setState(() => _expanded = false);
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.mintGreen,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: EdgeInsets.symmetric(
                    horizontal: buttonPaddingH,
                    vertical: buttonPaddingV,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text(
                  'Resolve',
                  style: TextStyle(fontSize: buttonFontSize),
                ),
              ),
            ),
          ],

          const SizedBox(height: 4),
        ],
      ),
    );
  }
}
