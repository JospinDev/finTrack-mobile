import 'package:drift/native.dart';
import 'package:fintrack/core/bootstrap/app_bootstrap.dart';
import 'package:fintrack/core/database/database.dart';
import 'package:fintrack/core/providers/app_providers.dart';
import 'package:fintrack/core/security/security_service.dart';
import 'package:fintrack/features/splash/splash_screen.dart';
import 'package:fintrack/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoLockSecurity extends SecurityService {
  @override
  Future<bool> hasPin() async => false;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<void> pumpSplash(
    WidgetTester tester, {
    required Size physical,
    required double dpr,
    required BootState state,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = physical;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: SplashScreen(state: state, onRetry: () {}),
        ),
      ),
    );
    // The spinner never settles: pump a few frames instead.
    await tester.pump(const Duration(milliseconds: 400));
  }

  final cases = <String, (Size, double, double)>{
    'Galaxy A13': (const Size(1080, 2408), 2.625, 1.0),
    'petit téléphone 360x640': (const Size(720, 1280), 2.0, 1.0),
    'police agrandie 130 %': (const Size(1080, 2408), 2.625, 1.3),
  };

  for (final entry in cases.entries) {
    final (size, dpr, scale) = entry.value;

    testWidgets('fits without overflow: ${entry.key}', (tester) async {
      for (final state in [
        const BootState(BootStage.database),
        const BootState(BootStage.schedule),
        BootState(BootStage.database, error: StateError('disque plein')),
      ]) {
        await pumpSplash(tester,
            physical: size, dpr: dpr, state: state, textScale: scale);
        expect(tester.takeException(), isNull,
            reason: '${entry.key}, stage ${state.stage}, failed=${state.failed}');
      }
    });
  }

  testWidgets('shows the brand and the real step being performed',
      (tester) async {
    await pumpSplash(tester,
        physical: const Size(1080, 2408),
        dpr: 2.625,
        state: const BootState(BootStage.security));

    expect(find.text('Fin'), findsOneWidget);
    expect(find.text('Track'), findsOneWidget);
    expect(find.text('Suivez • Gérez • Économisez'), findsOneWidget);
    expect(find.text('Hors ligne'), findsOneWidget);
    expect(find.text(BootStage.security.label), findsOneWidget);
  });

  testWidgets('a failed start-up offers a retry instead of spinning forever',
      (tester) async {
    var retried = false;
    tester.view.physicalSize = const Size(1080, 2408);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: SplashScreen(
        state: BootState(BootStage.database, error: StateError('x')),
        onRetry: () => retried = true,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.text('Réessayer'));
    expect(retried, isTrue);
  });

  testWidgets('the database failing to open shows the error on the splash',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2408);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final broken = AppDatabase.forTesting(NativeDatabase.memory(
      setup: (_) => throw StateError('base illisible'),
    ));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(broken),
        securityServiceProvider.overrideWithValue(_NoLockSecurity()),
      ],
      child: const FinTrackApp(),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Impossible d’ouvrir votre espace'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    // The dashboard was never built on top of a broken database.
    expect(find.text('Mon patrimoine'), findsNothing);
  });

  testWidgets('leaves as soon as start-up is done: no artificial delay',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2408);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        securityServiceProvider.overrideWithValue(_NoLockSecurity()),
      ],
      child: const FinTrackApp(),
    ));
    expect(find.byType(SplashScreen), findsOneWidget);

    // Start-up on an in-memory database takes a few frames; then only the
    // 480 ms cross-fade remains. Well under a second in total.
    var elapsed = Duration.zero;
    const step = Duration(milliseconds: 50);
    while (find.byType(SplashScreen).evaluate().isNotEmpty &&
        elapsed < const Duration(seconds: 3)) {
      await tester.pump(step);
      elapsed += step;
    }
    expect(find.byType(SplashScreen), findsNothing);
    expect(elapsed, lessThan(const Duration(milliseconds: 1000)),
        reason: 'splash stayed $elapsed');
    expect(find.text('Mon patrimoine'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  });
}
