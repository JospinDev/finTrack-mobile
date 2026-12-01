import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fintrack/core/database/database.dart';
import 'package:fintrack/core/providers/app_providers.dart';
import 'package:fintrack/core/utils/ids.dart';
import 'package:fintrack/core/database/enums.dart';
import 'package:fintrack/features/goals/goals_page.dart';
import 'package:fintrack/features/wallets/wallet_detail_page.dart';
import 'package:fintrack/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

/// Regression: opening an input sheet, focusing its field, then pressing the
/// system back button used to dispose the field's controller while the sheet
/// was still animating out — a crash ('_dependents.isEmpty') on the phone.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr');
    Intl.defaultLocale = 'fr';
  });

  testWidgets('goal contribution: back while typing does not crash',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2408);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.into(db.savingsGoals).insert(SavingsGoalsCompanion.insert(
          id: Ids.newId(),
          name: 'Ordinateur',
          targetMinor: 1500000,
          currencyCode: 'BIF',
          manualSavedMinor: const Value(100000),
        ));

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(theme: FinTheme.light(), home: const GoalsPage()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ajouter une épargne'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '250');
    await tester.pump();

    // System back button, exactly as on the phone.
    await tester.binding.handlePopRoute();
    // Walk through the closing animation frame by frame.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Ordinateur'), findsOneWidget);
    // Nothing was saved: back means cancel.
    expect(await db.select(db.goalContributions).get(), isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  });

  testWidgets('balance reconciliation: back while typing does not crash',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2408);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final me = (await db.select(db.persons).get()).single;
    final walletId = Ids.newId();
    await db.into(db.wallets).insert(WalletsCompanion.insert(
          id: walletId,
          personId: me.id,
          name: 'BANCOBU',
          walletType: WalletType.bank.name,
          currencyCode: 'BIF',
          initialBalanceMinor: const Value(100000),
          cachedBalanceMinor: const Value(100000),
        ));

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(
        theme: FinTheme.light(),
        home: WalletDetailPage(walletId: walletId),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rapprocher le solde'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '97500');
    await tester.pump();

    await tester.binding.handlePopRoute();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(await db.select(db.transactions).get(), isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  });
}
