import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/data/models/notification.dart';
import 'package:naivisense/data/models/therapist_overview.dart';
import 'package:naivisense/data/models/user.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../providers/center_head_provider.dart';
import '../providers/notification_provider.dart';
import 'notification_row.dart';

const _kNotificationTypes = <String, String>{
  'session_reminder': 'Session Reminder',
  'alert_raised': 'Alert Raised',
  'plan_updated': 'Plan Updated',
  'review_published': 'Review Published',
  'general': 'General',
};

/// First UI entry point for `POST /notifications` — center_head-only,
/// already implemented and correct server-side (no backend change).
/// Fields are exactly what `CreateNotificationSchema` accepts:
/// `user_id`, `type`, `title` (≤200 chars), `body` (≤2000 chars) —
/// `data` is left out (optional, no concrete use case in this UI to
/// populate it with real data). No broadcast: the schema/route target
/// exactly one recipient. Recipient list reuses `allParentsProvider`/
/// `therapistsOverviewProvider` — both already fetched elsewhere in
/// Centre Head, no new fetch.
///
/// Layout matches the approved mockup: mobile/tablet stay a single
/// column (nothing pairs 2-up here, unlike the Payments form); desktop
/// additionally shows a live preview of how the notification will
/// render in the recipient's own inbox, reusing the real
/// `NotificationRow` widget so the preview is pixel-identical to it —
/// not a hand-rolled second style.
class ComposeNotificationForm extends ConsumerStatefulWidget {
  final VoidCallback? onDone;

  const ComposeNotificationForm({super.key, this.onDone});

  @override
  ConsumerState<ComposeNotificationForm> createState() =>
      _ComposeNotificationFormState();
}

