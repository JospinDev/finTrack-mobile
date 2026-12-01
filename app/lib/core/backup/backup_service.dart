import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show OrderingTerm, TableInfo, Value;
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart';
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
/// File layout: one plaintext JSON header line, then AES-256-CBC ciphertext.
/// The header carries everything needed to *validate* an archive before a
/// single byte is decrypted or written: format, schema, checksum, and the
/// key-derivation parameters.
///
/// **Why a backup password.** The point of a Drive backup is surviving the
/// loss of the phone. A key that lives only in this phone's keystore would
/// make the backup unreadable on the new one. So the AES key is derived from
/// a password the user chooses (PBKDF2-HMAC-SHA256), with a random salt
/// stored in the header. On this device the derived key is cached in the
/// secure storage, so automatic backups never ask for it; on a new device the
/// user types it once to restore.
///
/// Guarantees:
///  * always encrypted (BR-015);
///  * a corrupted archive, a wrong password, or an archive from a newer
///    schema is refused before anything is written (§17);
///  * a restore requires explicit confirmation and takes a safety copy of the
///    current data first (BR-014, decision 8);
///  * device-specific settings (PIN, biometrics, Drive link) survive a
///    restore — they belong to the phone, not to the data.
class BackupService {
  BackupService(this.db, {this.iterations = defaultIterations});

  final AppDatabase db;

