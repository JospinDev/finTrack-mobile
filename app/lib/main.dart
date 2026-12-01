import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'app_router.dart';
import 'core/backup/drive_service.dart';
import 'core/providers/app_providers.dart';
import 'core/providers/feature_providers.dart';
import 'core/security/security_service.dart';
import 'core/theme/app_theme.dart';
import 'features/settings/lock_screen.dart';

/// Lets background jobs (automatic fees, backups) report to whichever screen
/// is showing, without holding a BuildContext.
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // French formatting is loaded eagerly: every amount and date in the app
  // goes through it, and a late load would make the first frame flash.
  initializeDateFormatting('fr');
  Intl.defaultLocale = 'fr';

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ),
  );
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  runApp(const ProviderScope(child: FinTrackApp()));
}

class FinTrackApp extends ConsumerWidget {
  const FinTrackApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsValueProvider);

    return MaterialApp.router(
      title: 'FinTrack',
      debugShowCheckedModeBanner: false,
      theme: FinTheme.light(),
      darkTheme: FinTheme.dark(),
      themeMode: settings.themeMode,
      routerConfig: appRouter,
      scaffoldMessengerKey: rootMessengerKey,
      builder: (context, child) => _AppGate(child: child ?? const SizedBox()),
    );
  }
}

/// Wraps the whole app with the lock gate and the idle timer.
///
/// Two behaviours live here so no individual screen has to think about them:
/// the lock screen covers everything while the app is locked, and any touch
/// anywhere resets the inactivity countdown (§10.2).
class _AppGate extends ConsumerStatefulWidget {
  const _AppGate({required this.child});
  final Widget child;

  @override
  ConsumerState<_AppGate> createState() => _AppGateState();
}

class _AppGateState extends ConsumerState<_AppGate>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _resolveInitialLock();
      _runBackgroundJobs();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// With no PIN configured there is nothing to unlock, so the app opens
  /// straight onto the dashboard rather than showing a keypad nobody set.
  Future<void> _resolveInitialLock() async {
    final hasPin = await ref.read(securityServiceProvider).hasPin();
    final enabled = ref.read(settingsValueProvider).pinEnabled;
    if (!hasPin || !enabled) {
      ref.read(lockProvider.notifier).unlock();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(lockProvider.notifier).onResume();
      _runBackgroundJobs();
    } else if (state == AppLifecycleState.paused) {
      // Hide balances again whenever the app leaves the foreground, so a
      // screenshot in the task switcher does not expose them.
      if (ref.read(settingsValueProvider).hideBalancesByDefault) {
        ref.read(balanceVisibleProvider.notifier).hide();
      }
    }
  }

  /// Catches up recurring operations (monthly bank fees on the 1st, rent…)
  /// and, when enabled, sends the daily Drive backup. Both are idempotent:
  /// running them on every resume can never charge or upload twice.
  Future<void> _runBackgroundJobs() async {
    try {
      final report = await ref.read(recurringEngineProvider).runDue();
      if (!report.isEmpty) {
        final first = report.posted.first;
        rootMessengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text(
              report.count == 1
                  ? '${first.rule.name} enregistré automatiquement'
                  : '${report.count} opérations récurrentes enregistrées '
                      'automatiquement',
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('FinTrack: recurring run failed: $e');
    }
    unawaited(ref.read(driveServiceProvider).autoBackupIfDue());
  }

  @override
  Widget build(BuildContext context) {
    final locked = ref.watch(lockProvider).locked;

    return Listener(
      onPointerDown: (_) => ref.read(lockProvider.notifier).touch(),
      child: Stack(
        // Without this the Navigator receives loose constraints and the whole
        // app shrink-wraps instead of filling the screen.
        fit: StackFit.expand,
        children: [
          widget.child,
          if (locked)
            // The lock screen is a full-screen overlay rather than a route:
            // the navigation stack underneath is preserved, so unlocking
            // returns the user exactly where they were.
            const Positioned.fill(
              child: Material(child: LockScreen()),
            ),
        ],
      ),
    );
  }
}