class _ComposeNotificationFormState
    extends ConsumerState<ComposeNotificationForm> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();

  String _recipientKind = 'parent'; // parent | therapist
  String? _recipientId;
  String? _type;

  @override
  void initState() {
    super.initState();
    // Drives the live desktop preview as the center head types.
    _titleCtrl.addListener(() => setState(() {}));
    _bodyCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final formOk = _formKey.currentState!.validate();
    final selectionOk = _recipientId != null && _type != null;
    setState(() {}); // surface the "required" hints below the pickers

    if (!formOk || !selectionOk) return;

    final data = <String, dynamic>{
      'user_id': _recipientId,
      'type': _type,
      'title': _titleCtrl.text.trim(),
      'body': _bodyCtrl.text.trim(),
    };

    final ok = await ref
        .read(composeNotificationProvider.notifier)
        .submit(data);
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Notification sent'),
          backgroundColor: AppColors.mintGreen,
        ),
      );
      widget.onDone?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final state = ref.watch(composeNotificationProvider);
    final parents = ref.watch(allParentsProvider).valueOrNull ?? [];
    final therapists = ref.watch(therapistsOverviewProvider).valueOrNull ?? [];

    final fields = _buildFields(r, parents, therapists);

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (r.isDesktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: fields),
                r.gapW(24),
                Expanded(flex: 4, child: _buildPreview(r, parents, therapists)),
              ],
            )
          else
            fields,

          if (state.error != null) ...[
            r.gapH(16),
            Container(
              width: double.infinity,
              padding: r.allPadding(12, tablet: 14, desktop: 16),
              decoration: BoxDecoration(
                color: AppColors.softCoral.withValues(alpha: 0.1),
                borderRadius: r.borderRadius(10, tablet: 12, desktop: 14),
                border: Border.all(
                  color: AppColors.softCoral.withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                state.error!,
                style: TextStyle(
                  color: AppColors.softCoral,
                  fontSize: r.sp(13, tablet: 14, desktop: 15),
                ),
              ),
            ),
          ],

          r.gapH(24, tablet: 26, desktop: 28),

          SizedBox(
            width: double.infinity,
            height: r.h(50, tablet: 52, desktop: 54),
            child: ElevatedButton(
              onPressed: state.loading ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.centerHeadGradient.colors.first,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: r.borderRadius(14, tablet: 15, desktop: 16),
                ),
              ),
              child: state.loading
                  ? SizedBox(
                      width: r.icon(22),
                      height: r.icon(22),
                      child: const CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      'Send Notification',
                      style: TextStyle(
                        fontSize: r.sp(15, tablet: 16, desktop: 17),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFields(
    Responsive r,
    List<UserModel> parents,
    List<TherapistOverview> therapists,
  ) {
    final recipientItems = _recipientKind == 'parent'
        ? parents
              .map(
                (p) => DropdownMenuItem(
                  value: p.id,
                  child: Text(p.name, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList()
        : therapists
              .map(
                (t) => DropdownMenuItem(
                  value: t.id,
                  child: Text(t.name, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Recipient',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: r.sp(11.5, tablet: 12, desktop: 12.5),
          ),
        ),
        r.gapH(8),
        Row(
          children: [
            Expanded(
              child: _KindChip(
                label: 'Parent',
                selected: _recipientKind == 'parent',
                onTap: () => setState(() {
                  _recipientKind = 'parent';
                  _recipientId = null;
                }),
                r: r,
              ),
            ),
            r.gapW(10),
            Expanded(
              child: _KindChip(
                label: 'Therapist',
                selected: _recipientKind == 'therapist',
                onTap: () => setState(() {
                  _recipientKind = 'therapist';
                  _recipientId = null;
                }),
                r: r,
              ),
            ),
          ],
        ),

        r.gapH(16),

        _Dropdown<String>(
          value: _recipientId,
          hint: _recipientKind == 'parent'
              ? 'Select a parent'
              : 'Select a therapist',
          items: recipientItems,
          onChanged: (v) => setState(() => _recipientId = v),
          r: r,
        ),
        if (_recipientId == null)
          Padding(
            padding: EdgeInsets.only(top: r.h(4)),
            child: Text(
              'Recipient is required',
              style: TextStyle(
                color: AppColors.softCoral,
                fontSize: r.sp(11.5),
              ),
            ),
          ),

        r.gapH(16),

        Text(
          'Notification Type',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: r.sp(11.5, tablet: 12, desktop: 12.5),
          ),
        ),
        r.gapH(8),
        _Dropdown<String>(
          value: _type,
          hint: 'Select a type',
          items: _kNotificationTypes.entries
              .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
              .toList(),
          onChanged: (v) => setState(() => _type = v),
          r: r,
        ),
        if (_type == null)
          Padding(
            padding: EdgeInsets.only(top: r.h(4)),
            child: Text(
              'Notification type is required',
              style: TextStyle(
                color: AppColors.softCoral,
                fontSize: r.sp(11.5),
              ),
            ),
          ),

        r.gapH(16),

        Text(
          'Title',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: r.sp(11.5, tablet: 12, desktop: 12.5),
          ),
        ),
        r.gapH(8),
        TextFormField(
          autovalidateMode: AutovalidateMode.onUserInteraction,
          controller: _titleCtrl,
          maxLength: 200,
          decoration: InputDecoration(
            hintText: 'e.g. Upcoming session reminder',
            filled: true,
            fillColor: AppColors.surface,
            contentPadding: r.symmetricPadding(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
              borderSide: const BorderSide(color: AppColors.divider),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
              borderSide: const BorderSide(
                color: AppColors.primaryBlue,
                width: 1.5,
              ),
            ),
          ),
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Title is required' : null,
        ),

        r.gapH(16),

        Text(
          'Message',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: r.sp(11.5, tablet: 12, desktop: 12.5),
          ),
        ),
        r.gapH(8),
        TextFormField(
          autovalidateMode: AutovalidateMode.onUserInteraction,
          controller: _bodyCtrl,
          maxLines: 4,
          maxLength: 2000,
          decoration: InputDecoration(
            hintText: 'Write the notification message',
            filled: true,
            fillColor: AppColors.surface,
            contentPadding: r.symmetricPadding(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
              borderSide: const BorderSide(color: AppColors.divider),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
              borderSide: const BorderSide(
                color: AppColors.primaryBlue,
                width: 1.5,
              ),
            ),
          ),
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Message is required' : null,
        ),
      ],
    );
  }

  Widget _buildPreview(
    Responsive r,
    List<UserModel> parents,
    List<TherapistOverview> therapists,
  ) {
    final recipientName = _recipientKind == 'parent'
        ? parents
              .where((p) => p.id == _recipientId)
              .map((p) => p.name)
              .firstOrNullOrEmpty()
        : therapists
              .where((t) => t.id == _recipientId)
              .map((t) => t.name)
              .firstOrNullOrEmpty();

    final preview = NotificationModel(
      id: 'preview',
      userId: _recipientId ?? '',
      type: _type ?? 'general',
      title: _titleCtrl.text.trim().isEmpty
          ? 'Notification title'
          : _titleCtrl.text.trim(),
      body: _bodyCtrl.text.trim().isEmpty
          ? 'Notification message will appear here.'
          : _bodyCtrl.text.trim(),
      read: false,
      createdAt: DateTime.now(),
    );

    return Container(
      padding: r.allPadding(18),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: r.borderRadius(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'INBOX PREVIEW',
            style: TextStyle(
              fontSize: r.sp(11),
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
              letterSpacing: .4,
            ),
          ),
          r.gapH(12),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.divider),
              borderRadius: r.borderRadius(12),
            ),
            clipBehavior: Clip.antiAlias,
            child: NotificationRow(notification: preview),
          ),
          r.gapH(12),
          Text(
            recipientName == null
                ? 'This is how it will appear in the recipient\'s inbox once one is selected.'
                : 'This is how it will appear in $recipientName\'s inbox.',
            style: TextStyle(
              fontSize: r.sp(11),
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

extension _FirstOrNullOrEmpty on Iterable<String> {
  String? firstOrNullOrEmpty() => isEmpty ? null : first;
}

class _KindChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Responsive r;

  const _KindChip({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    const accent = AppColors.centerHeadGradient;
    return InkWell(
      onTap: onTap,
      borderRadius: r.borderRadius(10, tablet: 11, desktop: 12),
      child: Container(
        padding: r.symmetricPadding(horizontal: 12, vertical: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? accent.colors.first.withValues(alpha: .12)
              : AppColors.surface,
          borderRadius: r.borderRadius(10, tablet: 11, desktop: 12),
          border: Border.all(
            color: selected ? accent.colors.first : AppColors.divider,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? accent.colors.first : AppColors.textPrimary,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            fontSize: r.sp(13.5, tablet: 14, desktop: 14.5),
          ),
        ),
      ),
    );
  }
}

class _Dropdown<T> extends StatelessWidget {
  final T? value;
  final String hint;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final Responsive r;

  const _Dropdown({
    required this.value,
    required this.hint,
    required this.items,
    required this.onChanged,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      isExpanded: true,
      itemHeight: null,
      initialValue: value,
      decoration: InputDecoration(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: r.symmetricPadding(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
          borderSide: const BorderSide(color: AppColors.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: r.borderRadius(12, tablet: 14, desktop: 16),
          borderSide: const BorderSide(
            color: AppColors.primaryBlue,
            width: 1.5,
          ),
        ),
      ),
      hint: Text(
        hint,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: r.sp(14, tablet: 15, desktop: 16),
          color: AppColors.textSecondary,
        ),
      ),
      style: TextStyle(
        fontSize: r.sp(14, tablet: 15, desktop: 16),
        color: AppColors.textPrimary,
      ),
      items: items,
      onChanged: onChanged,
    );
  }
}

/// Desktop/tablet: centered dialog, wider on desktop to fit the live
/// preview panel; tablet stays a single-column dialog.
Future<void> showComposeNotificationDialog(BuildContext context) {
  final r = Responsive(context);
  final maxWidth = r.isDesktop ? 760.0 : 540.0;
  return showDialog(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: r.borderRadius(18, tablet: 20, desktop: 20),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: r.allPadding(20, tablet: 24, desktop: 28),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'New Notification',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: r.sp(18, tablet: 20, desktop: 22),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(dialogContext).pop(),
                    ),
                  ],
                ),
                r.gapH(8),
                ComposeNotificationForm(
                  onDone: () => Navigator.of(dialogContext).pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Mobile: full-screen page — no new named route.
Future<void> openComposeNotificationPage(BuildContext context) {
  final r = Responsive(context);
  return Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (pageContext) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(
            'New Notification',
            style: TextStyle(fontSize: r.sp(18, tablet: 20, desktop: 22)),
          ),
          backgroundColor: AppColors.surface,
          elevation: 0,
          foregroundColor: AppColors.textPrimary,
        ),
        body: SingleChildScrollView(
          padding: r.allPadding(16, tablet: 20, desktop: 24),
          child: ComposeNotificationForm(
            onDone: () => Navigator.of(pageContext).pop(),
          ),
        ),
      ),
    ),
  );
}
