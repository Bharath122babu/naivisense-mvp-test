import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:naivisense/features/center_head/widgets/chip_group.dart';
import 'package:naivisense/features/center_head/widgets/enrollment_section_card.dart';
import 'package:naivisense/features/center_head/widgets/form_label.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../shared/widgets/document_upload_tile.dart';

/// Final step — unchanged content, split out of the old
/// `Step4AvailabilityDocuments` (its "Documents" half) now that
/// Availability has its own step and Mail Setup is a new one between
/// them. Every document upload here stays optional, same as before —
/// `EnrollTherapistSchema` has no document fields at all; these go
/// through the separate `uploadTherapistDocument` calls after the
/// account itself is created.
class Step6Documents extends StatelessWidget {
  final bool enabled;
  final List<String> pendingDocumentTypes;
  final bool editing;
  final String? profileName, degreeName, identityName;
  final VoidCallback? onProfileRemove, onDegreeRemove, onIdentityRemove;
  final Uint8List? profileBytes;
  final Uint8List? degreeBytes;
  final Uint8List? identityBytes;

  final VoidCallback onProfileTap;
  final VoidCallback onDegreeTap;
  final VoidCallback onIdentityTap;

  final List<String> proofTypeOptions;
  final String identityProofType;
  final ValueChanged<String> onProofTypeChanged;

  const Step6Documents({
    super.key,
    this.enabled = true,
    this.pendingDocumentTypes = const [],
    this.editing = false,
    this.profileName,
    this.degreeName,
    this.identityName,
    this.onProfileRemove,
    this.onDegreeRemove,
    this.onIdentityRemove,
    required this.profileBytes,
    required this.degreeBytes,
    required this.identityBytes,
    required this.onProfileTap,
    required this.onDegreeTap,
    required this.onIdentityTap,
    required this.proofTypeOptions,
    required this.identityProofType,
    required this.onProofTypeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return EnrollmentSectionCard(
      title: 'Documents',
      icon: Icons.folder_copy_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'All documents are optional. Maximum 10 MB each. Photo: JPG, PNG or WebP. Certificate and identity: PDF, JPG, PNG or WebP.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: r.sp(13, tablet: 14, desktop: 15),
            ),
          ),

          if (editing)
            const Text(
              'Only new replacements selected here are uploaded. Existing saved documents are kept when no replacement is selected.',
            ),
          r.gapH(16, tablet: 18, desktop: 20),

          const FormLabel(text: 'Profile Photo'),
          r.gapH(8, tablet: 10, desktop: 12),
          DocumentUploadTile(
            label: 'Profile Photo',
            icon: Icons.account_circle_outlined,
            bytes: profileBytes,
            filename: profileName,
            enabled:
                enabled &&
                (pendingDocumentTypes.isEmpty ||
                    pendingDocumentTypes.contains('photo')),
            status: !enabled
                ? 'Saving…'
                : pendingDocumentTypes.isEmpty
                ? null
                : pendingDocumentTypes.contains('photo')
                ? 'Upload failed — retry needed'
                : 'Saved',
            onRemove: onProfileRemove,
            onTap: onProfileTap,
          ),

          r.gapH(14, tablet: 16, desktop: 18),

          const FormLabel(text: 'Degree / Certificate'),
          r.gapH(8, tablet: 10, desktop: 12),
          DocumentUploadTile(
            label: 'Degree Certificate',
            icon: Icons.workspace_premium_outlined,
            bytes: degreeBytes,
            filename: degreeName,
            enabled:
                enabled &&
                (pendingDocumentTypes.isEmpty ||
                    pendingDocumentTypes.contains('degree')),
            status: !enabled
                ? 'Saving…'
                : pendingDocumentTypes.isEmpty
                ? null
                : pendingDocumentTypes.contains('degree')
                ? 'Upload failed — retry needed'
                : 'Saved',
            onRemove: onDegreeRemove,
            onTap: onDegreeTap,
          ),

          r.gapH(20, tablet: 22, desktop: 24),

          const FormLabel(text: 'Identity Proof Type'),
          r.gapH(8, tablet: 10, desktop: 12),
          ChipGroup(
            enabled: enabled && pendingDocumentTypes.isEmpty,
            options: proofTypeOptions,
            selected: {identityProofType},
            single: true,
            onTap: (value) {
              if (enabled) onProofTypeChanged(value);
            },
            display: (v) => switch (v) {
              'aadhar' => 'Aadhar',
              'pan' => 'PAN Card',
              'passport' => 'Passport',
              'driving_license' => 'Driving Licence',
              _ => v,
            },
          ),

          r.gapH(14, tablet: 16, desktop: 18),

          DocumentUploadTile(
            label: 'Identity Proof',
            icon: Icons.credit_card_outlined,
            bytes: identityBytes,
            filename: identityName,
            enabled:
                enabled &&
                (pendingDocumentTypes.isEmpty ||
                    pendingDocumentTypes.contains('identity')),
            status: !enabled
                ? 'Saving…'
                : pendingDocumentTypes.isEmpty
                ? null
                : pendingDocumentTypes.contains('identity')
                ? 'Upload failed — retry needed'
                : 'Saved',
            onRemove: onIdentityRemove,
            onTap: onIdentityTap,
          ),
        ],
      ),
    );
  }
}
