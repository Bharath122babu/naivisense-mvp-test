import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../data/services/error_handler_service.dart';

class AccountMenu extends StatelessWidget {
  const AccountMenu({super.key, this.color});
  final Color? color;
  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Account settings',
    icon: Icon(Icons.manage_accounts_outlined, color: color),
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'password', child: Text('Change password')),
      PopupMenuItem(value: 'all', child: Text('Sign out of all devices')),
    ],
    onSelected: (value) async {
      if (value == 'password') {
        context.push('/change-password');
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Sign out everywhere?'),
          content: const Text(
            'This device and your other devices will need to sign in again.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Sign out'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
      try {
        await ProviderScope.containerOf(
          context,
          listen: false,
        ).read(authProvider.notifier).logoutEverywhere();
      } catch (error) {
        if (context.mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(ErrorHandlerService.handle(error).message)),
          );
      }
    },
  );
}
