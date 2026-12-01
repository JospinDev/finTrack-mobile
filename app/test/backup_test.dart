import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fintrack/core/backup/backup_service.dart';
import 'package:fintrack/core/database/database.dart';
import 'package:fintrack/core/database/enums.dart';
import 'package:fintrack/core/ledger/ledger_models.dart';
import 'package:fintrack/core/ledger/ledger_service.dart';
import 'package:fintrack/core/money/money.dart';
import 'package:fintrack/core/utils/ids.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// §17: "Sauvegarder → vérifiée", "Restaurer → données récupérées",
/// "Restaurer une sauvegarde corrompue → refus". Plus the case the Drive
/// backup exists for: restoring on a different phone.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late AppDatabase phoneA;
  late String wallet;

  // Few iterations keep the suite fast; the derivation logic is identical.
  BackupService service(AppDatabase db) => BackupService(db, iterations: 1000);

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tmp = await Directory.systemTemp.createTemp('fintrack-backup-');
    phoneA = AppDatabase.forTesting(NativeDatabase.memory());

    final me = Ids.newId();
    await phoneA.into(phoneA.persons).insert(
        PersonsCompanion.insert(id: me, fullName: 'Jospin', isSelf: const Value(true)));
    wallet = Ids.newId();
    await phoneA.into(phoneA.wallets).insert(WalletsCompanion.insert(
          id: wallet,
          personId: me,
          name: 'EcoCash',
          walletType: WalletType.mobileMoney.name,
          currencyCode: 'BIF',
          initialBalanceMinor: const Value(500000),
          cachedBalanceMinor: const Value(500000),
        ));
    await LedgerService(phoneA).post(OutflowDraft(
      walletId: wallet,
      amount: const Money(100000, 'BIF'),
      fee: const Money(2000, 'BIF'),
      type: TxType.withdrawal,
      date: DateTime(2026, 12, 1),
    ));
    await phoneA.setSetting('pinEnabled', 'true');
  });

  tearDown(() async {
    await phoneA.close();
    await tmp.delete(recursive: true);
  });

  test('refuses to back up before a password exists', () async {
    expect(
      () => service(phoneA).createBackup(destinationDir: tmp.path),
      throwsA(isA<BackupPasswordRequired>()),
    );
  });

  test('round-trips on the same phone without asking the password', () async {
    final s = service(phoneA);
    await s.setPassword('motdepasse-solide');
    final file = await s.createBackup(destinationDir: tmp.path);

    final inspection = await s.inspect(file.path);
    expect(inspection.isValid, isTrue);
    expect(inspection.rowCount, greaterThan(0));
  });

  test('restores on a NEW phone with the password', () async {
    await service(phoneA).setPassword('motdepasse-solide');
    final file = await service(phoneA).createBackup(destinationDir: tmp.path);

    // New phone: empty keystore, empty database.
    FlutterSecureStorage.setMockInitialValues({});
    final phoneB = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(phoneB.close);
    final b = service(phoneB);

    final locked = await b.inspect(file.path);
    expect(locked.needsPassword, isTrue);

    final wrong = await b.inspect(file.path, password: 'pas-le-bon');
    expect(wrong.isValid, isFalse);
    expect(wrong.wrongPassword, isTrue);

    final ok = await b.inspect(file.path, password: 'motdepasse-solide');
    expect(ok.isValid, isTrue);

    final result = await b.restore(ok, confirmed: true);
    expect(result.ok, isTrue, reason: result.error);

    // Balances are rebuilt from the entries, not trusted from the archive.
    expect((await LedgerService(phoneB).balanceOf(wallet)).minor, 398000);
  });

  test('a corrupted archive is refused and nothing is written', () async {
    final s = service(phoneA);
    await s.setPassword('motdepasse-solide');
    final file = await s.createBackup(destinationDir: tmp.path);

    final bytes = await File(file.path).readAsBytes();
    bytes[bytes.length - 20] ^= 0xFF; // flip one ciphertext byte
    final corrupt = File('${tmp.path}/corrupt.ftbk');
    await corrupt.writeAsBytes(bytes);

    final inspection = await s.inspect(corrupt.path);
    expect(inspection.isValid, isFalse);
    expect(inspection.error, contains('corrompue'));

    final result = await s.restore(inspection, confirmed: true);
    expect(result.ok, isFalse);
    expect(await phoneA.select(phoneA.transactions).get(), hasLength(1));
  });

  test('restore requires explicit confirmation', () async {
    final s = service(phoneA);
    await s.setPassword('motdepasse-solide');
    final file = await s.createBackup(destinationDir: tmp.path);
    final ok = await s.inspect(file.path);

    final result = await s.restore(ok, confirmed: false);
    expect(result.ok, isFalse);
  });

  test('an archive from a newer schema is refused', () async {
    final s = service(phoneA);
    await s.setPassword('motdepasse-solide');
    final file = await s.createBackup(destinationDir: tmp.path);

    final raw = await File(file.path).readAsBytes();
    final nl = raw.indexOf(10);
    final header = String.fromCharCodes(raw.sublist(0, nl))
        .replaceFirst('"schemaVersion":2', '"schemaVersion":99');
    final future = File('${tmp.path}/future.ftbk');
    await future.writeAsBytes([...header.codeUnits, ...raw.sublist(nl)]);

    final inspection = await s.inspect(future.path);
    expect(inspection.isValid, isFalse);
    expect(inspection.error, contains('plus récente'));
  });

  test('device settings survive a restore', () async {
    final s = service(phoneA);
    await s.setPassword('motdepasse-solide');
    final file = await s.createBackup(destinationDir: tmp.path);

    // This phone has since turned its PIN off and linked Drive.
    await phoneA.setSetting('pinEnabled', 'false');
    await phoneA.setSetting('driveConnected', 'true');

    final ok = await s.inspect(file.path);
    final result = await s.restore(ok, confirmed: true);
    expect(result.ok, isTrue, reason: result.error);

    expect(await phoneA.settingValue('pinEnabled'), 'false');
    expect(await phoneA.settingValue('driveConnected'), 'true');
  });
}
