import 'package:naivisense/shared/widgets/invitation_link_dialog.dart';
import 'join_requests_screen.dart';
import 'package:naivisense/data/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/state_widgets.dart' as sw;
import '../../../shared/widgets/app_toast.dart';
import '../../../data/repositories/children_repository.dart';
import '../../../data/repositories/users_repository.dart';
import '../../../data/services/error_handler_service.dart';
import '../providers/center_head_provider.dart';
import '../widgets/delete_confirm_dialog.dart';
import '../widgets/manage_enrollment_filter_rail.dart';
import '../widgets/manage_enrollment_row.dart';
import 'enrollment_wizard_screen.dart';
import 'parent_enrollment_screen.dart';
import 'therapist_enrollment_wizard_screen.dart';

/// Manage Enrollments — Direction B (Unified Data Table Admin), the
/// direction picked from the approved canvas. Replaces the previous raw
/// key/value "Application Settings" screen entirely — same route
/// (`/center-head/settings`), same entry point, completely new content.
///
/// A Centre Head can search/filter/edit/delete any child, therapist or
/// parent they enrolled, and recover a deleted one from the "Recently
/// Deleted" view for 30 days before it's purged automatically. Editing
/// reuses the real enrollment screens themselves (see each one's
/// `existing*Id` constructor param) so every field captured at original
/// enrollment is guaranteed to reappear — no separate, easy-to-drift Edit
/// form.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String _query = '';
  EnrollmentType? _typeFilter;
  bool _showDeleted = false;

  List<ManageEnrollmentEntry> _buildEntries({
    required List<dynamic> children,
    required List<dynamic> therapists,
    required List<dynamic> parents,
    required bool showDeleted,
  }) {
    final entries = <ManageEnrollmentEntry>[];

    for (final c in children) {
      entries.add(
        ManageEnrollmentEntry(
          id: c.id as String,
          type: EnrollmentType.child,
          name: (c.name as String).isEmpty ? 'Unnamed child' : c.name as String,
          details: c.parentName != null && (c.parentName as String).isNotEmpty
              ? '${c.parentName} · ${(c.therapists as List).length} ${(c.therapists as List).length == 1 ? 'therapist' : 'therapists'}'
              : 'No parent linked',
          deletedAt: c.deletedAt as DateTime?,
        ),
      );
    }

    for (final t in therapists) {
      // In the deleted branch `t` is a `_DeletedUserAdapter` (real
      // `.deletedAt`); in the active branch it's a `TherapistOverview`,
      // which has no such field at all — `showDeleted` gates which side
      // of this ternary Dart actually evaluates, so the active branch
      // never touches a getter that doesn't exist on that type.
      final specialties = showDeleted
          ? const <String>[]
          : (t.specialties as List).cast<String>();
      entries.add(
        ManageEnrollmentEntry(
          id: t.id as String,
          type: EnrollmentType.therapist,
          name: t.name as String,
          details: showDeleted
              ? ''
              : (specialties.isNotEmpty
                    ? '${specialties.join(', ')} · ${(t.children as List).length} children'
                    : '${(t.children as List).length} children assigned'),
          deletedAt: showDeleted ? (t.deletedAt as DateTime?) : null,
        ),
      );
    }

    for (final p in parents) {
      entries.add(
        ManageEnrollmentEntry(
          id: p.id as String,
          type: EnrollmentType.parent,
          name: p.name as String,
          details: p.phone as String,
          deletedAt: p.deletedAt as DateTime?,
        ),
      );
    }

    return entries;
  }

  List<ManageEnrollmentEntry> _filter(List<ManageEnrollmentEntry> list) {
    var filtered = _typeFilter == null
        ? list
        : list.where((e) => e.type == _typeFilter).toList();
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty) {
      filtered = filtered
          .where(
            (e) =>
                e.name.toLowerCase().contains(q) ||
                e.details.toLowerCase().contains(q),
          )
          .toList();
    }
    return filtered;
  }

  Map<EnrollmentType?, int> _counts(List<ManageEnrollmentEntry> list) {
    return {
      null: list.length,
      EnrollmentType.child: list
          .where((e) => e.type == EnrollmentType.child)
          .length,
      EnrollmentType.therapist: list
          .where((e) => e.type == EnrollmentType.therapist)
          .length,
      EnrollmentType.parent: list
          .where((e) => e.type == EnrollmentType.parent)
          .length,
    };
  }

  void _onEdit(ManageEnrollmentEntry entry) {
    switch (entry.type) {
      case EnrollmentType.child:
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EnrollmentWizardScreen(existingChildId: entry.id),
          ),
        );
      case EnrollmentType.therapist:
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                TherapistEnrollmentWizardScreen(existingTherapistId: entry.id),
          ),
        );
      case EnrollmentType.parent:
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ParentEnrollmentScreen(existingParentId: entry.id),
          ),
        );
    }
  }

  Future<void> _resendInvite(ManageEnrollmentEntry entry) async {
    try {
      final response = await ref
          .read(apiServiceProvider)
          .post('/users/${entry.id}/resend-invite');
      if (mounted)
        await showInvitationLink(
          context,
          (response.data as Map)['invite_url'] as String,
        );
    } catch (error) {
      if (mounted)
        AppToast.showError(context, ErrorHandlerService.handle(error).message);
    }
  }

  Future<void> _onDelete(ManageEnrollmentEntry entry) async {
    final confirmed = await showDeleteConfirmDialog(
      context,
      name: entry.name,
      entityLabel: entry.type.label.toLowerCase(),
    );
    if (!confirmed) return;
    try {
      switch (entry.type) {
        case EnrollmentType.child:
          await ref.read(childrenRepositoryProvider).deleteChild(entry.id);
          ref.invalidate(centerChildrenProvider);
          ref.invalidate(deletedChildrenProvider);
        case EnrollmentType.therapist:
          await ref.read(usersRepositoryProvider).deleteUser(entry.id);
          ref.invalidate(therapistsOverviewProvider);
          ref.invalidate(deletedTherapistsProvider);
        case EnrollmentType.parent:
          await ref.read(usersRepositoryProvider).deleteUser(entry.id);
          ref.invalidate(allParentsProvider);
          ref.invalidate(deletedParentsProvider);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${entry.name} moved to Recently Deleted'),
            backgroundColor: AppColors.textPrimary,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(
          context,
          'Failed to delete: ${ErrorHandlerService.handle(e).message}',
        );
      }
    }
  }

  Future<void> _onRestore(ManageEnrollmentEntry entry) async {
    try {
      switch (entry.type) {
        case EnrollmentType.child:
          await ref.read(childrenRepositoryProvider).restoreChild(entry.id);
          ref.invalidate(centerChildrenProvider);
          ref.invalidate(deletedChildrenProvider);
        case EnrollmentType.therapist:
          await ref.read(usersRepositoryProvider).restoreUser(entry.id);
          ref.invalidate(therapistsOverviewProvider);
          ref.invalidate(deletedTherapistsProvider);
        case EnrollmentType.parent:
          await ref.read(usersRepositoryProvider).restoreUser(entry.id);
          ref.invalidate(allParentsProvider);
          ref.invalidate(deletedParentsProvider);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${entry.name} restored'),
            backgroundColor: AppColors.mintGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(
          context,
          'Failed to restore: ${ErrorHandlerService.handle(e).message}',
        );
      }
    }
  }

  void _onEnroll(String kind) {
    switch (kind) {
      case 'child':
        context.push('/center-head/enroll');
      case 'therapist':
        context.push('/center-head/enroll-therapist');
      case 'parent':
        context.push('/center-head/enroll-parent');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final childrenAsync = _showDeleted
        ? ref.watch(deletedChildrenProvider)
        : ref.watch(centerChildrenProvider);
    final therapistsAsync = _showDeleted
        ? ref.watch(deletedTherapistsProvider)
        : ref.watch(therapistsOverviewProvider);
    final parentsAsync = _showDeleted
        ? ref.watch(deletedParentsProvider)
        : ref.watch(allParentsProvider);

    final loading =
        childrenAsync.isLoading ||
        therapistsAsync.isLoading ||
        parentsAsync.isLoading;
    final error =
        childrenAsync.error ?? therapistsAsync.error ?? parentsAsync.error;

    List<ManageEnrollmentEntry> entries = [];
    if (!loading && error == null) {
      if (_showDeleted) {
        // Deleted therapists/parents come back as plain UserModel — wrap
        // into the same normalized shape, subtitle shows "Deleted ...".
        entries = _buildEntries(
          children: childrenAsync.valueOrNull ?? [],
          therapists: (therapistsAsync.valueOrNull ?? [])
              .map((u) => _DeletedUserAdapter(u))
              .toList(),
          parents: (parentsAsync.valueOrNull ?? [])
              .map((u) => _DeletedUserAdapter(u))
              .toList(),
          showDeleted: true,
        );
      } else {
        entries = _buildEntries(
          children: childrenAsync.valueOrNull ?? [],
          therapists: therapistsAsync.valueOrNull ?? [],
          parents: parentsAsync.valueOrNull ?? [],
          showDeleted: false,
        );
      }
    }

    final filtered = _filter(entries);
    final counts = _counts(entries);

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: r.isMobile
          ? FloatingActionButton(
              backgroundColor: AppColors.centerHeadGradient.colors.first,
              onPressed: () => _showEnrollSheet(context),
              child: const Icon(Icons.add, color: Colors.white),
            )
          : null,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(centerChildrenProvider);
            ref.invalidate(therapistsOverviewProvider);
            ref.invalidate(allParentsProvider);
            ref.invalidate(deletedChildrenProvider);
            ref.invalidate(deletedTherapistsProvider);
            ref.invalidate(deletedParentsProvider);
          },
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: r.isDesktop ? 1180 : r.maxWidth,
              ),
              child: Padding(
                padding: r.allPadding(16, tablet: 20, desktop: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _header(r),
                    TextButton.icon(
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Review centre membership requests'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const JoinRequestsScreen(),
                        ),
                      ),
                    ),
                    r.gapH(14, tablet: 16, desktop: 18),
                    if (_showDeleted) _recycleBinBanner(r),
                    if (_showDeleted) r.gapH(14),
                    if (r.isDesktop)
                      Expanded(
                        child: _desktopBody(
                          r,
                          filtered,
                          counts,
                          loading,
                          error,
                        ),
                      )
                    else
                      Expanded(
                        child: _compactBody(
                          r,
                          filtered,
                          counts,
                          loading,
                          error,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(Responsive r) {
    return Row(
      children: [
        InkWell(
          onTap: () => Navigator.of(context).pop(),
          borderRadius: r.borderRadius(8),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(
              Icons.arrow_back,
              size: r.icon(22),
              color: AppColors.textPrimary,
            ),
          ),
        ),
        r.gapW(8),
        Expanded(
          child: Text(
            'Manage Enrollments',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: r.sp(19, tablet: 21, desktop: 23),
            ),
          ),
        ),
        _segmentedToggle(r),
        if (!r.isMobile) ...[r.gapW(12), _enrollButton(r)],
      ],
    );
  }

  Widget _segmentedToggle(Responsive r) {
    Widget seg(String label, bool selected, VoidCallback onTap) => InkWell(
      onTap: onTap,
      borderRadius: r.borderRadius(8),
      child: Container(
        padding: r.symmetricPadding(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.surface : Colors.transparent,
          borderRadius: r.borderRadius(8),
          boxShadow: selected
              ? [const BoxShadow(color: Color(0x14000000), blurRadius: 3)]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: r.sp(12, tablet: 12.5, desktop: 12.5),
            fontWeight: FontWeight.w600,
            color: selected
                ? AppColors.centerHeadGradient.colors.first
                : AppColors.textSecondary,
          ),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: r.borderRadius(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg(
            'Active',
            !_showDeleted,
            () => setState(() => _showDeleted = false),
          ),
          seg(
            r.isMobile ? 'Deleted' : 'Recently Deleted',
            _showDeleted,
            () => setState(() => _showDeleted = true),
          ),
        ],
      ),
    );
  }

  Widget _enrollButton(Responsive r) {
    return PopupMenuButton<String>(
      onSelected: _onEnroll,
      itemBuilder: (context) => const [
        PopupMenuItem(value: 'child', child: Text('Enroll Child')),
        PopupMenuItem(value: 'therapist', child: Text('Enroll Therapist')),
        PopupMenuItem(value: 'parent', child: Text('Enroll Parent')),
      ],
      child: Container(
        padding: r.symmetricPadding(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.centerHeadGradient.colors.first,
          borderRadius: r.borderRadius(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, size: r.icon(16), color: Colors.white),
            r.gapW(6),
            Text(
              'Enroll',
              style: TextStyle(
                fontSize: r.sp(13),
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEnrollSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.child_care),
              title: const Text('Enroll Child'),
              onTap: () {
                Navigator.pop(sheetContext);
                _onEnroll('child');
              },
            ),
            ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('Enroll Therapist'),
              onTap: () {
                Navigator.pop(sheetContext);
                _onEnroll('therapist');
              },
            ),
            ListTile(
              leading: const Icon(Icons.family_restroom),
              title: const Text('Enroll Parent'),
              onTap: () {
                Navigator.pop(sheetContext);
                _onEnroll('parent');
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _recycleBinBanner(Responsive r) {
    return Container(
      padding: r.allPadding(12, tablet: 14, desktop: 14),
      decoration: BoxDecoration(
        color: AppColors.centerHeadGradient.colors.first.withValues(alpha: .07),
        border: Border.all(
          color: AppColors.centerHeadGradient.colors.first.withValues(
            alpha: .25,
          ),
        ),
        borderRadius: r.borderRadius(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.access_time_rounded,
            size: r.icon(16),
            color: AppColors.centerHeadGradient.colors.first,
          ),
          r.gapW(10),
          Expanded(
            child: Text(
              "Deleted profiles stay here for 30 days and can be restored any time. After 30 days they're permanently deleted automatically.",
              style: TextStyle(
                fontSize: r.sp(12, tablet: 12.5, desktop: 12.5),
                color: AppColors.centerHeadGradient.colors.first,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _desktopBody(
    Responsive r,
    List<ManageEnrollmentEntry> filtered,
    Map<EnrollmentType?, int> counts,
    bool loading,
    Object? error,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ManageEnrollmentFilterRail(
          query: _query,
          onQueryChanged: (v) => setState(() => _query = v),
          typeFilter: _typeFilter,
          onTypeChanged: (v) => setState(() => _typeFilter = v),
          counts: counts,
        ),
        r.gapW(20),
        // `SingleChildScrollView`, not a bare `Expanded` — the table's
        // own `Column` doesn't scroll itself, so with more rows than fit
        // the available height it overflowed instead of scrolling (a
        // real, reported bug). Same fix `PaymentsScreen._buildDesktop`
        // already applies to its own table for the same reason.
        Expanded(
          child: SingleChildScrollView(
            child: _table(r, filtered, loading, error, compact: false),
          ),
        ),
      ],
    );
  }

  Widget _compactBody(
    Responsive r,
    List<ManageEnrollmentEntry> filtered,
    Map<EnrollmentType?, int> counts,
    bool loading,
    Object? error,
  ) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (r.isMobile)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _mobileChip(
                  'All',
                  _typeFilter == null,
                  () => setState(() => _typeFilter = null),
                  counts[null] ?? 0,
                ),
                _mobileChip(
                  'Children',
                  _typeFilter == EnrollmentType.child,
                  () => setState(() => _typeFilter = EnrollmentType.child),
                  counts[EnrollmentType.child] ?? 0,
                ),
                _mobileChip(
                  'Therapists',
                  _typeFilter == EnrollmentType.therapist,
                  () => setState(() => _typeFilter = EnrollmentType.therapist),
                  counts[EnrollmentType.therapist] ?? 0,
                ),
                _mobileChip(
                  'Parents',
                  _typeFilter == EnrollmentType.parent,
                  () => setState(() => _typeFilter = EnrollmentType.parent),
                  counts[EnrollmentType.parent] ?? 0,
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Name, parent, specialization',
                      prefixIcon: Icon(Icons.search, size: r.icon(18)),
                      isDense: true,
                      filled: true,
                      fillColor: AppColors.surface,
                      contentPadding: r.symmetricPadding(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: r.borderRadius(11),
                        borderSide: const BorderSide(color: AppColors.divider),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: r.borderRadius(11),
                        borderSide: const BorderSide(color: AppColors.divider),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: r.borderRadius(11),
                        borderSide: const BorderSide(
                          color: AppColors.primaryBlue,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
                r.gapW(10),
                DropdownButtonHideUnderline(
                  child: Container(
                    padding: r.symmetricPadding(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.divider),
                      borderRadius: r.borderRadius(11),
                    ),
                    child: DropdownButton<EnrollmentType?>(
                      value: _typeFilter,
                      hint: Text(
                        'All Types',
                        style: TextStyle(fontSize: r.sp(13)),
                      ),
                      onChanged: (v) => setState(() => _typeFilter = v),
                      items: [
                        DropdownMenuItem(
                          value: null,
                          child: Text(
                            'All Types',
                            style: TextStyle(fontSize: r.sp(13)),
                          ),
                        ),
                        DropdownMenuItem(
                          value: EnrollmentType.child,
                          child: Text(
                            'Children',
                            style: TextStyle(fontSize: r.sp(13)),
                          ),
                        ),
                        DropdownMenuItem(
                          value: EnrollmentType.therapist,
                          child: Text(
                            'Therapists',
                            style: TextStyle(fontSize: r.sp(13)),
                          ),
                        ),
                        DropdownMenuItem(
                          value: EnrollmentType.parent,
                          child: Text(
                            'Parents',
                            style: TextStyle(fontSize: r.sp(13)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          if (r.isMobile) ...[
            r.gapH(12),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search by name, parent...',
                prefixIcon: Icon(Icons.search, size: r.icon(18)),
                isDense: true,
                filled: true,
                fillColor: AppColors.surface,
                contentPadding: r.symmetricPadding(
                  horizontal: 12,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: r.borderRadius(11),
                  borderSide: const BorderSide(color: AppColors.divider),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: r.borderRadius(11),
                  borderSide: const BorderSide(color: AppColors.divider),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: r.borderRadius(11),
                  borderSide: const BorderSide(
                    color: AppColors.primaryBlue,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ],
          r.gapH(16),
          _table(
            r,
            filtered,
            loading,
            error,
            compact: !r.isMobile,
            mobile: r.isMobile,
          ),
        ],
      ),
    );
  }

  Widget _mobileChip(
    String label,
    bool selected,
    VoidCallback onTap,
    int count,
  ) {
    return Builder(
      builder: (context) {
        final r = Responsive(context);
        return InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: r.symmetricPadding(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.centerHeadGradient.colors.first
                  : AppColors.card,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$label $count',
              style: TextStyle(
                fontSize: r.sp(12.5),
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : AppColors.textSecondary,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _table(
    Responsive r,
    List<ManageEnrollmentEntry> filtered,
    bool loading,
    Object? error, {
    required bool compact,
    bool mobile = false,
  }) {
    if (loading) return const sw.LoadingWidget();
    if (error != null)
      return sw.ErrorWidget(message: ErrorHandlerService.handle(error).message);
    if (filtered.isEmpty) {
      return sw.EmptyWidget(
        message: _showDeleted
            ? "Nothing in Recently Deleted"
            : (_query.isEmpty
                  ? 'No enrollments yet'
                  : 'No matches for "$_query"'),
        icon: _showDeleted ? Icons.delete_outline : Icons.search_off,
      );
    }

    Widget row(ManageEnrollmentEntry e) => ManageEnrollmentRow(
      entry: e,
      compact: compact,
      mobile: mobile,
      onResendInvite: e.type != EnrollmentType.child && !_showDeleted
          ? () => _resendInvite(e)
          : null,
      onEdit: () => _onEdit(e),
      onDelete: () => _onDelete(e),
      onRestore: () => _onRestore(e),
    );

    if (mobile) {
      return Column(
        children: [
          for (final e in filtered)
            Padding(
              padding: EdgeInsets.only(bottom: r.h(10)),
              child: row(e),
            ),
        ],
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.divider),
        borderRadius: r.borderRadius(16),
      ),
      child: Column(
        children: [
          if (!compact)
            Padding(
              padding: r.symmetricPadding(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Expanded(flex: 26, child: _colLabel(r, 'Name')),
                  Expanded(flex: 14, child: _colLabel(r, 'Type')),
                  Expanded(
                    flex: 24,
                    child: _colLabel(r, _showDeleted ? 'Deleted' : 'Details'),
                  ),
                  Expanded(
                    flex: 16,
                    child: _colLabel(r, _showDeleted ? 'Time left' : 'Status'),
                  ),
                  Expanded(
                    flex: 16,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _colLabel(r, 'Actions'),
                    ),
                  ),
                ],
              ),
            ),
          for (final e in filtered) row(e),
        ],
      ),
    );
  }

  Widget _colLabel(Responsive r, String text) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: r.sp(10.5),
      fontWeight: FontWeight.w700,
      color: AppColors.textSecondary,
      letterSpacing: .3,
    ),
  );
}

/// Bridges a deleted-list `UserModel` (from `deletedTherapistsProvider`/
/// `deletedParentsProvider`) into the same `.id`/`.name`/`.phone` shape
/// `_buildEntries` reads off both an active `TherapistOverview` and a
/// `UserModel` — avoids a special-cased branch for the deleted path.
class _DeletedUserAdapter {
  final dynamic _user;
  _DeletedUserAdapter(this._user);
  String get id => _user.id as String;
  String get name => _user.name as String;
  String get phone => _user.phone as String;
  DateTime? get deletedAt => _user.deletedAt as DateTime?;
  List get specialties => const [];
  List get children => const [];
}
