import 'package:naivisense/shared/widgets/account_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/data/repositories/auth_repository.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/features/auth/providers/auth_provider.dart';
import 'package:naivisense/shared/widgets/app_toast.dart';

/// The Therapist "Profile" screen — no dedicated Claude Design mockup
/// exists for this (confirmed against the approved design file, same as
/// "Reports"), and no self-profile screen existed in code at all before
/// this turn. Built using only the real, already-available User data
/// (`authProvider`'s cached snapshot, extended in `UserModel`) and the
/// backend's real, minimal edit contract (`PATCH /users/me` — name
/// only). No password-change, photo-upload, or specialization/license
/// fields are shown — none of that is returned by any endpoint a
/// therapist can call for their own account today.
class TherapistProfileScreen extends ConsumerWidget {
  const TherapistProfileScreen({super.key});

  Future<void> _editName(
    BuildContext context,
    WidgetRef ref,
    UserModel user,
  ) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _EditNameDialog(initialName: user.name),
    );

    if (newName == null || newName == user.name || !context.mounted) return;

    try {
      final updated = await ref
          .read(authRepositoryProvider)
          .updateMe(name: newName);
      ref.read(authProvider.notifier).updateUser(updated);
    } catch (e) {
      if (!context.mounted) return;
      AppToast.showError(
        context,
        'Could not update name: ${ErrorHandlerService.handle(e).message}',
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = Responsive(context);
    final user = ref.watch(authProvider).valueOrNull?.user;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'My Profile',
          style: TextStyle(
            fontSize: r.sp(16, tablet: 17, desktop: 18),
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: AppColors.surface,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
      body: SafeArea(
        child: user == null
            ? Center(
                child: Text(
                  'Not signed in',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: r.sp(14),
                  ),
                ),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: r.isDesktop ? 1000 : 700,
                  ),
                  child: SingleChildScrollView(
                    padding: r.allPadding(16, tablet: 24, desktop: 28),
                    child: r.isMobile
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _IdentityCard(
                                user: user,
                                r: r,
                                onEdit: () => _editName(context, ref, user),
                              ),
                              r.gapH(16),
                              _InfoCard(user: user, r: r),
                              r.gapH(16),
                              _LogoutButton(r: r, ref: ref),
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 2,
                                child: _IdentityCard(
                                  user: user,
                                  r: r,
                                  onEdit: () => _editName(context, ref, user),
                                ),
                              ),
                              r.gapW(20, tablet: 20, desktop: 24),
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _InfoCard(user: user, r: r),
                                    r.gapH(20),
                                    _LogoutButton(r: r, ref: ref),
                                  ],
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// Owns its own `TextEditingController` lifecycle (created/disposed by
/// this widget's own State, tied to the dialog route's real element
/// lifetime) rather than one created and manually disposed by the
/// caller right after `await showDialog(...)` returns — disposing
/// immediately there raced the dialog's own closing transition, which
/// was still reading the controller ("used after being disposed").
class _EditNameDialog extends StatefulWidget {
  final String initialName;

  const _EditNameDialog({required this.initialName});

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit name'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Name'),
      ),
      actions: [
        const AccountMenu(),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final trimmed = _controller.text.trim();
            if (trimmed.isEmpty) return;
            Navigator.pop(context, trimmed);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _IdentityCard extends StatelessWidget {
  final UserModel user;
  final Responsive r;
  final VoidCallback onEdit;

  const _IdentityCard({
    required this.user,
    required this.r,
    required this.onEdit,
  });

  String get _roleLabel => switch (user.role) {
    'therapist' => 'Therapist',
    'lead_therapist' => 'Lead Therapist',
    _ => user.role,
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: r.allPadding(24, tablet: 28, desktop: 28),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          Container(
            width: r.w(84, tablet: 92, desktop: 96),
            height: r.w(84, tablet: 92, desktop: 96),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primaryBlue.withValues(alpha: 0.12),
            ),
            child: Center(
              child: Text(
                user.name.isEmpty ? '?' : user.name[0].toUpperCase(),
                style: TextStyle(
                  fontSize: r.sp(32, tablet: 34, desktop: 36),
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryBlue,
                ),
              ),
            ),
          ),
          r.gapH(14),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: r.sp(18, tablet: 19, desktop: 20),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Edit name',
                onPressed: onEdit,
                icon: Icon(Icons.edit_outlined, size: r.icon(18)),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: r.w(12),
              vertical: r.h(5),
            ),
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withValues(alpha: 0.10),
              borderRadius: r.borderRadius(20),
            ),
            child: Text(
              _roleLabel,
              style: TextStyle(
                color: AppColors.primaryBlue,
                fontWeight: FontWeight.w600,
                fontSize: r.sp(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final UserModel user;
  final Responsive r;

  const _InfoCard({required this.user, required this.r});

  @override
  Widget build(BuildContext context) {
    final rows = <_InfoRowData>[
      _InfoRowData(Icons.call_outlined, 'Phone', user.phone),
      if (user.email != null && user.email!.isNotEmpty)
        _InfoRowData(Icons.mail_outline, 'Email', user.email!),
      if (user.createdAt != null)
        _InfoRowData(
          Icons.calendar_today_outlined,
          'Member since',
          _formatDate(user.createdAt!),
        ),
    ];

    return Container(
      width: double.infinity,
      padding: r.allPadding(16, tablet: 18, desktop: 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: r.borderRadius(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Profile Information',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: r.sp(15)),
          ),
          r.gapH(14),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) ...[r.gapH(4), const Divider(height: 1), r.gapH(4)],
            _InfoRow(data: rows[i], r: r),
          ],
        ],
      ),
    );
  }

  String _formatDate(DateTime d) => '${_months[d.month - 1]} ${d.year}';

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
}

class _InfoRowData {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRowData(this.icon, this.label, this.value);
}

class _InfoRow extends StatelessWidget {
  final _InfoRowData data;
  final Responsive r;

  const _InfoRow({required this.data, required this.r});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: r.h(8)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(data.icon, size: r.icon(18), color: AppColors.textSecondary),
          r.gapW(12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.label,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: r.sp(11.5),
                  ),
                ),
                Text(
                  data.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: r.sp(14),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LogoutButton extends StatelessWidget {
  final Responsive r;
  final WidgetRef ref;

  const _LogoutButton({required this.r, required this.ref});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: r.h(50, tablet: 52, desktop: 52),
      child: OutlinedButton.icon(
        onPressed: () => ref.read(authProvider.notifier).logout(),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.softCoral,
          side: BorderSide(color: AppColors.softCoral.withValues(alpha: 0.4)),
          shape: RoundedRectangleBorder(borderRadius: r.borderRadius(12)),
        ),
        icon: Icon(Icons.logout, size: r.icon(18)),
        label: Text(
          'Log out',
          style: TextStyle(fontSize: r.sp(14), fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