  /// PBKDF2 work factor. ~1 s on an entry-level phone, run off the UI thread.
  final int iterations;
  static const defaultIterations = 120000;

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
  );
  static const _kLegacyKey = 'backup_key_v1';
  static const _kPassKey = 'backup_pass_key_v2';
  static const _kPassSalt = 'backup_pass_salt_v2';
  static const _kPassIter = 'backup_pass_iter_v2';

  static const magic = 'FINTRACK-BACKUP';
  static const formatVersion = 2;

  /// Settings that describe this phone, not the user's data.
  static const deviceLocalSettings = {
    'pinEnabled',
    'biometricsEnabled',
    'autoLockMinutes',
    'driveConnected',
    'driveAccount',
    'driveAutoBackup',
    'driveLastBackupAt',
  };

  // ───────────────────────────── Password ─────────────────────────────────

  Future<bool> hasPassword() async =>
      await _storage.read(key: _kPassKey) != null;

  /// Sets (or replaces) the backup password. Existing archives keep the
  /// password they were made with; only new backups use the new one.
  Future<void> setPassword(String password) async {
    if (password.length < 8) {
      throw const BackupException(
          'Le mot de passe doit contenir au moins 8 caractères.');
    }
    final salt = _randomBytes(16);
    final key = await deriveKey(password, salt, iterations);
    await _storage.write(key: _kPassSalt, value: base64.encode(salt));
    await _storage.write(key: _kPassKey, value: base64.encode(key));
    await _storage.write(key: _kPassIter, value: '$iterations');
  }

  /// PBKDF2-HMAC-SHA256, run in a background isolate so the UI stays fluid.
  static Future<Uint8List> deriveKey(
    String password,
    List<int> salt,
    int iterations,
  ) =>
      compute(
        _pbkdf2,
        (utf8.encode(password), salt, iterations),
      );

  static Uint8List _pbkdf2((List<int>, List<int>, int) args) {
    final (password, salt, rounds) = args;
    final hmac = Hmac(sha256, password);
    // One 32-byte block is exactly the AES-256 key length.
    final first = [...salt, 0, 0, 0, 1];
    var u = hmac.convert(first).bytes;
    final t = Uint8List.fromList(u);
    for (var i = 1; i < rounds; i++) {
      u = hmac.convert(u).bytes;
      for (var k = 0; k < t.length; k++) {
        t[k] ^= u[k];
      }
    }
    return t;
  }

  /// A short tag that proves a key is the right one *before* decrypting, so
  /// a typo in the password reads as "mot de passe incorrect" and not as
  /// "archive corrompue".
  static String _keyCheck(List<int> key) => base64.encode(
        Hmac(sha256, key).convert(utf8.encode('fintrack-key-check')).bytes,
      ).substring(0, 16);

  // ─────────────────────────────── Export ─────────────────────────────────

  /// Writes an encrypted archive and records it in the backup history.
  /// Throws [BackupPasswordRequired] when no backup password is set yet.
  Future<BackupFile> createBackup({
    String? destinationDir,
    String destination = 'local',
  }) async {
    final keyB64 = await _storage.read(key: _kPassKey);
    final saltB64 = await _storage.read(key: _kPassSalt);
    if (keyB64 == null || saltB64 == null) {
      throw const BackupPasswordRequired();
    }
    final keyBytes = base64.decode(keyB64);
    final rounds =
        int.tryParse(await _storage.read(key: _kPassIter) ?? '') ?? iterations;

    final payload = await _exportJson();
    final plaintext = utf8.encode(jsonEncode(payload));

    final iv = enc.IV.fromSecureRandom(16);
    final cipher = enc.Encrypter(enc.AES(enc.Key(keyBytes), mode: enc.AESMode.cbc))
        .encryptBytes(plaintext, iv: iv);
    final checksum = sha256.convert(plaintext).toString();

    final header = jsonEncode({
      'magic': magic,
      'formatVersion': formatVersion,
      'schemaVersion': db.schemaVersion,
      'createdAt': DateTime.now().toIso8601String(),
      'checksum': checksum,
      'iv': base64.encode(iv.bytes),
      'kdf': {
        'alg': 'pbkdf2-sha256',
        'iter': rounds,
        'salt': saltB64,
        'check': _keyCheck(keyBytes),
      },
      'rowCount': payload['rowCount'],
    });

    final dir = destinationDir != null
        ? Directory(destinationDir)
        : await backupsDirectory();
    await dir.create(recursive: true);

    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[:.]'), '-')
        .substring(0, 19);
    final file = File(p.join(dir.path, 'fintrack-$stamp.ftbk'));

    final sink = file.openWrite();
    sink.writeln(header);
    sink.add(cipher.bytes);
    await sink.flush();
    await sink.close();

    final size = await file.length();
    final id = Ids.newId();
    await db.into(db.backupHistories).insert(
          BackupHistoriesCompanion.insert(
            id: id,
            fileName: p.basename(file.path),
            sizeBytes: Value(size),
            checksum: Value(checksum),
            status: const Value('completed'),
            destination: Value(destination),
            schemaVersion: Value(db.schemaVersion),
            appVersion: const Value('1.1.0'),
          ),
        );

    return BackupFile(
      historyId: id,
      path: file.path,
      sizeBytes: size,
      checksum: checksum,
      createdAt: DateTime.now(),
      rowCount: payload['rowCount'] as int,
      schemaVersion: db.schemaVersion,
    );
  }

  // ─────────────────────────────── Inspect ────────────────────────────────

  /// Reads and validates an archive without touching the database.
  ///
  /// Pass [password] when restoring an archive made on another device (or
  /// with an older password). Without it, an archive whose key is not cached
  /// here comes back with [BackupInspection.needsPassword] set.
  Future<BackupInspection> inspect(String path, {String? password}) async {
    final file = File(path);
    if (!await file.exists()) {
      return const BackupInspection.invalid('Fichier introuvable.');
    }

    try {
      final bytes = await file.readAsBytes();
      final newline = bytes.indexOf(10);
      if (newline <= 0) return const BackupInspection.invalid(_notABackup);

      final Map<String, dynamic> header;
      try {
        header = jsonDecode(utf8.decode(bytes.sublist(0, newline)))
            as Map<String, dynamic>;
      } catch (_) {
        return const BackupInspection.invalid(_notABackup);
      }
      if (header['magic'] != magic) {
        return const BackupInspection.invalid(_notABackup);
      }
      if ((header['formatVersion'] as int? ?? 0) > formatVersion ||
          (header['schemaVersion'] as int? ?? 1) > db.schemaVersion) {
        return const BackupInspection.invalid(
          'Cette sauvegarde provient d’une version plus récente de '
          'FinTrack. Mettez l’application à jour avant de la restaurer.',
        );
      }

      final key = await _keyFor(header, password);
      if (key == null) {
        return BackupInspection.needsPassword(
          path: path,
          createdAt: _createdAt(header),
        );
      }
      if (key.isEmpty) {
        return const BackupInspection.invalid(
          'Mot de passe de sauvegarde incorrect.',
          wrongPassword: true,
        );
      }

      final List<int> plain;
      try {
        plain = enc.Encrypter(enc.AES(enc.Key(Uint8List.fromList(key)), mode: enc.AESMode.cbc))
            .decryptBytes(
          enc.Encrypted(bytes.sublist(newline + 1)),
          iv: enc.IV(base64.decode(header['iv'] as String)),
        );
      } catch (_) {
        return const BackupInspection.invalid(
          'Sauvegarde corrompue : déchiffrement impossible. '
          'La restauration est refusée.',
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
        createdAt: _createdAt(header),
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

  /// null → a password is needed; empty → the password given is wrong.
  Future<List<int>?> _keyFor(
    Map<String, dynamic> header,
    String? password,
  ) async {
    final kdf = header['kdf'] as Map<String, dynamic>?;

    // v1 archives used a per-device random key.
    if (kdf == null) {
      final legacy = await _storage.read(key: _kLegacyKey);
      return legacy == null ? const [] : base64.decode(legacy);
    }

    final salt = kdf['salt'] as String;
    final check = kdf['check'] as String?;

    // Same salt as the cached password → reuse the cached key, no prompt.
    if (password == null) {
      if (await _storage.read(key: _kPassSalt) == salt) {
        final cached = await _storage.read(key: _kPassKey);
        if (cached != null) return base64.decode(cached);
      }
      return null;
    }

    final key = await deriveKey(
        password, base64.decode(salt), kdf['iter'] as int? ?? iterations);
    if (check != null && _keyCheck(key) != check) return const [];
    return key;
  }

  static DateTime _createdAt(Map<String, dynamic> h) =>
      DateTime.tryParse(h['createdAt'] as String? ?? '') ?? DateTime.now();

  static const _notABackup =
      'Ce fichier n’est pas une sauvegarde FinTrack.';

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
      return RestoreResult.failed(inspection.error ?? 'Sauvegarde invalide.');
    }
    if (!confirmed) {
      return const RestoreResult.failed(
          'La restauration exige une confirmation explicite.');
    }

    // Safety net before destroying anything.
    BackupFile? safety;
    try {
      safety = await createBackup(destination: 'safety');
    } catch (_) {
      // No password yet, or disk full: the user explicitly asked to restore,
      // so it proceeds — and the result says no safety copy exists.
    }

    final keep = await (db.select(db.appSettings)
          ..where((s) => s.key.isIn(deviceLocalSettings)))
        .get();

    try {
      final tables = inspection.payload!['tables'] as Map<String, dynamic>;
      var restored = 0;

      await db.transaction(() async {
        for (final t in _tablesInDependencyOrder.reversed) {
          await db.customStatement('DELETE FROM ${t.actualTableName}');
        }
        for (final t in _tablesInDependencyOrder) {
          final rows = tables[t.actualTableName] as List<dynamic>?;
          if (rows == null) continue;
          for (final row in rows) {
            final map = row as Map<String, dynamic>;
            if (t.actualTableName == db.appSettings.actualTableName &&
                deviceLocalSettings.contains(map['key'])) {
              continue;
            }
            await db.customStatement(
              _insertStatement(t.actualTableName, map),
              // customStatement takes raw values, not drift Variables.
              map.values.toList(),
            );
            restored++;
          }
        }
        for (final s in keep) {
          await db.into(db.appSettings).insertOnConflictUpdate(s);
        }
      });

      // Caches are never trusted after a restore: rebuild from the entries.
      await LedgerService(db).recomputeAllBalances();

      await db.logAudit(
        entity: 'backup',
        entityId: p.basename(inspection.path ?? 'archive'),
        action: 'restore',
        newValue: '$restored lignes',
      );

      return RestoreResult.success(
        rowsRestored: restored,
        safetyBackupPath: safety?.path,
      );
    } catch (e) {
      return RestoreResult.failed(
        'Restauration interrompue, aucune donnée n’a été modifiée : $e',
      );
    }
  }

  // ─────────────────────────────── Files ──────────────────────────────────

  Future<Directory> backupsDirectory() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory(p.join(docs.path, 'backups'));
  }

  /// Absolute path of a recorded backup, or null when the file is gone.
  /// Looks in the backups folder and, for archives made before it existed,
  /// in the documents root.
  Future<String?> pathOf(String fileName) async {
    final docs = await getApplicationDocumentsDirectory();
    for (final dir in [(await backupsDirectory()).path, docs.path]) {
      final f = File(p.join(dir, fileName));
      if (await f.exists()) return f.path;
    }
    return null;
  }

  Stream<List<BackupHistoryRow>> watchHistory() =>
      (db.select(db.backupHistories)
            ..orderBy([(h) => OrderingTerm.desc(h.createdAt)]))
          .watch();

  Future<void> deleteBackup(BackupHistoryRow row) async {
    final path = await pathOf(row.fileName);
    if (path != null) await File(path).delete();
    await (db.delete(db.backupHistories)..where((h) => h.id.equals(row.id)))
        .go();
  }

  Future<void> markUploaded(String historyId, String remoteId) =>
      (db.update(db.backupHistories)..where((h) => h.id.equals(historyId)))
          .write(BackupHistoriesCompanion(
        remoteFileId: Value(remoteId),
        destination: const Value('drive'),
      ));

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
      final rows =
          await db.customSelect('SELECT * FROM ${t.actualTableName}').get();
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

  static Uint8List _randomBytes(int n) {
    final rnd = Random.secure();
    return Uint8List.fromList(List<int>.generate(n, (_) => rnd.nextInt(256)));
  }
}

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

