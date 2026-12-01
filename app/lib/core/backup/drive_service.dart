import 'dart:io';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/database.dart';
import '../providers/app_providers.dart';
import 'backup_service.dart';

/// Google Drive transport for the encrypted backups (§9.3).
///
/// Drive is a *destination*, never a database (decision 2): this class only
/// moves already-encrypted archives in and out of the hidden `appDataFolder`,
/// which the user's other Drive apps and files never see.
///
/// Authentication: Android identifies the app by its package name and the
/// SHA-1 of its signing key, as registered on the Android OAuth client in the
/// Google Cloud console. No client ID is embedded in the code. Only an
/// authorization for the `drive.appdata` scope is requested — no profile,
/// no access to the user's own files.
class DriveBackupService {
  DriveBackupService(this.db, this.backups);

  final AppDatabase db;
  final BackupService backups;

  static const scopes = [drive.DriveApi.driveAppdataScope];

  /// How many archives to keep in Drive; older ones are pruned.
  static const keepVersions = 10;

  static Future<void>? _init;

  Future<void> _ensureInitialized() =>
      _init ??= GoogleSignIn.instance.initialize();

  // ──────────────────────────── Connection ───────────────────────────────

  /// Shows Google's account chooser and consent screen.
  Future<String> connect() async {
    final api = await _api(interactive: true);
    final email = await _accountEmail(api!);
    await db.setSetting('driveConnected', 'true');
    await db.setSetting('driveAccount', email);
    return email;
  }

  Future<void> disconnect() async {
    try {
      await _ensureInitialized();
      await GoogleSignIn.instance.disconnect();
    } catch (e) {
      // Revocation can fail offline; the local link is removed regardless.
      debugPrint('FinTrack: Drive disconnect: $e');
    }
    await db.setSetting('driveConnected', 'false');
    await db.setSetting('driveAccount', null);
    await db.setSetting('driveAutoBackup', 'false');
  }

  Future<void> setAutoBackup(bool enabled) =>
      db.setSetting('driveAutoBackup', '$enabled');

  // ─────────────────────────────── Backup ─────────────────────────────────

  /// Creates a fresh encrypted archive and uploads it.
  Future<DriveBackup> backupNow({bool interactive = true}) async {
    final api = await _api(interactive: interactive);
    if (api == null) throw const DriveAuthRequired();

    final local = await backups.createBackup(destination: 'drive');
    final file = File(local.path);

    final meta = drive.File()
      ..name = local.fileName
      ..parents = ['appDataFolder']
      ..appProperties = {
        'app': 'fintrack',
        'checksum': local.checksum,
        'schema': '${local.schemaVersion}',
        'rows': '${local.rowCount}',
      };

    final created = await api.files.create(
      meta,
      uploadMedia: drive.Media(file.openRead(), local.sizeBytes,
          contentType: 'application/octet-stream'),
      $fields: 'id,name,size,createdTime,appProperties',
    );

    await backups.markUploaded(local.historyId, created.id!);
    await db.setSetting(
        'driveLastBackupAt', DateTime.now().toIso8601String());
    await db.logAudit(
      entity: 'backup',
      entityId: created.id!,
      action: 'upload',
      newValue: '${local.fileName} (${local.sizeBytes} o)',
    );

    await _prune(api);
    return DriveBackup.fromFile(created);
  }

  /// Runs at start-up / resume: backs up silently when auto-backup is on and
  /// the last one is older than a day. Never prompts, never throws — no
  /// network, no consent, or no password simply means "try again later".
  Future<bool> autoBackupIfDue() =>
      // Two quick resumes must not start two uploads before the first one
      // has written its timestamp.
      _autoInFlight ??= _autoBackupIfDue().whenComplete(() => _autoInFlight = null);

  static Future<bool>? _autoInFlight;

  Future<bool> _autoBackupIfDue() async {
    try {
      if (await db.settingValue('driveAutoBackup') != 'true') return false;
      final last = DateTime.tryParse(
          await db.settingValue('driveLastBackupAt') ?? '');
      if (last != null &&
          DateTime.now().difference(last) < const Duration(hours: 24)) {
        return false;
      }
      if (!await backups.hasPassword()) return false;
      await backupNow(interactive: false);
      return true;
    } catch (e) {
      debugPrint('FinTrack: auto backup skipped: $e');
      return false;
    }
  }

  // ─────────────────────────────── Restore ────────────────────────────────

  Future<List<DriveBackup>> list({bool interactive = true}) async {
    final api = await _api(interactive: interactive);
    if (api == null) throw const DriveAuthRequired();
    final res = await api.files.list(
      spaces: 'appDataFolder',
      orderBy: 'createdTime desc',
      pageSize: 50,
      $fields: 'files(id,name,size,createdTime,appProperties)',
    );
    return [
      for (final f in res.files ?? const <drive.File>[])
        if (f.name?.endsWith('.ftbk') ?? false) DriveBackup.fromFile(f),
    ];
  }

