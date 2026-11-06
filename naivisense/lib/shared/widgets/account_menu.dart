import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../data/models/user.dart';
import '../../data/services/error_handler_service.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/therapist/screens/therapist_profile_screen.dart';

/// Standardized, accessible account and profile menu providing unified
/// user identity display, profile routing, password management, and logout.
class AccountMenu extends ConsumerWidget {
  final Color? color;
  final bool showInitialsIcon;

  const AccountMenu({
    super.key,
    this.color,
    this.showInitialsIcon = false,
  });

  static String formatRole(String role) {
    return switch (role.toLowerCase()) {
      'platform_admin' => 'Platform Admin',
      'center_head' => 'Centre Head',
      'lead_therapist' => 'Lead Therapist',
      'therapist' => 'Therapist',
      'clinical_psychologist' => 'Clinical Psychologist',
      'dietician' => 'Dietician',
      'parent' => 'Parent',
      _ => role.replaceAll('_', ' '),
    };
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'U';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0][0] + parts[parts.length - 1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).valueOrNull?.user;
    final initials = _initials(user?.name ?? 'User');

    Widget iconWidget;
    if (showInitialsIcon && user != null) {
      iconWidget = Container(
        width: 34,
        height: 34,
        decoration: const BoxDecoration(
          color: AppColors.primaryBlueLight,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Text(
          initials,
          style: const TextStyle(
            color: AppColors.primaryBlue,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      );
    } else {
      iconWidget = Icon(
        Icons.account_circle_outlined,
        color: color ?? AppColors.textPrimary,
        size: 26,
      );
    }

    return PopupMenuButton<String>(
      tooltip: 'Account & profile',
      icon: iconWidget,
      offset: const Offset(0, 44),
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.borderMd,
        side: const BorderSide(color: AppColors.cardBorder),
      ),
      elevation: 4,
      itemBuilder: (_) => [
        // User identity header
        PopupMenuItem<String>(
          enabled: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.primaryBlue,
                  child: Text(
                    initials,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        user?.name ?? 'User Account',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlueLight,
                          borderRadius: AppRadius.borderXs,
                        ),
                        child: Text(
                          formatRole(user?.role ?? ''),
                          style: const TextStyle(
                            color: AppColors.primaryBlue,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (user != null && user.phone.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          user.phone,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const PopupMenuDivider(),

        // Role specific profile navigation
        if (user?.role == 'therapist')
          const PopupMenuItem<String>(
            value: 'therapist_profile',
            child: Row(
              children: [
                Icon(Icons.person_outline, size: 20, color: AppColors.textPrimary),
                SizedBox(width: AppSpacing.sm),
                Text('My Clinical Profile'),
              ],
            ),
          ),

        if (user?.role == 'center_head')
          const PopupMenuItem<String>(
            value: 'centre_profile',
            child: Row(
              children: [
                Icon(Icons.business_outlined, size: 20, color: AppColors.textPrimary),
                SizedBox(width: AppSpacing.sm),
                Text('Centre Profile & Settings'),
              ],
            ),
          ),

        const PopupMenuItem<String>(
          value: 'password',
          child: Row(
            children: [
              Icon(Icons.lock_outline, size: 20, color: AppColors.textPrimary),
              SizedBox(width: AppSpacing.sm),
              Text('Change Password'),
            ],
          ),
        ),

        const PopupMenuDivider(),

        const PopupMenuItem<String>(
          value: 'logout',
          child: Row(
            children: [
              Icon(Icons.logout_rounded, size: 20, color: AppColors.error),
              SizedBox(width: AppSpacing.sm),
              Text(
                'Sign Out',
                style: TextStyle(
                  color: AppColors.error,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),

        const PopupMenuItem<String>(
          value: 'logout_all',
          child: Row(
            children: [
              Icon(Icons.devices_outlined, size: 20, color: AppColors.textSecondary),
              SizedBox(width: AppSpacing.sm),
              Text(
                'Sign Out Everywhere',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ],
      onSelected: (value) async {
        switch (value) {
          case 'therapist_profile':
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const TherapistProfileScreen(),
              ),
            );
            break;

          case 'centre_profile':
            context.push('/centre-profile');
            break;

          case 'password':
            context.push('/change-password');
            break;

          case 'logout':
            await ref.read(authProvider.notifier).logout();
            break;

          case 'logout_all':
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (dialog) => AlertDialog(
                title: const Text('Sign out everywhere?'),
                content: const Text(
                  'This device and all your other devices will need to sign in again.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: const Text('Sign out everywhere'),
                  ),
                ],
              ),
            );

            if (confirmed != true || !context.mounted) return;

            try {
              await ref.read(authProvider.notifier).logoutEverywhere();
            } catch (error) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(ErrorHandlerService.handle(error).message),
                  ),
                );
              }
            }
            break;
        }
      },
    );
  }
}
