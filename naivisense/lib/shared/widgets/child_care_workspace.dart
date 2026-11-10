import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/child.dart';

/// A fixed child identity and one scroll owner per tab. Unvisited tabs never
/// build their provider consumers. Tab scroll positions survive switching.
class ChildCareWorkspace extends StatefulWidget {
  final ChildModel child;
  final LinearGradient gradient;
  final int initialTab;
  final Future<void> Function(int tab) onRefresh;
  final Widget Function(BuildContext context, int tab) tabBuilder;
  final VoidCallback onAi;
  final VoidCallback? onAlert;
  const ChildCareWorkspace({
    super.key,
    required this.child,
    required this.gradient,
    required this.onRefresh,
    required this.tabBuilder,
    required this.onAi,
    this.onAlert,
    this.initialTab = 0,
  });
  @override
  State<ChildCareWorkspace> createState() => _ChildCareWorkspaceState();
}

class _ChildCareWorkspaceState extends State<ChildCareWorkspace>
    with SingleTickerProviderStateMixin {
  late final TabController _controller;
  bool _refreshing = false;
  @override
  void initState() {
    super.initState();
    final initial = widget.initialTab.clamp(0, 3);
    _controller = TabController(length: 4, vsync: this, initialIndex: initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _refresh(int tab) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await widget.onRefresh(tab);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  void _showDetails() {
    final child = widget.child;
    Widget details(BuildContext context) => SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(child.name, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Text('${child.ageYears} years · ${child.severity}'),
          const SizedBox(height: 12),
          Text(
            child.diagnosis.isEmpty
                ? 'No diagnoses recorded'
                : child.diagnosis.join(', '),
          ),
          if (child.medical != null) ...[
            const SizedBox(height: 16),
            const Text(
              'Reported safety information',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            for (final entry in const {
              'seizures': 'Seizures',
              'choking_risk': 'Choking / swallowing difficulty',
              'behavioural_risk': 'Behavioural safety risk',
            }.entries)
              Text(
                '${entry.value}: ${child.medical![entry.key] is! bool
                    ? 'Not recorded'
                    : child.medical![entry.key] == true
                    ? 'Yes, reported'
                    : 'No, reported'}',
              ),
            Text(
              'Allergies: ${!child.medical!.containsKey('allergies')
                  ? 'Not recorded'
                  : (child.medical!['allergies'] as List? ?? []).isEmpty
                  ? 'None reported'
                  : (child.medical!['allergies'] as List).join(', ')}',
            ),
          ],
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ),
        ],
      ),
    );
    if (MediaQuery.sizeOf(context).width >= 600) {
      showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          child: SizedBox(
            width: 520,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .8,
              ),
              child: details(context),
            ),
          ),
        ),
      );
    } else {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: SizedBox(
            width: double.infinity,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .8,
              ),
              child: details(context),
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          Container(
            decoration: BoxDecoration(gradient: widget.gradient),
            child: SafeArea(
              bottom: false,
              child: Row(
                children: [
                  const BackButton(color: Colors.white),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            child.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${child.ageYears} years · ${child.severity}',
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh child records',
                    onPressed: _refreshing
                        ? null
                        : () => _refresh(_controller.index),
                    icon: const Icon(Icons.refresh, color: Colors.white),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Child actions',
                    icon: const Icon(Icons.more_vert, color: Colors.white),
                    onSelected: (action) {
                      switch (action) {
                        case 'ai':
                          widget.onAi();
                        case 'alert':
                          widget.onAlert?.call();
                        case 'details':
                          _showDetails();
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'ai',
                        child: Text('Child AI chat'),
                      ),
                      if (widget.onAlert != null)
                        const PopupMenuItem(
                          value: 'alert',
                          child: Text('Raise an alert'),
                        ),
                      const PopupMenuItem(
                        value: 'details',
                        child: Text('Child details'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Material(
            color: AppColors.surface,
            child: TabBar(
              controller: _controller,
              isScrollable: largeText,
              labelColor: widget.gradient.colors.last,
              indicatorColor: widget.gradient.colors.last,
              tabs: const [
                Tab(text: 'Today'),
                Tab(text: 'Progress'),
                Tab(text: 'Plan'),
                Tab(text: 'History'),
              ],
            ),
          ),
          if (_refreshing)
            const LinearProgressIndicator(
              semanticsLabel: 'Refreshing child records',
            ),
          Expanded(
            child: TabBarView(
              controller: _controller,
              children: [
                for (var index = 0; index < 4; index++)
                  _CareTab(
                    key: ValueKey('${child.id}/$index'),
                    refresh: () => _refresh(index),
                    builder: (context) => widget.tabBuilder(context, index),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CareTab extends StatefulWidget {
  final WidgetBuilder builder;
  final Future<void> Function() refresh;
  const _CareTab({super.key, required this.builder, required this.refresh});
  @override
  State<_CareTab> createState() => _CareTabState();
}

class _CareTabState extends State<_CareTab> with AutomaticKeepAliveClientMixin {
  final _scroll = ScrollController();
  bool _showTop = false;
  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final show = _scroll.offset > 600;
      if (show != _showTop && mounted) setState(() => _showTop = show);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Stack(
      children: [
        Positioned.fill(
          child: RefreshIndicator(
            onRefresh: widget.refresh,
            child: SingleChildScrollView(
              controller: _scroll,
              key: PageStorageKey(widget.key),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.all(
                MediaQuery.sizeOf(context).width < 600 ? 16 : 28,
              ),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 56),
                child: widget.builder(context),
              ),
            ),
          ),
        ),
        if (_showTop)
          Positioned(
            right: 16,
            bottom: 12,
            child: IconButton.filledTonal(
              tooltip: 'Back to top',
              icon: const Icon(Icons.vertical_align_top),
              onPressed: () {
                if (MediaQuery.disableAnimationsOf(context)) {
                  _scroll.jumpTo(0);
                } else {
                  _scroll.animateTo(
                    0,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                  );
                }
              },
            ),
          ),
      ],
    );
  }
}
