import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show OrderingTerm, TableInfo, Value, Variable;
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/database.dart';
import '../ledger/ledger_service.dart';
import '../providers/app_providers.dart';
import '../utils/ids.dart';

/// Encrypted backup and restore (§9.3, BR-014, BR-015).
///
/// The archive is a single file with a plaintext JSON header (so integrity and
/// version can be checked *before* anything is decrypted or written) followed
/// by the AES-256-CBC ciphertext of the exported data. Three rules from the
/// spec are enforced here:
///
///  * backups are always encrypted (BR-015);
///  * the checksum is verified before a restore, and a corrupted archive is
///    refused rather than partially applied (§17);
///  * a restore never happens without an explicit confirmation from the
///    caller, and the current database is snapshotted first (BR-014,
///    decision 8).
class BackupService {
  BackupService(this.db);

  final AppDatabase db;

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
  );
  static const _kBackupKey = 'backup_key_v1';
  static const magic = 'FINTRACK-BACKUP';
  static const formatVersion = 1;

  // ─────────────────────────────── Export ─────────────────────────────────

  /// Writes an encrypted archive and records it in the backup history.
  Future<BackupFile> createBackup({String? destinationDir}) async {
    final payload = await _exportJson();
    final plaintext = utf8.encode(jsonEncode(payload));

    final key = await _key();
    final iv = enc.IV.fromSecureRandom(16);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    final cipher = encrypter.encryptBytes(plaintext, iv: iv);

    // The checksum covers the plaintext, so a restore proves it recovered
    // exactly what was backed up.
    final checksum = sha256.convert(plaintext).toString();

    final header = jsonEncode({
      'magic': magic,
      'formatVersion': formatVersion,
      'schemaVersion': db.schemaVersion,
      'createdAt': DateTime.now().toIso8601String(),
      'checksum': checksum,
      'iv': base64.encode(iv.bytes),
      'tableCount': payload['tables'] is Map
          ? (payload['tables'] as Map).length
          : 0,
      'rowCount': payload['rowCount'],
    });

    final dir = destinationDir != null
        ? Directory(destinationDir)
        : await getApplicationDocumentsDirectory();
    await dir.create(recursive: true);

    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[:.]'), '-')
        .substring(0, 19);
    final file = File(p.join(dir.path, 'fintrack-$stamp.ftbk'));

    // Header line then ciphertext: readable enough to validate, opaque
    // enough that the financial data never sits in the clear.
    final sink = file.openWrite();
    sink.writeln(header);
    sink.add(cipher.bytes);
    await sink.flush();
    await sink.close();

    final size = await file.length();

    await db.into(db.backupHistories).insert(
          BackupHistoriesCompanion.insert(
            id: Ids.newId(),
            fileName: p.basename(file.path),
            sizeBytes: Value(size),
            checksum: Value(checksum),
            status: const Value('completed'),
            destination: const Value('local'),
            schemaVersion: Value(db.schemaVersion),
            appVersion: const Value('1.0.0'),
          ),
        );

    return BackupFile(
      path: file.path,
      sizeBytes: size,
      checksum: checksum,
      createdAt: DateTime.now(),
      rowCount: payload['rowCount'] as int,
    );
  }

  // ─────────────────────────────── Inspect ────────────────────────────────

  /// Reads and validates an archive without touching the database.
  /// Returns null when the file is not a FinTrack backup or fails integrity.
  Future<BackupInspection> inspect(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      return const BackupInspection.invalid('Fichier introuvable.');
    }

    try {
      final bytes = await file.readAsBytes();
      final newline = bytes.indexOf(10); // '\n'
      if (newline <= 0) {
        return const BackupInspection.invalid(
          'Ce fichier n’est pas une sauvegarde FinTrack.',
        );
      }

      final header = jsonDecode(
        utf8.decode(bytes.sublist(0, newline)),
      ) as Map<String, dynamic>;

      if (header['magic'] != magic) {
        return const BackupInspection.invalid(
          'Ce fichier n’est pas une sauvegarde FinTrack.',
        );
      }
      if ((header['formatVersion'] as int? ?? 0) > formatVersion) {
        return const BackupInspection.invalid(
          'Cette sauvegarde provient d’une version plus récente de '
          'l’application. Mettez FinTrack à jour avant de la restaurer.',
        );
      }

      final cipherBytes = bytes.sublist(newline + 1);
      final key = await _key();
      final iv = enc.IV(base64.decode(header['iv'] as String));
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));

      final List<int> plain;
      try {
        plain = encrypter.decryptBytes(enc.Encrypted(cipherBytes), iv: iv);
      } catch (_) {
        return const BackupInspection.invalid(
          'Déchiffrement impossible : la sauvegarde a été créée sur un '
          'autre appareil ou le fichier est corrompu.',
        );
      }

      // Integrity gate: a mismatch means refuse, never "restore anyway".
      final actual = sha256.convert(plain).toString();
      if (actual != header['checksum']) {
        return const BackupInspection.invalid(
          'Sauvegarde corrompue : l’empreinte d’intégrité ne correspond '
          'pas. La restauration est refusée.',
        );
      }

      final payload = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;

      return BackupInspection.valid(
        path: path,
        createdAt: DateTime.tryParse(header['createdAt'] as String? ?? '') ??
            DateTime.now(),
        schemaVersion: header['schemaVersion'] as int? ?? 1,
        sizeBytes: bytes.length,
        rowCount: payload['rowCount'] as int? ?? 0,
        checksum: actual,
        payload: payload,
      );
    } catch (e) {
      return BackupInspection.invalid('Sauvegarde illisible : $e');
    }
  }

  // ─────────────────────────────── Restore ────────────────────────────────

  /// Replaces local data with the archive's contents.
  ///
  /// [confirmed] must be true: the caller has to have asked the user, because
  /// this discards everything currently on the device (BR-014).
  Future<RestoreResult> restore(
    BackupInspection inspection, {
    required bool confirmed,
  }) async {
    if (!inspection.isValid || inspection.payload == null) {
      return RestoreResult.failed(
          inspection.error ?? 'Sauvegarde invalide.');
    }
    if (!confirmed) {
      return RestoreResult.failed(
        'La restauration exige une confirmation explicite.',
      );
    }

    // Safety net before destroying anything: a snapshot the user can go back
    // to if the archive turns out to hold less than they expected.
    BackupFile? safety;
    try {
      safety = await createBackup();
    } catch (_) {
      // A failed safety copy must not block a restore the user explicitly
      // asked for, but it is reported back to them.
    }

    try {
      final tables = inspection.payload!['tables'] as Map<String, dynamic>;
      var restored = 0;

      await db.transaction(() async {
        // Order matters: children first on delete, parents first on insert.
        for (final t in _tablesInDependencyOrder.reversed) {
          await db.customStatement('DELETE FROM ${t.actualTableName}');
        }
        for (final t in _tablesInDependencyOrder) {
          final rows = tables[t.actualTableName] as List<dynamic>?;
          if (rows == null) continue;
          for (final row in rows) {
            await db.customStatement(
              _insertStatement(t.actualTableName, row as Map<String, dynamic>),
              _insertValues(row),
            );
            restored++;
          }
        }
      });

      // Caches are never trusted after a restore: rebuild from the entries.
      await LedgerService(db).recomputeAllBalances();

      await db.logAudit(
        entity: 'backup',
        entityId: p.basename(inspection.path!),
        action: 'restore',
        newValue: '$restored lignes',
      );

      return RestoreResult.success(
        rowsRestored: restored,
        safetyBackupPath: safety?.path,
      );
    } catch (e) {
      return RestoreResult.failed(
        'Restauration interrompue : $e'
        '${safety == null ? '' : '\nVos données précédentes sont sauvegardées dans ${p.basename(safety.path)}.'}',
      );
    }
  }

  /// Where `createBackup` writes by default.
  Future<Directory> backupsDirectory() => getApplicationDocumentsDirectory();

  /// Absolute path of a recorded backup, or null when the file is gone.
  Future<String?> pathOf(String fileName) async {
    final dir = await backupsDirectory();
    final file = File(p.join(dir.path, fileName));
    return await file.exists() ? file.path : null;
  }

  Stream<List<BackupHistoryRow>> watchHistory() => (db.select(db.backupHistories)
        ..orderBy([(h) => OrderingTerm.desc(h.createdAt)]))
      .watch();

  Future<void> deleteBackup(BackupHistoryRow row) async {
    final path = await pathOf(row.fileName);
    if (path != null) await File(path).delete();
    await (db.delete(db.backupHistories)..where((h) => h.id.equals(row.id)))
        .go();
  }

  // ─────────────────────────────── Internals ──────────────────────────────

  /// Parents before children, so a restore never violates a foreign key.
  List<TableInfo> get _tablesInDependencyOrder => [
        db.persons,
        db.currencyPrefs,
        db.categories,
        db.wallets,
        db.walletIdentifiers,
        db.transactions,
        db.transactionEntries,
        db.attachments,
        db.savingsGoals,
        db.goalContributions,
        db.budgets,
        db.budgetCategories,
        db.debts,
        db.debtPayments,
        db.recurringTransactions,
        db.exchangeRates,
        db.balanceSnapshots,
        db.auditLogs,
        db.appSettings,
      ];

  Future<Map<String, dynamic>> _exportJson() async {
    final tables = <String, List<Map<String, dynamic>>>{};
    var rowCount = 0;

    for (final t in _tablesInDependencyOrder) {
      final rows = await db
          .customSelect('SELECT * FROM ${t.actualTableName}')
          .get();
      tables[t.actualTableName] = [for (final r in rows) r.data];
      rowCount += rows.length;
    }

    return {
      'exportedAt': DateTime.now().toIso8601String(),
      'schemaVersion': db.schemaVersion,
      'rowCount': rowCount,
      'tables': tables,
    };
  }

  static String _insertStatement(String table, Map<String, dynamic> row) {
    final cols = row.keys.toList();
    final placeholders = List.filled(cols.length, '?').join(', ');
    return 'INSERT INTO $table (${cols.join(', ')}) VALUES ($placeholders)';
  }

  static List<Variable> _insertValues(Map<String, dynamic> row) => [
        for (final v in row.values) Variable(v),
      ];

  Future<enc.Key> _key() async {
    var stored = await _storage.read(key: _kBackupKey);
    if (stored == null) {
      final rnd = Random.secure();
      stored = base64.encode(List<int>.generate(32, (_) => rnd.nextInt(256)));
      await _storage.write(key: _kBackupKey, value: stored);
    }
    return enc.Key(base64.decode(stored));
  }
}

