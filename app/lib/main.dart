import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_router.dart';
import 'core/backup/drive_service.dart';
import 'core/bootstrap/app_bootstrap.dart';
import 'core/providers/app_providers.dart';
import 'core/providers/feature_providers.dart';
import 'core/recurring/recurring_engine.dart';
import 'core/security/security_service.dart';
import 'core/theme/app_theme.dart';
import 'features/settings/lock_screen.dart';
import 'features/splash/splash_screen.dart';

/// Lets background jobs (automatic fees, backups) report to whichever screen
/// is showing, without holding a BuildContext.
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ),
  );
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // No awaited work here: the first Flutter frame is the splash, painted in
  // the same navy as the native launch screen, and everything slow happens
  // behind it in AppBootstrap.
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

/// Wraps the whole app: the splash until start-up is done, then the lock gate
/// and the idle timer, so no individual screen has to think about them.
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
    // Providers cannot change while the tree is building, so start-up is
    // kicked off right after the first frame — the splash is already shown.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => ref.read(bootstrapProvider.notifier).start(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!ref.read(bootstrapProvider).ready) return;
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

  /// On resume: catches up recurring operations and, when enabled, sends the
  /// daily Drive backup. Both are idempotent — never charged or sent twice.
  Future<void> _runBackgroundJobs() async {
    try {
      _announce(await ref.read(recurringEngineProvider).runDue());
    } catch (e) {
      debugPrint('FinTrack: recurring run failed: $e');
    }
    unawaited(ref.read(driveServiceProvider).autoBackupIfDue());
  }

  void _announce(RecurringRunReport? report) {
    if (report == null || report.isEmpty) return;
    rootMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(
          report.count == 1
              ? '${report.posted.first.rule.name} enregistré automatiquement'
              : '${report.count} opérations récurrentes enregistrées '
                  'automatiquement',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final boot = ref.watch(bootstrapProvider);

    // Start-up just finished: say what was posted while starting, and let
    // the daily backup run in the background.
    ref.listen<BootState>(bootstrapProvider, (previous, next) {
      if (previous?.ready != true && next.ready) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _announce(next.report);
          unawaited(ref.read(driveServiceProvider).autoBackupIfDue());
        });
      }
    });

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 480),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      // The default layout is a loose Stack, which would let the app
      // shrink-wrap — the very bug that once left the screen blank.
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 1.02, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: boot.ready
          ? KeyedSubtree(key: const ValueKey('app'), child: _unlockedApp())
          : AnnotatedRegion<SystemUiOverlayStyle>(
              key: const ValueKey('splash'),
              value: SystemUiOverlayStyle.light,
              child: SplashScreen(
                state: boot,
                onRetry: () => ref.read(bootstrapProvider.notifier).retry(),
              ),
            ),
    );
  }

  Widget _unlockedApp() {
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
            // A full-screen overlay rather than a route: the navigation stack
            // underneath is preserved, so unlocking returns the user exactly
            // where they were.
            const Positioned.fill(
              child: Material(child: LockScreen()),
            ),
        ],
      ),
    );
  }
}
