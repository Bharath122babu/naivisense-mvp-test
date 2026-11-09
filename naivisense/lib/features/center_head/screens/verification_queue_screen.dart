import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import '../providers/center_head_provider.dart';
import '../providers/verification_provider.dart';
import '../widgets/verification_type_group.dart';

class VerificationQueueScreen extends ConsumerStatefulWidget {
  const VerificationQueueScreen({super.key});
  @override
  ConsumerState<VerificationQueueScreen> createState() =>
      _VerificationQueueState();
}

class _VerificationQueueState extends ConsumerState<VerificationQueueScreen> {
  String _query = '';
  String _type = 'all';
  bool _oldestFirst = true;

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(verificationListProvider);
    final children = ref.watch(centerChildrenProvider);
    String childName(String id) {
      for (final child in children.valueOrNull ?? []) {
        if (child.id == id) return child.name;
      }
      return 'Child ${id.length > 8 ? id.substring(0, 8) : id}';
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Verification Queue'),
        actions: [
          IconButton(
            tooltip: 'Refresh queue',
            onPressed: () {
              ref.invalidate(verificationListProvider);
              ref.invalidate(centerChildrenProvider);
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      TextField(
                        decoration: const InputDecoration(
                          labelText: 'Search by child or activity',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (value) =>
                            setState(() => _query = value.trim().toLowerCase()),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final entry in const {
                            'all': 'All',
                            'home': 'Home tasks',
                            'diet': 'Diet',
                            'attendance': 'Attendance',
                          }.entries)
                            ChoiceChip(
                              label: Text(entry.value),
                              selected: _type == entry.key,
                              onSelected: (_) =>
                                  setState(() => _type = entry.key),
                            ),
                          TextButton.icon(
                            onPressed: () =>
                                setState(() => _oldestFirst = !_oldestFirst),
                            icon: const Icon(Icons.sort),
                            label: Text(
                              _oldestFirst ? 'Oldest first' : 'Newest first',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: items.when(
                    loading: () => const sw.LoadingWidget(),
                    error: (error, _) => sw.ErrorWidget(
                      message: ErrorHandlerService.handle(error).message,
                      onRetry: () => ref.invalidate(verificationListProvider),
                    ),
                    data: (all) {
                      final rows =
                          all
                              .where(
                                (item) =>
                                    (_type == 'all' || item.logType == _type) &&
                                    '${childName(item.childId)} ${item.submission['title'] ?? ''}'
                                        .toLowerCase()
                                        .contains(_query),
                              )
                              .toList()
                            ..sort(
                              (a, b) => _oldestFirst
                                  ? a.createdAt.compareTo(b.createdAt)
                                  : b.createdAt.compareTo(a.createdAt),
                            );
                      return RefreshIndicator(
                        onRefresh: () async {
                          ref.invalidate(verificationListProvider);
                          await ref.read(verificationListProvider.future);
                        },
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final types = ['home', 'diet', 'attendance']
                                .where(
                                  (type) =>
                                      rows.any((row) => row.logType == type),
                                )
                                .toList();
                            Widget group(String type) => VerificationTypeGroup(
                              logType: type,
                              items: rows
                                  .where((row) => row.logType == type)
                                  .toList(),
                              childName: childName,
                              crossAxisCount:
                                  constraints.maxWidth >= 600 &&
                                      constraints.maxWidth < 1000
                                  ? 2
                                  : 1,
                            );
                            return ListView(
                              key: const PageStorageKey('verification-queue'),
                              physics: const AlwaysScrollableScrollPhysics(),
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Text(
                                    '${rows.length} matching submissions · ${all.length} pending',
                                  ),
                                ),
                                if (rows.isEmpty)
                                  sw.EmptyWidget(
                                    message: all.isEmpty
                                        ? 'No submissions to verify'
                                        : 'No matching submissions',
                                  )
                                else if (constraints.maxWidth >= 1000)
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      for (
                                        var i = 0;
                                        i < types.length;
                                        i++
                                      ) ...[
                                        if (i > 0) const SizedBox(width: 12),
                                        Expanded(child: group(types[i])),
                                      ],
                                    ],
                                  )
                                else
                                  for (final type in types)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 12,
                                      ),
                                      child: group(type),
                                    ),
                              ],
                            );
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