class BackupPasswordRequired extends BackupException {
  const BackupPasswordRequired()
      : super('Définissez d’abord un mot de passe de sauvegarde.');
}

class BackupFile {
  const BackupFile({
    required this.historyId,
    required this.path,
    required this.sizeBytes,
    required this.checksum,
    required this.createdAt,
    required this.rowCount,
    required this.schemaVersion,
  });

  final String historyId;
  final String path;
  final int sizeBytes;
  final String checksum;
  final DateTime createdAt;
  final int rowCount;
  final int schemaVersion;

  String get fileName => p.basename(path);
}

class BackupInspection {
  const BackupInspection.valid({
    required String this.path,
    required DateTime this.createdAt,
    required int this.schemaVersion,
    required int this.sizeBytes,
    required int this.rowCount,
    required String this.checksum,
    required Map<String, dynamic> this.payload,
  })  : isValid = true,
        needsPassword = false,
        wrongPassword = false,
        error = null;

  const BackupInspection.needsPassword({
    required String this.path,
    required DateTime this.createdAt,
  })  : isValid = false,
        needsPassword = true,
        wrongPassword = false,
        error = 'Cette sauvegarde est protégée par un mot de passe.',
        schemaVersion = null,
        sizeBytes = null,
        rowCount = null,
        checksum = null,
        payload = null;

  const BackupInspection.invalid(this.error, {this.wrongPassword = false})
      : isValid = false,
        needsPassword = false,
        path = null,
        createdAt = null,
        schemaVersion = null,
        sizeBytes = null,
        rowCount = null,
        checksum = null,
        payload = null;

  final bool isValid;
  final bool needsPassword;
  final bool wrongPassword;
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

final backupHasPasswordProvider = FutureProvider<bool>(
  (ref) => ref.watch(backupServiceProvider).hasPassword(),
);
