import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import '../providers/app_providers.dart';
import '../providers/feature_providers.dart';
import '../recurring/recurring_engine.dart';
import '../security/security_service.dart';

/// The real start-up work, in order. The splash shows each label while the
/// step runs and leaves as soon as the last one is done: its duration is the
/// work itself, never a timer.
enum BootStage {
  database('Ouverture de vos données…'),
  settings('Chargement de vos paramètres…'),
  security('Vérification de la sécurité…'),
  schedule('Mise à jour des opérations récurrentes…'),
  ready('Votre espace est prêt');

  const BootStage(this.label);
  final String label;
}

class BootState {
  const BootState(this.stage, {this.error, this.report});

  final BootStage stage;

  /// Set when a step failed; the splash then offers a retry instead of
  /// spinning forever.
  final Object? error;

  /// Recurring operations posted while starting (e.g. the monthly bank fee
  /// on the 1st), announced once the dashboard is visible.
  final RecurringRunReport? report;

  bool get ready => stage == BootStage.ready && error == null;
  bool get failed => error != null;

  /// 0 → 1 across the steps; drives the splash's progress bar.
  double get progress => stage.index / (BootStage.values.length - 1);
}

class AppBootstrap extends Notifier<BootState> {
  Future<void>? _running;

  @override
  BootState build() => const BootState(BootStage.database);

  /// Idempotent: the gate may call it on every build without restarting.
  Future<void> start() => _running ??= _run();

  Future<void> retry() {
    _running = null;
    state = const BootState(BootStage.database);
    return start();
  }

  void _enter(BootStage stage) => state = BootState(stage);

  Future<void> _run() async {
    try {
      // 1. Database: opening runs the migrations (v1 → v2 on an existing
      //    phone) and the first-launch seed, so it is awaited here rather
      //    than discovered by the first screen.
      _enter(BootStage.database);
      await initializeDateFormatting('fr');
      Intl.defaultLocale = 'fr';
      await ref.read(databaseProvider).customSelect('SELECT 1').get();

      // 2. Settings: theme, currency and lock preferences.
      _enter(BootStage.settings);
      final settings = await ref.read(settingsProvider.future);

      // 3. Security: decide *before* anything is shown whether the PIN
      //    screen comes first, so the dashboard never flashes underneath.
      _enter(BootStage.security);
      final hasPin = await ref.read(securityServiceProvider).hasPin();
      final lock = ref.read(lockProvider.notifier);
      if (hasPin && settings.pinEnabled) {
        lock.lock();
      } else {
        lock.unlock();
      }

      // 4. Recurring operations due since the last launch (the monthly bank
      //    fee on the 1st). Bounded: a slow run is finished on resume rather
      //    than holding the user on the splash.
      _enter(BootStage.schedule);
      RecurringRunReport? report;
      try {
        report = await ref
            .read(recurringEngineProvider)
            .runDue()
            .timeout(const Duration(seconds: 4));
      } on TimeoutException {
        debugPrint('FinTrack: recurring catch-up continues in background');
      }

      state = BootState(BootStage.ready, report: report);
    } catch (e, st) {
      debugPrint('FinTrack: start-up failed at ${state.stage}: $e\n$st');
      state = BootState(state.stage, error: e);
      _running = null;
    }
  }
}

final bootstrapProvider =
    NotifierProvider<AppBootstrap, BootState>(AppBootstrap.new);