class BackupFile {
  const BackupFile({
    required this.path,
    required this.sizeBytes,
    required this.checksum,
    required this.createdAt,
    required this.rowCount,
  });

  final String path;
  final int sizeBytes;
  final String checksum;
  final DateTime createdAt;
  final int rowCount;

  String get fileName => p.basename(path);
}

class BackupInspection {
  const BackupInspection.valid({
    required this.path,
    required this.createdAt,
    required this.schemaVersion,
    required this.sizeBytes,
    required this.rowCount,
    required this.checksum,
    required this.payload,
  })  : isValid = true,
        error = null;

  const BackupInspection.invalid(this.error)
      : isValid = false,
        path = null,
        createdAt = null,
        schemaVersion = null,
        sizeBytes = null,
        rowCount = null,
        checksum = null,
        payload = null;

  final bool isValid;
  final String? error;
  final String? path;
  final DateTime? createdAt;
  final int? schemaVersion;
  final int? sizeBytes;
  final int? rowCount;
  final String? checksum;
  final Map<String, dynamic>? payload;
}

class RestoreResult {
  const RestoreResult.success({
    required this.rowsRestored,
    this.safetyBackupPath,
  })  : ok = true,
        error = null;

  const RestoreResult.failed(this.error)
      : ok = false,
        rowsRestored = 0,
        safetyBackupPath = null;

  final bool ok;
  final String? error;
  final int rowsRestored;
  final String? safetyBackupPath;
}

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(ref.watch(databaseProvider)),
);

final backupHistoryProvider = StreamProvider<List<BackupHistoryRow>>(
  (ref) => ref.watch(backupServiceProvider).watchHistory(),
);
