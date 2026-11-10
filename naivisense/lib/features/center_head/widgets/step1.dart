import 'package:naivisense/shared/widgets/date_form_field.dart';
import 'package:flutter/material.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:naivisense/core/theme/app_colors.dart';
import 'package:naivisense/core/utils/responsive.dart';
import 'package:naivisense/features/center_head/widgets/chip_group.dart';
import 'package:naivisense/features/center_head/widgets/enrollment_section_card.dart';
import 'package:naivisense/features/center_head/widgets/form_label.dart';
import 'package:naivisense/features/center_head/widgets/two_column_row.dart';

class TherapistStep1 extends StatelessWidget {
  final TextEditingController nameController;
  final TextEditingController phoneController;
  final TextEditingController emailController;
  final TextEditingController passwordController;

  // Same `IntlPhoneField` the Login screen uses — country picker +
  // national number, kept in sync with `onPhoneChanged` (the field's own
  // `.completeNumber`, e.g. "+919876543210") rather than reading
  // `phoneController.text` directly, matching Login's own pattern.
  final ValueChanged<String> onPhoneChanged;

  final DateTime? dob;
  final ValueChanged<DateTime> onDobChanged;

  final String gender;
  final List<String> genderOptions;
  final ValueChanged<String> onGenderChanged;

  final int Function(DateTime) ageYears;

  // Editing an existing therapist never touches their password — that's
  // unrelated to what was captured at enrollment — so this step swaps
  // the password field for a short note instead, matching the same
  // "hide password entirely in edit mode" choice made for the Parent
  // enrollment screen's edit path.
  final bool isEditing;
  final List<String> validationFields;
  final VoidCallback? onInputChanged;

  // Same "IntlPhoneField needs the raw E.164 string via `initialValue`,
  // not the controller" reasoning as the Parent enrollment screen's edit
  // path — the controller alone doesn't parse out the country code.
  final String? initialPhone;

  const TherapistStep1({
    super.key,
    required this.nameController,
    required this.phoneController,
    required this.emailController,
    required this.passwordController,
    required this.onPhoneChanged,
    required this.dob,
    required this.onDobChanged,
    required this.gender,
    required this.genderOptions,
    required this.onGenderChanged,
    required this.ageYears,
    this.isEditing = false,
    this.validationFields = const [],
    this.onInputChanged,
    this.initialPhone,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final now = DateTime.now();
    final cutoffMonth = DateTime(now.year - 18, now.month);
    final cutoffDay = now.day.clamp(
      1,
      DateUtils.getDaysInMonth(cutoffMonth.year, cutoffMonth.month),
    );
    final cutoff = DateTime(cutoffMonth.year, cutoffMonth.month, cutoffDay);

    return EnrollmentSectionCard(
      title: 'Personal Details',
      icon: Icons.person_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TwoColumnRow(
            left: TextFormField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              controller: nameController,
              onChanged: (_) => onInputChanged?.call(),
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Full Name *',
                errorText: validationFields.contains('name')
                    ? 'Please check this field'
                    : null,
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              validator: (v) => (v == null || v.trim().length < 2)
                  ? 'Enter at least 2 characters'
                  : v.trim().length > 100
                  ? 'Maximum 100 characters'
                  : null,
            ),
            right: IntlPhoneField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              controller: phoneController,
              initialCountryCode: 'IN',
              flagsButtonPadding: const EdgeInsets.only(left: 12, right: 8),
              dropdownIconPosition: IconPosition.trailing,
              dropdownTextStyle: const TextStyle(
                fontSize: 16,
                letterSpacing: 0,
                color: AppColors.textPrimary,
              ),
              initialValue: initialPhone,
              disableLengthCheck: false,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: 'Phone Number *'),
              dropdownIcon: const Icon(Icons.arrow_drop_down),
              onChanged: (phone) => onPhoneChanged(phone.completeNumber),
              validator: (phone) {
                if (phone == null || phone.number.trim().isEmpty)
                  return 'Required';
                return null;
              },
            ),
          ),

          r.gapH(18, tablet: 20, desktop: 22),

          TwoColumnRow(
            left: TextFormField(
              controller: emailController,
              onChanged: (_) => onInputChanged?.call(),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isEmpty) return null;
                return email.length <= 254 &&
                        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)
                    ? null
                    : 'Enter a valid email address';
              },
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: 'Email (optional)',
                errorText: validationFields.contains('email')
                    ? 'Please check this field'
                    : null,
                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),
            right: isEditing
                ? InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                    child: Text(
                      'Unchanged',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: Responsive(context).sp(13.5),
                      ),
                    ),
                  )
                : TextFormField(
                    controller: passwordController,
                    onChanged: (_) => onInputChanged?.call(),
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: 'Initial password *',
                      errorText: validationFields.contains('password')
                          ? 'Please check this field'
                          : null,
                      helperText:
                          'Use 12–128 characters. Share it privately.\nThe therapist changes it at first sign-in.',
                      helperMaxLines: 3,
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                    validator: (value) =>
                        value != null &&
                            value.runes.length >= 12 &&
                            value.runes.length <= 128
                        ? null
                        : 'Use 12–128 characters',
                  ),
          ),

          r.gapH(22, tablet: 24, desktop: 26),

          DateFormField(
            value: dob,
            onChanged: onDobChanged,
            initialDate: DateTime(1990),
            firstDate: DateTime(1900),
            lastDate: cutoff,
            decoration: InputDecoration(
              labelText: 'Date of Birth',
              hintText: 'Tap to select',
              prefixIcon: Icon(Icons.calendar_today_outlined),
            ),
          ),

          if (dob != null) ...[
            r.gapH(8, tablet: 10, desktop: 12),
            Text(
              'Age: ${ageYears(dob!)} years',
              style: TextStyle(
                color: AppColors.primaryBlue,
                fontSize: r.sp(13, tablet: 14, desktop: 15),
              ),
            ),
          ],

          r.gapH(22, tablet: 24, desktop: 26),

          const FormLabel(text: 'Gender'),

          r.gapH(8, tablet: 10, desktop: 12),

          ChipGroup(
            options: genderOptions,
            selected: {gender},
            single: true,
            onTap: onGenderChanged,
            display: (v) => v[0].toUpperCase() + v.substring(1),
          ),
        ],
      ),
    );
  }
}
