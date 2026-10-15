import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/models/notification.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/repositories/notifications_repository.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import '../providers/notification_provider.dart';
import '../widgets/compose_notification_form.dart';
import '../widgets/notification_detail_pane.dart';
import '../widgets/notification_row.dart';
import '../widgets/notifications_filter_bar.dart';

/// Direction B — Master-Detail (picked by the user from 2 mockup
/// directions), plus the search and type-filter chips they asked to add
/// on top of it (see `NotificationsFilterBar`'s own doc comment for why
/// search matches title+body text rather than a structured
/// child/parent/therapist field — no such field exists on the model).
/// Desktop: a list pane + a full detail pane so a long body is never
/// truncated. Tablet/mobile: the list with an inline expand per row —
/// there's no room for a separate pane at those widths. "New
/// Notification" entry point (AppBar action desktop/tablet, FAB mobile)
/// and `ComposeNotificationForm` are unchanged.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  String _query = '';
  String _filter = 'all';
  String? _focusedId;
  final Set<String> _markingRead = {};

  List<NotificationModel> _filtered(List<NotificationModel> list) {
    final q = _query.trim().toLowerCase();

    return list.where((n) {
      if (_filter == 'unread' && n.read) return false;
      if (_filter != 'all' && _filter != 'unread' && n.type != _filter) return false;
      if (q.isEmpty) return true;
      return n.title.toLowerCase().contains(q) || n.body.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _markRead(String id) async {
    if (!_markingRead.add(id)) return;
    try {
      await ref.read(notificationsRepositoryProvider).markRead(id);
      if (mounted) ref.invalidate(notificationsListProvider);
    } catch (error) {
      if (mounted) AppToast.showError(context, ErrorHandlerService.handle(error).message);
    } finally {
      _markingRead.remove(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final notifications = ref.watch(notificationsListProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
        title: Text(
          'Notifications',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: r.sp(20, tablet: 22, desktop: 24)),
        ),
        actions: r.isMobile
            ? null
            : [
                Padding(
                  padding: EdgeInsets.only(right: r.horizontalPadding),
                  child: FilledButton.icon(
                    onPressed: () => showComposeNotificationDialog(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.centerHeadGradient.colors.first,
                      shape: RoundedRectangleBorder(borderRadius: r.borderRadius(10, tablet: 10, desktop: 12)),
                    ),
                    icon: Icon(Icons.add, size: r.icon(18, tablet: 19, desktop: 20)),
                    label: Text('New Notification', style: TextStyle(fontSize: r.sp(13, tablet: 13.5, desktop: 14))),
                  ),
                ),
              ],
      ),
      floatingActionButton: r.isMobile
          ? FloatingActionButton.extended(
              onPressed: () => openComposeNotificationPage(context),
              backgroundColor: AppColors.centerHeadGradient.colors.first,
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text('New Notification', style: TextStyle(color: Colors.white)),
            )
          : null,
      body: notifications.when(
        loading: () => const sw.LoadingWidget(),
        error: (e, _) => sw.ErrorWidget(
          message: ErrorHandlerService.handle(e).message,
          onRetry: () => ref.invalidate(notificationsListProvider),
        ),
        data: (list) {
          if (list.isEmpty) {
            return const sw.EmptyWidget(message: 'No notifications yet', icon: Icons.notifications_none);
          }
          return r.isDesktop ? _buildDesktop(r, list) : _buildCompact(r, list);
        },
      ),
    );
  }

  Widget _buildDesktop(Responsive r, List<NotificationModel> list) {
    final filtered = _filtered(list);
    final focused = filtered.isEmpty
        ? null
        : filtered.firstWhere((n) => n.id == _focusedId, orElse: () => filtered.first);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: EdgeInsets.all(r.horizontalPadding),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 420,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NotificationsFilterBar(
                      query: _query,
                      onQueryChanged: (v) => setState(() => _query = v),
                      filter: _filter,
                      onFilterChanged: (v) => setState(() => _filter = v),
                    ),
                    r.gapH(14),
                    Expanded(
                      child: filtered.isEmpty
                          ? sw.EmptyWidget(message: 'No notifications match "$_query"', icon: Icons.search_off)
                          : Container(
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                border: Border.all(color: AppColors.divider),
                                borderRadius: r.borderRadius(16),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: ListView.separated(
                                itemCount: filtered.length,
                                separatorBuilder: (_, _) => const Divider(color: AppColors.divider, height: 1),
                                itemBuilder: (context, index) {
                                  final n = filtered[index];
                                  return NotificationRow(
                                    key: ValueKey(n.id),
                                    notification: n,
                                    selected: n.id == focused?.id,
                                    onTap: () => setState(() => _focusedId = n.id),
                                    onMarkRead: () => _markRead(n.id),
                                  );
                                },
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              r.gapW(20),
              Expanded(
                child: focused == null
                    ? const SizedBox.shrink()
                    : NotificationDetailPane(
                        key: ValueKey(focused.id),
                        notification: focused,
                        onMarkRead: () => _markRead(focused.id),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompact(Responsive r, List<NotificationModel> list) {
    final filtered = _filtered(list);

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: r.isTablet ? 700 : r.maxWidth),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            r.horizontalPadding,
            r.h(14, tablet: 16, desktop: 18),
            r.horizontalPadding,
            r.verticalPadding + (r.isMobile ? 80 : 8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NotificationsFilterBar(
                query: _query,
                onQueryChanged: (v) => setState(() => _query = v),
                filter: _filter,
                onFilterChanged: (v) => setState(() => _filter = v),
              ),
              r.gapH(14),
              if (filtered.isEmpty)
                sw.EmptyWidget(message: 'No notifications match "$_query"', icon: Icons.search_off)
              else
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    border: Border.all(color: AppColors.divider),
                    borderRadius: r.borderRadius(16),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final n in filtered) ...[
                        NotificationRow(
                          key: ValueKey(n.id),
                          notification: n,
                          expanded: n.id == _focusedId,
                          onTap: () => setState(() => _focusedId = _focusedId == n.id ? null : n.id),
                          onMarkRead: () => _markRead(n.id),
                        ),
                        if (n != filtered.last) const Divider(color: AppColors.divider, height: 1),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
