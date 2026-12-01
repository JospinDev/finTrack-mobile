import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fintrack/core/database/database.dart';
import 'package:fintrack/core/database/enums.dart';
import 'package:fintrack/core/money/money.dart';
import 'package:fintrack/core/recurring/recurring_engine.dart';
import 'package:fintrack/core/utils/ids.dart';
import 'package:flutter_test/flutter_test.dart';

/// The phone already holds a v1 database with real data. Opening it with the
/// v2 app must add the new columns and keep every existing row.
void main() {
  test('a v1 database upgrades to v2 without losing data', () async {
    final dir = await Directory.systemTemp.createTemp('fintrack-migration-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/fintrack.sqlite');

    // ── Build a genuine v1 file: current schema minus the v2 columns. ──
    final v1 = AppDatabase.forTesting(NativeDatabase(file));
    final walletId = Ids.newId();
    final me = (await v1.select(v1.persons).get()).single;
    await v1.into(v1.wallets).insert(WalletsCompanion.insert(
          id: walletId,
          personId: me.id,
          name: 'BANCOBU',
          walletType: WalletType.bank.name,
          currencyCode: 'BIF',
          initialBalanceMinor: const Value(750000),
          cachedBalanceMinor: const Value(750000),
        ));
    for (final (table, column) in const [
      ('transactions', 'recurring_id'),
      ('recurring_transactions', 'source'),
      ('recurring_transactions', 'day_of_month'),
      ('recurring_transactions', 'last_run_on'),
      ('recurring_transactions', 'occurrences'),
      ('budgets', 'last_alert_level'),
      ('budgets', 'last_alert_period_start'),
    ]) {
      await v1.customStatement('ALTER TABLE $table DROP COLUMN $column');
    }
    await v1.customStatement('PRAGMA user_version = 1');
    await v1.close();

    // ── Open it as the v2 app does on the phone. ──
    final v2 = AppDatabase.forTesting(NativeDatabase(file));
    addTearDown(v2.close);

    final version = await v2.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, 2);

    // Existing data is intact (and the seed did not run a second time).
    expect(await v2.select(v2.persons).get(), hasLength(1));
    final wallet = await (v2.select(v2.wallets)
          ..where((w) => w.id.equals(walletId)))
        .getSingle();
    expect(wallet.initialBalanceMinor, 750000);
    expect(await v2.select(v2.categories).get(), hasLength(20));

    // The v2 features work on the migrated file.
    await RecurringEngine(v2).setWalletFee(
      walletId: walletId,
      walletName: 'BANCOBU',
      currencyCode: 'BIF',
      amount: const Money(5000, 'BIF'),
      today: DateTime(2026, 11, 30),
    );
    final report = await RecurringEngine(v2).runDue(now: DateTime(2026, 12, 2));
    expect(report.count, 1);
    expect(
      (await v2.select(v2.transactions).getSingle()).recurringId,
      isNotNull,
    );
  });
}