  /// Downloads an archive to a temporary file and returns its path; the
  /// caller then runs it through [BackupService.inspect] like any file.
  Future<String> download(DriveBackup backup) async {
    final api = await _api(interactive: true);
    final media = await api!.files.get(
      backup.id,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;

    final dir = await getTemporaryDirectory();
    final out = File(p.join(dir.path, backup.name));
    final sink = out.openWrite();
    await media.stream.pipe(sink);
    return out.path;
  }

  Future<void> delete(DriveBackup backup) async {
    final api = await _api(interactive: true);
    await api!.files.delete(backup.id);
    await db.logAudit(
      entity: 'backup',
      entityId: backup.id,
      action: 'delete-remote',
      oldValue: backup.name,
    );
  }

  // ───────────────────────────── Internals ────────────────────────────────

  Future<drive.DriveApi?> _api({required bool interactive}) async {
    await _ensureInitialized();
    final client = GoogleSignIn.instance.authorizationClient;
    var authz = await client.authorizationForScopes(scopes);
    if (authz == null && interactive) {
      authz = await client.authorizeScopes(scopes);
    }
    if (authz == null) return null;
    return drive.DriveApi(authz.authClient(scopes: scopes));
  }

  Future<String> _accountEmail(drive.DriveApi api) async {
    try {
      final about = await api.about.get($fields: 'user(emailAddress)');
      return about.user?.emailAddress ?? 'Compte Google';
    } catch (_) {
      return 'Compte Google';
    }
  }

  Future<void> _prune(drive.DriveApi api) async {
    try {
      final all = await list(interactive: false);
      for (final old in all.skip(keepVersions)) {
        await api.files.delete(old.id);
      }
    } catch (e) {
      debugPrint('FinTrack: Drive prune skipped: $e');
    }
  }
}

class DriveAuthRequired implements Exception {
  const DriveAuthRequired();
  @override
  String toString() => 'Connexion à Google Drive nécessaire.';
}

class DriveBackup {
  const DriveBackup({
    required this.id,
    required this.name,
    required this.sizeBytes,
    required this.createdAt,
    this.rowCount,
  });

  factory DriveBackup.fromFile(drive.File f) => DriveBackup(
        id: f.id!,
        name: f.name ?? 'fintrack.ftbk',
        sizeBytes: int.tryParse(f.size ?? ''),
        createdAt: f.createdTime?.toLocal() ?? DateTime.now(),
        rowCount: int.tryParse(f.appProperties?['rows'] ?? ''),
      );

  final String id;
  final String name;
  final int? sizeBytes;
  final DateTime createdAt;
  final int? rowCount;
}

/// Turns the plugin's exceptions into sentences a user can act on.
String describeDriveError(Object e) {
  if (e is DriveAuthRequired) return e.toString();
  if (e is BackupException) return e.message;
  if (e is GoogleSignInException) {
    return switch (e.code) {
      GoogleSignInExceptionCode.canceled => 'Connexion annulée.',
      GoogleSignInExceptionCode.clientConfigurationError ||
      GoogleSignInExceptionCode.providerConfigurationError =>
        'Configuration Google incomplète : vérifiez que le client OAuth '
            'Android utilise le package dev.jospindev.fintrack et le SHA-1 de '
            'la clé qui signe cette version, et que l’API Google Drive est '
            'activée. (${e.description ?? e.code.name})',
      _ => 'Google a refusé la connexion : ${e.description ?? e.code.name}',
    };
  }
  if (e is SocketException) {
    return 'Pas de connexion Internet. Vos données restent en sécurité '
        'sur le téléphone ; réessayez une fois connecté.';
  }
  final s = e.toString();
  if (s.contains('accessNotConfigured') || s.contains('has not been used')) {
    return 'L’API Google Drive n’est pas activée dans votre projet '
        'Google Cloud. Activez-la puis réessayez.';
  }
  if (s.contains('403')) {
    return 'Accès refusé par Google. Si l’écran de consentement est en '
        'mode « Test », ajoutez votre adresse comme utilisateur test.';
  }
  return 'Erreur Drive : $s';
}

final driveServiceProvider = Provider<DriveBackupService>(
  (ref) => DriveBackupService(
    ref.watch(databaseProvider),
    ref.watch(backupServiceProvider),
  ),
);

/// Drive link state, read from settings so it survives restarts.
class DriveState {
  const DriveState({
    this.connected = false,
    this.account,
    this.autoBackup = false,
    this.lastBackupAt,
  });

  final bool connected;
  final String? account;
  final bool autoBackup;
  final DateTime? lastBackupAt;
}

final driveStateProvider = StreamProvider<DriveState>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.appSettings)
        ..where((s) => s.key.isIn(const [
              'driveConnected',
              'driveAccount',
              'driveAutoBackup',
              'driveLastBackupAt',
            ])))
      .watch()
      .map((rows) {
    final m = {for (final r in rows) r.key: r.value};
    return DriveState(
      connected: m['driveConnected'] == 'true',
      account: m['driveAccount'],
      autoBackup: m['driveAutoBackup'] == 'true',
      lastBackupAt: DateTime.tryParse(m['driveLastBackupAt'] ?? ''),
    );
  });
});
