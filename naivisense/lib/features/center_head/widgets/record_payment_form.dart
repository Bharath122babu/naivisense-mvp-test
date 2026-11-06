import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:naivisense/core/utils/string_utils.dart';
import 'package:naivisense/data/models/child.dart';
import 'package:naivisense/data/models/user.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/utils/money.dart';
import '../providers/center_head_provider.dart';
import '../providers/payment_provider.dart';
import 'app_text_field.dart';
import 'payment_status_pill.dart';
import 'section_label.dart';

const _kPaymentTypes = <String, String>{
  'session_fee': 'Session Fee',
  'subscription': 'Subscription',
  'assessment_fee': 'Assessment Fee',
  'other': 'Other',
};

/// First UI entry point for `PaymentsRepository.createPayment()` /
/// `POST /payments` (both already exist and are already correct — no
/// repository or backend change). Fields are exactly what the backend's
/// `PaymentSchema`/`createPayment` controller accepts: `type` and
/// `amount_paise` (required), `parent_id` (schema-required — made a
/// required UI selection rather than relying on the controller's
/// `child_id`/caller-id fallback, which would silently misattribute the
/// payment), `child_id`/`notes` (optional). `status` and any date are
/// deliberately absent — the backend always forces a new payment to
/// `'pending'` and stamps `created_at` itself; neither is client-settable.
///
/// Parent/child options reuse the already-fetched `allParentsProvider`/
/// `centerChildrenProvider` (both already used elsewhere in Centre Head —
/// no new fetch). Layout is breakpoint-aware (approved redesign): mobile
/// stays a single column, tablet/desktop pair Parent+Child and
/// Type+Amount into 2-column rows, and desktop additionally shows a live
/// receipt preview panel alongside the fields.
class RecordPaymentForm extends ConsumerStatefulWidget {
  final VoidCallback? onDone;

  const RecordPaymentForm({super.key, this.onDone});

  @override
  ConsumerState<RecordPaymentForm> createState() => _RecordPaymentFormState();
}

