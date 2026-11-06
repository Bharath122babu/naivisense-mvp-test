import 'package:naivisense/shared/widgets/invitation_link_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/data/repositories/users_repository.dart';
import 'package:naivisense/features/center_head/widgets/compact_enrollment_field_theme.dart';
import 'package:naivisense/features/center_head/widgets/enrollment_section_card.dart';
import 'package:naivisense/features/center_head/widgets/step_navigation_buttons.dart';
import 'package:naivisense/features/center_head/widgets/two_column_row.dart';
import 'package:naivisense/data/services/error_handler_service.dart';
import 'package:naivisense/shared/widgets/app_toast.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/center_head_provider.dart';
import '../providers/parent_enrollment_provider.dart';

class ParentEnrollmentScreen extends ConsumerStatefulWidget {
  // When present, the screen edits this existing parent instead of
  // registering a new one — every field below is prefilled from their
  // real account (see `initState`), and Save calls `PATCH /users/:id`
  // instead of `POST /users/parents`.
  final String? existingParentId;

  const ParentEnrollmentScreen({super.key, this.existingParentId});

  bool get isEditing => existingParentId != null;

  @override
  ConsumerState<ParentEnrollmentScreen> createState() =>
      _ParentEnrollmentScreenState();
}

class _ParentEnrollmentScreenState
    extends ConsumerState<ParentEnrollmentScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  // Same "read the field's own onChanged, not the raw controller text"
  // pattern the Login screen uses for `IntlPhoneField` — the controller
  // alone only ever holds the national number typed, not the country
  // code the field prefixes it with.
  String _completePhone = '';
  final _emailCtrl = TextEditingController();

  bool _loadingExisting = false;
  String? _loadError;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.isEditing) _loadExisting();
  }

  Future<void> _loadExisting() async {
    setState(() => _loadingExisting = true);
    try {
      final raw = await ref
          .read(usersRepositoryProvider)
          .getUserRaw(widget.existingParentId!);
      _nameCtrl.text = raw['name'] as String? ?? '';
      // Not set on `_phoneCtrl` directly — `IntlPhoneField` renders only
      // the national number in its own text field and derives the
      // country-code picker separately, so a raw E.164 string belongs in
      // `initialValue` (below), not the controller.
      _completePhone = raw['phone'] as String? ?? '';
      _emailCtrl.text = raw['email'] as String? ?? '';
    } catch (e) {
      _loadError = ErrorHandlerService.handle(e).message;
    } finally {
      if (mounted) setState(() => _loadingExisting = false);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final data = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'phone': _completePhone,
    };
    if (_emailCtrl.text.trim().isNotEmpty) {
      data['email'] = _emailCtrl.text.trim();
    }

    if (widget.isEditing) {
      setState(() => _submitting = true);
      try {
        await ref
            .read(usersRepositoryProvider)
            .updateUser(widget.existingParentId!, data);
        ref.invalidate(allParentsProvider);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Parent updated'),
              backgroundColor: AppColors.mintGreen,
            ),
          );
          Navigator.of(context).pop();
        }
      } catch (e) {
        if (mounted) {
          AppToast.showError(
            context,
            'Failed to update: ${ErrorHandlerService.handle(e).message}',
          );
        }
      } finally {
        if (mounted) setState(() => _submitting = false);
      }
      return;
    }

    final ok = await ref.read(parentEnrollmentProvider.notifier).submit(data);
    if (ok && mounted) {
      final link = ref.read(parentEnrollmentProvider).inviteUrl;
      if (link != null) await showInvitationLink(context, link);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Parent registered successfully'),
          backgroundColor: AppColors.mintGreen,
        ),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(parentEnrollmentProvider);
    final r = Responsive(context);
    final loading = widget.isEditing ? _submitting : state.loading;

    // Same chrome as `TherapistEnrollmentWizardScreen`/`EnrollmentWizardScreen`
    // (Child) — white `AppBar` + close icon (was the default back arrow),
    // one full-width `EnrollmentSectionCard` with fields paired via
    // `TwoColumnRow` (was two separate cards squeezed side by side, the
    // same too-narrow-card mistake already fixed in the Therapist wizard's
    // own step2), floating `labelText` fields under
    // `CompactEnrollmentFieldTheme` (was a bespoke hint-text field +
    // separate label above it), and the shared `StepNavigationButtons` for
    // submit (was a one-off green button — this screen's own green
    // gradient header + green button were the only mint-green enrollment
    // UI in the app; Therapist/Child both use the blue `AppButton` this
    // renders with `totalSteps: 1` so no "Back" button appears). No
    // backend/validation/payload change — same fields, same submit calls.
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: Text(
          widget.isEditing ? 'Edit Parent' : 'Enroll New Parent',
          style: TextStyle(
            fontSize: r.sp(18, tablet: 20, desktop: 22),
            fontWeight: FontWeight.w600,
          ),
        ),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          iconSize: r.icon(24),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _loadingExisting
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Failed to load parent: $_loadError',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: r.formWidth),
                        child: SingleChildScrollView(
                          padding: EdgeInsets.symmetric(
                            horizontal: r.horizontalPadding,
                            vertical: r.value(
                              mobile: 12,
                              tablet: 14,
                              desktop: 16,
                            ),
                          ),
                          child: CompactEnrollmentFieldTheme(
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  EnrollmentSectionCard(
                                    title: 'Parent Details',
                                    icon: Icons.family_restroom,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        TwoColumnRow(
                                          left: TextFormField(
                                            autovalidateMode: AutovalidateMode
                                                .onUserInteraction,
                                            controller: _nameCtrl,
                                            textCapitalization:
                                                TextCapitalization.words,
                                            decoration: const InputDecoration(
                                              labelText: 'Full Name *',
                                              prefixIcon: Icon(
                                                Icons.badge_outlined,
                                              ),
                                            ),
                                            validator: (v) =>
                                                (v == null ||
                                                    v.trim().length < 2)
                                                ? 'Name must be at least 2 characters'
                                                : null,
                                          ),
                                          right: IntlPhoneField(
                                            autovalidateMode: AutovalidateMode
                                                .onUserInteraction,
                                            controller: _phoneCtrl,
                                            initialCountryCode: 'IN',
                                            flagsButtonPadding:
                                                const EdgeInsets.only(
                                                  left: 12,
                                                  right: 8,
                                                ),
                                            dropdownIconPosition:
                                                IconPosition.trailing,
                                            dropdownTextStyle: const TextStyle(
                                              fontSize: 16,
                                              letterSpacing: 0,
                                              color: AppColors.textPrimary,
                                            ),
                                            initialValue:
                                                _completePhone.isNotEmpty
                                                ? _completePhone
                                                : null,
                                            disableLengthCheck: false,
                                            keyboardType: TextInputType.phone,
                                            decoration: const InputDecoration(
                                              labelText: 'Phone Number *',
                                            ),
                                            dropdownIcon: const Icon(
                                              Icons.arrow_drop_down,
                                            ),
                                            onChanged: (phone) =>
                                                _completePhone =
                                                    phone.completeNumber,
                                            validator: (phone) =>
                                                (phone == null ||
                                                    phone.number.trim().isEmpty)
                                                ? 'Enter a valid phone number'
                                                : null,
                                          ),
                                        ),

                                        r.gapH(18, tablet: 20, desktop: 22),

                                        TwoColumnRow(
                                          left: TextFormField(
                                            autovalidateMode: AutovalidateMode
                                                .onUserInteraction,
                                            controller: _emailCtrl,
                                            keyboardType:
                                                TextInputType.emailAddress,
                                            decoration: const InputDecoration(
                                              labelText: 'Email (optional)',
                                              prefixIcon: Icon(
                                                Icons.email_outlined,
                                              ),
                                            ),
                                            validator: (v) {
                                              if (v == null || v.trim().isEmpty)
                                                return null;
                                              final emailReg = RegExp(
                                                r'^[^@]+@[^@]+\.[^@]+',
                                              );
                                              return emailReg.hasMatch(v.trim())
                                                  ? null
                                                  : 'Enter a valid email';
                                            },
                                          ),
                                          // Editing an existing account never touches its
                                          // password — that's a separate, unrelated concern
                                          // from what was captured at enrollment, matching
                                          // the same edit-mode swap Therapist Step 1 uses.
                                          right: widget.isEditing
                                              ? InputDecorator(
                                                  decoration:
                                                      const InputDecoration(
                                                        labelText: 'Password',
                                                        prefixIcon: Icon(
                                                          Icons.lock_outline,
                                                        ),
                                                      ),
                                                  child: Text(
                                                    'Unchanged',
                                                    style: TextStyle(
                                                      color: AppColors
                                                          .textSecondary,
                                                      fontSize: r.sp(13.5),
                                                    ),
                                                  ),
                                                )
                                              : const InputDecorator(
                                                  decoration: InputDecoration(
                                                    labelText:
                                                        'Account activation',
                                                  ),
                                                  child: Text(
                                                    'Share a private invitation. The parent chooses their own password.',
                                                  ),
                                                ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  r.gapH(16, tablet: 18, desktop: 20),

                                  // Info Card — unique to Parent (no
                                  // Therapist/Child equivalent): the
                                  // only heads-up that these fields
                                  // become the parent's own login.
                                  Container(
                                    padding: r.allPadding(
                                      10,
                                      tablet: 11,
                                      desktop: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryBlue.withValues(
                                        alpha: 0.06,
                                      ),
                                      borderRadius: r.borderRadius(
                                        9,
                                        tablet: 10,
                                        desktop: 11,
                                      ),
                                      border: Border.all(
                                        color: AppColors.primaryBlue.withValues(
                                          alpha: 0.15,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          Icons.info_outline,
                                          color: AppColors.primaryBlue,
                                          size: r.icon(
                                            14,
                                            tablet: 15,
                                            desktop: 16,
                                          ),
                                        ),
                                        r.gapW(7, tablet: 8, desktop: 8),
                                        Expanded(
                                          child: Text(
                                            widget.isEditing
                                                ? "Their existing login is unaffected — only these account details change."
                                                : "Share the invitation so the parent can choose their own password and follow their child's progress.",
                                            style: TextStyle(
                                              color: AppColors.primaryBlue,
                                              height: 1.4,
                                              fontSize: r.sp(
                                                11,
                                                tablet: 11.5,
                                                desktop: 12,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  /// Error
                  if (state.error != null)
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: r.horizontalPadding,
                        vertical: r.h(6),
                      ),
                      child: Text(
                        state.error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.softCoral,
                          fontSize: r.sp(12, tablet: 12.5, desktop: 13),
                        ),
                      ),
                    ),

                  /// Submit
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: r.horizontalPadding,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: r.formWidth),
                      child: StepNavigationButtons(
                        step: 0,
                        totalSteps: 1,
                        loading: loading,
                        onBack: () {},
                        onNext: _submit,
                        finalLabel: widget.isEditing
                            ? 'Save Changes'
                            : 'Register Parent',
                      ),
                    ),
                  ),

                  SizedBox(
                    height: MediaQuery.paddingOf(context).bottom == 0
                        ? r.h(12)
                        : MediaQuery.paddingOf(context).bottom,
                  ),
                ],
              ),
            ),
    );
  }
}
