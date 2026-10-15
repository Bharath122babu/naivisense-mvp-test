import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'core/routing/app_router.dart';
import 'features/auth/providers/auth_provider.dart';
import 'data/services/console_diagnostics.dart';
import 'core/widgets/startup_intro.dart';
import 'data/services/cloud_demo_service.dart';

final _messengerKey = GlobalKey<ScaffoldMessengerState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ConsoleDiagnostics.install(
    showUserError: () {
      _messengerKey.currentState?.showSnackBar(
        const SnackBar(
          content: Text(
            'Something went wrong. Please try again or refresh the app.',
          ),
        ),
      );
    },
  );
  try {
    AppConstants.validateConfiguration();
    await Hive.initFlutter();
    await Hive.openBox<Map>(AppConstants.boxPendingProofs);
    runApp(const ProviderScope(child: NaiviSenseApp()));
    CloudDemoService.instance.start();
  } catch (error, stack) {
    ConsoleDiagnostics.report(
      error,
      code: 'CLIENT_INITIALIZATION_FAILED',
      stack: stack,
    );
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text(
              'The app could not start. Please refresh or restart it.',
            ),
          ),
        ),
      ),
    );
  }
}

class NaiviSenseApp extends ConsumerWidget {
  const NaiviSenseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final session = ref.watch(authProvider);
    final startupReady =
        session.hasError ||
        (session.hasValue && session.valueOrNull?.status != AuthStatus.unknown);
    ref.listen(authProvider, (_, next) {
      final auth = next.valueOrNull;
      if (auth?.status == AuthStatus.authenticated && auth?.error != null) {
        _messengerKey.currentState?.showSnackBar(
          SnackBar(content: Text(auth!.error!)),
        );
      }
    });
    return MaterialApp.router(
      scaffoldMessengerKey: _messengerKey,
      title: 'NaiviSense',
      theme: AppTheme.light,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      builder: (context, child) => StartupIntroGate(
        ready: startupReady,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