class _RecordPaymentFormState extends ConsumerState<RecordPaymentForm> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String? _parentId;
  String? _childId;
  String? _type;

  @override
  void initState() {
    super.initState();
    // Drives the live receipt preview on desktop as the amount is typed.
    _amountCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(recordPaymentProvider).loading) return;
    final formOk = _formKey.currentState!.validate();
    final parents = ref.read(allParentsProvider).valueOrNull ?? [];
    final children = ref.read(centerChildrenProvider).valueOrNull ?? [];
    final selectionOk =
        parents.any((p) => p.id == _parentId) &&
        _type != null &&
        (_childId == null ||
            children.any((c) => c.id == _childId && c.parentId == _parentId));
    setState(() {}); // surface the dropdown "required" hints below

    if (!formOk || !selectionOk) return;

    final amountPaise = paymentPaise(_amountCtrl.text)!;

    final data = <String, dynamic>{
      'parent_id': _parentId,
      'type': _type,
      'amount_paise': amountPaise,
      if (_childId != null) 'child_id': _childId,
      if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
    };

    final ok = await ref.read(recordPaymentProvider.notifier).submit(data);
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Payment recorded successfully'),
          backgroundColor: AppColors.mintGreen,
        ),
      );
      widget.onDone?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final state = ref.watch(recordPaymentProvider);
    final parents = ref.watch(allParentsProvider).valueOrNull ?? [];
    final children = ref.watch(centerChildrenProvider).valueOrNull ?? [];

    final twoColumn = !r.isMobile;
    final fields = _buildFields(r, parents, children, twoColumn);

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
                Expanded(flex: 4, child: _buildPreview(r, parents, children)),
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
                backgroundColor: AppColors.primaryBlue,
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
                      'Record Payment',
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
    List<ChildModel> children,
    bool twoColumn,
  ) {
    final parentField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel(label: 'Parent'),
        r.gapH(8),
        _Dropdown<String>(
          value: _parentId,
          hint: 'Select a parent',
          items: parents
              .map(
                (p) => DropdownMenuItem(
                  value: p.id,
                  child: Text(
                    toTitleCase(p.name),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (v) => setState(() {
            _parentId = v;
            _childId = null;
          }),
          r: r,
        ),
        if (_parentId == null)
          Padding(
            padding: EdgeInsets.only(top: r.h(4)),
            child: Text(
              'Parent is required',
              style: TextStyle(
                color: AppColors.softCoral,
                fontSize: r.sp(11.5),
              ),
            ),
          ),
      ],
    );

    final childField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel(label: 'Child (optional)'),
        r.gapH(8),
        _Dropdown<String>(
          value: _childId,
          hint: 'Not linked to a specific child',
          items: children
              .where((c) => c.parentId == _parentId)
              .map(
                (c) => DropdownMenuItem(
                  value: c.id,
                  child: Text(
                    toTitleCase(c.name),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (v) => setState(() => _childId = v),
          r: r,
        ),
      ],
    );

    final typeField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel(label: 'Payment Type'),
        r.gapH(8),
        _Dropdown<String>(
          value: _type,
          hint: 'Select a type',
          items: _kPaymentTypes.entries
              .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
              .toList(),
          onChanged: (v) => setState(() => _type = v),
          r: r,
        ),
        if (_type == null)
          Padding(
            padding: EdgeInsets.only(top: r.h(4)),
            child: Text(
              'Payment type is required',
              style: TextStyle(
                color: AppColors.softCoral,
                fontSize: r.sp(11.5),
              ),
            ),
          ),
      ],
    );

    final amountField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel(label: 'Amount (₹)'),
        r.gapH(8),
        AppTextField(
          controller: _amountCtrl,
          hint: 'e.g. 1500',
          icon: Icons.currency_rupee,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (v) {
            final trimmed = v?.trim() ?? '';
            if (trimmed.isEmpty) return 'Amount is required';
            if (double.tryParse(trimmed) == 0)
              return 'Amount must be greater than 0';
            if (paymentPaise(trimmed) == null)
              return 'Enter ₹0.01–₹10,00,000 with up to 2 decimal places';
            return null;
          },
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pairRow(r, parentField, childField, twoColumn),
        r.gapH(16),
        _pairRow(r, typeField, amountField, twoColumn),
        r.gapH(16),
        const SectionLabel(label: 'Notes (optional)'),
        r.gapH(8),
        TextFormField(
          controller: _notesCtrl,
          maxLines: 3,
          style: TextStyle(fontSize: r.sp(14, tablet: 15, desktop: 16)),
          decoration: InputDecoration(
            hintText: 'Add a note about this payment',
            hintStyle: TextStyle(
              fontSize: r.sp(14, tablet: 15, desktop: 16),
              color: AppColors.textSecondary,
            ),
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
        ),
      ],
    );
  }

  Widget _pairRow(Responsive r, Widget a, Widget b, bool twoColumn) {
    if (!twoColumn) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [a, r.gapH(16), b],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        r.gapW(12),
        Expanded(child: b),
      ],
    );
  }

  Widget _buildPreview(
    Responsive r,
    List<UserModel> parents,
    List<ChildModel> children,
  ) {
    final matchingParents = parents.where((p) => p.id == _parentId);
    final parentName = matchingParents.isEmpty
        ? null
        : toTitleCase(matchingParents.first.name);
    final matchingChildren = children.where((c) => c.id == _childId);
    final childName = matchingChildren.isEmpty
        ? null
        : toTitleCase(matchingChildren.first.name);
    final typeLabel = _type == null ? null : _kPaymentTypes[_type];
    final amountText = _amountCtrl.text.trim();

    return Container(
      padding: r.allPadding(18),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: r.borderRadius(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'RECEIPT PREVIEW',
            style: TextStyle(
              fontSize: r.sp(11),
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
              letterSpacing: .4,
            ),
          ),
          r.gapH(14),
          Row(
            children: [
              CircleAvatar(
                radius: r.w(19),
                backgroundColor: AppColors.primaryBlue.withValues(alpha: .12),
                child: Text(
                  parentName != null && parentName.isNotEmpty
                      ? parentName[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    color: AppColors.primaryBlue,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              r.gapW(10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      parentName ?? 'No parent selected yet',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: r.sp(14),
                        color: parentName == null
                            ? AppColors.textSecondary
                            : AppColors.textPrimary,
                        fontStyle: parentName == null
                            ? FontStyle.italic
                            : FontStyle.normal,
                      ),
                    ),
                    Text(
                      childName ?? 'No child linked',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: r.sp(12),
                        color: AppColors.textSecondary,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          r.gapH(14),
          const Divider(color: AppColors.divider, height: 1),
          r.gapH(14),
          Text(
            typeLabel ?? 'Payment type',
            style: TextStyle(
              fontSize: r.sp(12.5),
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
          r.gapH(4),
          Text(
            amountText.isEmpty ? '₹0' : '₹$amountText',
            style: TextStyle(
              fontSize: r.sp(28),
              fontWeight: FontWeight.w800,
              color: AppColors.primaryBlue,
            ),
          ),
          r.gapH(10),
          const PaymentStatusPill(
            status: 'pending',
            label: 'Will be recorded as Pending',
          ),
          r.gapH(12),
          Text(
            'This payment is created as Pending. Mark it Paid from the Payments list once the money is confirmed received.',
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
      key: ValueKey('$value:${items.map((item) => item.value).join(",")}'),
      initialValue: items.any((item) => item.value == value) ? value : null,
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

/// Desktop/tablet: centered dialog, wider on desktop to fit the 2-column
/// fields + live preview panel; tablet keeps a single-panel width for
/// its 2-column fields alone.
Future<void> showRecordPaymentDialog(BuildContext context) {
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
                        'Record Payment',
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
                RecordPaymentForm(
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

/// Mobile: full-screen page (no new named route — an anonymous
/// `fullscreenDialog` push, matching how other one-off Centre Head forms
/// are already opened, e.g. `context.push('/center-head/enroll-parent')`'s
/// own screen shape, without needing a router entry for this one).
Future<void> openRecordPaymentPage(BuildContext context) {
  final r = Responsive(context);
  return Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (pageContext) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(
            'Record Payment',
            style: TextStyle(fontSize: r.sp(18, tablet: 20, desktop: 22)),
          ),
          backgroundColor: AppColors.surface,
          elevation: 0,
          foregroundColor: AppColors.textPrimary,
        ),
        body: SingleChildScrollView(
          padding: r.allPadding(16, tablet: 20, desktop: 24),
          child: RecordPaymentForm(
            onDone: () => Navigator.of(pageContext).pop(),
          ),
        ),
      ),
    ),
  );
}
