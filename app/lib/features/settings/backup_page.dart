import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/backup/backup_service.dart';
import '../../core/backup/drive_service.dart';
import '../../core/database/database.dart';
import '../../core/money/money_format.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/surfaces.dart';

/// Backup and restore (§9.3).
///
/// Reading order: is my data safe right now → protect it (password, Drive)
/// → bring it back (restore) → past versions.
class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  String? _busy; // label of the running operation
  String? _status;
  bool _statusIsError = false;

  @override
  Widget build(BuildContext context) {
    final drive = ref.watch(driveStateProvider).value ?? const DriveState();
    final hasPassword = ref.watch(backupHasPasswordProvider).value ?? false;
    final history =
        ref.watch(backupHistoryProvider).value ?? const <BackupHistoryRow>[];
    final lastAny = history.where((h) => h.destination != 'safety').firstOrNull;
    final safe = drive.connected && drive.lastBackupAt != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Sauvegarde')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Gap.xxxl),
        children: [
          // ── State ────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 0),
            child: GradientPanel(
              gradient: LinearGradient(
                colors: safe
                    ? const [Color(0xFF065F46), Color(0xFF10B981)]
                    : lastAny != null
                        ? const [Color(0xFF0E5C7C), Color(0xFF0EA5E9)]
                        : const [Color(0xFF9A3412), Color(0xFFEA580C)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              child: Row(
                children: [
                  Icon(
                    safe
                        ? Icons.cloud_done_rounded
                        : lastAny != null
                            ? Icons.phone_android_rounded
                            : Icons.cloud_off_rounded,
                    color: Colors.white,
                    size: 34,
                  ),
                  const SizedBox(width: Gap.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          safe
                              ? 'Données protégées sur Drive'
                              : lastAny != null
                                  ? 'Sauvegarde sur ce téléphone seulement'
                                  : 'Aucune sauvegarde',
                          style: context.text.titleMedium
                              ?.copyWith(color: Colors.white),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          safe
                              ? 'Dernière : ${DateFmt.withTime(drive.lastBackupAt!)}'
                              : lastAny != null
                                  ? 'Si vous perdez le téléphone, elle est perdue avec lui.'
                                  : 'Vos données n’existent que sur ce téléphone.',
                          style: context.text.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.88)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (_status != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, 0),
              child: FinCard(
                color: _statusIsError
                    ? context.c.errorContainer
                    : context.incomeColor.withValues(alpha: 0.1),
                border: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _statusIsError
                          ? Icons.error_outline_rounded
                          : Icons.check_circle_rounded,
                      size: 18,
                      color: _statusIsError
                          ? context.c.onErrorContainer
                          : context.incomeColor,
                    ),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Text(_status!,
                          style: context.text.bodySmall?.copyWith(
                            color: _statusIsError
                                ? context.c.onErrorContainer
                                : null,
                          )),
                    ),
                  ],
                ),
              ),
            ),

          // ── 1. Password ──────────────────────────────────────────────
          const SectionHeader(
            '1 · Mot de passe de sauvegarde',
            subtitle: 'Chiffre vos archives et permet de les ouvrir sur un nouveau téléphone.',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FinCard(
              onTap: () => _setPassword(change: hasPassword),
              child: Row(
                children: [
                  IconChip(
                    hasPassword ? Icons.key_rounded : Icons.key_off_rounded,
                    color: hasPassword ? context.incomeColor : context.feeColor,
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(hasPassword ? 'Mot de passe défini' : 'Définir un mot de passe',
                            style: context.text.titleSmall),
                        Text(
                          hasPassword
                              ? 'Mémorisé sur ce téléphone. Touchez pour le changer.'
                              : 'Obligatoire avant toute sauvegarde.',
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (!hasPassword)
                    FinBadge('Requis', color: context.feeColor)
                  else
                    const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),

          // ── 2. Google Drive ──────────────────────────────────────────
          const SectionHeader(
            '2 · Google Drive',
            subtitle: 'Dossier privé de l’application, invisible dans votre Drive.',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FinCard(
              padding: const EdgeInsets.all(Gap.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconChip(Icons.add_to_drive_rounded,
                          color: context.transferColor, size: 44),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              drive.connected ? 'Connecté' : 'Non connecté',
                              style: context.text.titleSmall,
                            ),
                            Text(
                              drive.connected
                                  ? drive.account ?? 'Compte Google'
                                  : 'Connectez un compte Google pour envoyer vos sauvegardes.',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (drive.connected)
                        FinBadge('Actif',
                            color: context.incomeColor,
                            icon: Icons.check_rounded),
                    ],
                  ),
                  const SizedBox(height: Gap.lg),
                  if (!drive.connected)
                    FilledButton.icon(
                      onPressed: _busy != null ? null : _connect,
                      icon: _spinnerOr('connect', Icons.login_rounded),
                      label: const Text('Connecter Google Drive'),
                    )
                  else ...[
                    FilledButton.icon(
                      onPressed: _busy != null || !hasPassword ? null : _backupToDrive,
                      icon: _spinnerOr('drive', Icons.cloud_upload_rounded),
                      label: Text(_busy == 'drive'
                          ? 'Envoi en cours…'
                          : 'Sauvegarder maintenant'),
                    ),
                    const SizedBox(height: Gap.sm),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Sauvegarde automatique',
                                  style: context.text.titleSmall),
                              Text(
                                'Une fois par jour, à l’ouverture, si Internet est disponible.',
                                style: context.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: drive.autoBackup,
                          onChanged: hasPassword
                              ? (v) => ref.read(driveServiceProvider).setAutoBackup(v)
                              : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.sm),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy != null ? null : _restoreFromDrive,
                            icon: _spinnerOr('list', Icons.cloud_download_rounded),
                            label: const Text('Restaurer'),
                            style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(46)),
                          ),
                        ),
                        const SizedBox(width: Gap.sm),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy != null ? null : _disconnect,
                            icon: const Icon(Icons.link_off_rounded),
                            label: const Text('Déconnecter'),
                            style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(46)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          // ── 3. Local / file ──────────────────────────────────────────
          const SectionHeader(
            '3 · Fichier',
            subtitle: 'Sans compte Google : partagez l’archive où vous voulez.',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy != null || !hasPassword ? null : _backupLocal,
                    icon: _spinnerOr('local', Icons.save_alt_rounded),
                    label: const Text('Créer'),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy != null ? null : _restoreFromFile,
                    icon: const Icon(Icons.folder_open_rounded),
                    label: const Text('Ouvrir'),
                  ),
                ),
              ],
            ),
          ),

          // ── History ──────────────────────────────────────────────────
          SectionHeader(
            'Historique',
            subtitle: history.isEmpty
                ? null
                : '${history.length} version${history.length > 1 ? 's' : ''} sur ce téléphone',
          ),
          if (history.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: FinCard(
                child: Text('Aucune sauvegarde pour l’instant.',
                    style: context.text.bodyMedium),
              ),
            )
          else
            for (final h in history.take(15))
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
                child: FinCard(
                  padding: const EdgeInsets.all(Gap.md),
                  child: Row(
                    children: [
                      IconChip(
                        switch (h.destination) {
                          'drive' => Icons.cloud_done_rounded,
                          'safety' => Icons.shield_rounded,
                          _ => Icons.inventory_2_rounded,
                        },
                        color: h.destination == 'drive'
                            ? context.transferColor
                            : null,
                        size: 38,
                        iconSize: 17,
                      ),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(DateFmt.withTime(h.createdAt),
                                style: context.text.titleSmall),
                            Text(
                              [
                                switch (h.destination) {
                                  'drive' => 'Drive',
                                  'safety' => 'Copie avant restauration',
                                  _ => 'Ce téléphone',
                                },
                                _size(h.sizeBytes),
                              ].join(' · '),
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Partager',
                        onPressed: () => _share(h),
                        icon: const Icon(Icons.ios_share_rounded, size: 20),
                      ),
                      IconButton(
                        tooltip: 'Supprimer',
                        onPressed: () => _delete(h),
                        icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _spinnerOr(String key, IconData icon) => _busy == key
      ? const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2.2),
        )
      : Icon(icon);

  static String _size(int? bytes) {
    if (bytes == null) return '—';
    if (bytes < 1024) return '$bytes o';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} Ko';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }

  void _report(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _busy = null;
      _status = message;
      _statusIsError = error;
    });
  }

  Future<T?> _run<T>(String key, Future<T> Function() task) async {
    setState(() {
      _busy = key;
      _status = null;
    });
    try {
      final r = await task();
      if (mounted) setState(() => _busy = null);
      return r;
    } catch (e) {
      _report(describeDriveError(e), error: true);
      return null;
    }
  }

  // ───────────────────────────── Actions ──────────────────────────────────

  Future<bool> _setPassword({bool change = false}) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: _PasswordSheet(change: change),
      ),
    );
    ref.invalidate(backupHasPasswordProvider);
    return ok == true;
  }

  Future<void> _connect() async {
    final email =
        await _run('connect', () => ref.read(driveServiceProvider).connect());
    if (email == null) return;
    _report('Google Drive connecté : $email');
    if (!(await ref.read(backupServiceProvider).hasPassword())) {
      await _setPassword();
    }
  }

  Future<void> _backupToDrive() async {
    final r = await _run(
        'drive', () => ref.read(driveServiceProvider).backupNow());
    if (r != null) {
      _report('Sauvegarde envoyée sur Drive (${_size(r.sizeBytes)}). '
          'Empreinte d’intégrité vérifiée.');
    }
  }

  Future<void> _backupLocal() async {
    final r = await _run(
        'local', () => ref.read(backupServiceProvider).createBackup());
    if (r != null) {
      _report('Sauvegarde créée : ${r.rowCount} enregistrements, '
          '${_size(r.sizeBytes)}. Utilisez « Partager » pour la copier ailleurs.');
    }
  }

  Future<void> _disconnect() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Déconnecter Google Drive ?'),
        content: const Text(
          'Les sauvegardes déjà envoyées restent sur Drive. Les '
          'sauvegardes automatiques s’arrêtent.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Déconnecter')),
        ],
      ),
    );
    if (ok == true) {
      await _run('disconnect', () => ref.read(driveServiceProvider).disconnect());
      _report('Google Drive déconnecté.');
    }
  }

  Future<void> _restoreFromDrive() async {
    final list =
        await _run('list', () => ref.read(driveServiceProvider).list());
    if (list == null || !mounted) return;
    if (list.isEmpty) {
      _report('Aucune sauvegarde sur Drive pour ce compte.', error: true);
      return;
    }

    final picked = await showModalBottomSheet<DriveBackup>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
            children: [
              Text('Sauvegardes sur Drive', style: ctx.text.titleLarge),
              const SizedBox(height: Gap.lg),
              for (final b in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: Gap.sm),
                  child: FinCard(
                    onTap: () => Navigator.of(ctx).pop(b),
                    padding: const EdgeInsets.all(Gap.md),
                    child: Row(
                      children: [
                        IconChip(Icons.cloud_rounded,
                            color: ctx.transferColor, size: 38, iconSize: 17),
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(DateFmt.withTime(b.createdAt),
                                  style: ctx.text.titleSmall),
                              Text(
                                [
                                  _size(b.sizeBytes),
                                  if (b.rowCount != null)
                                    '${b.rowCount} enregistrements',
                                ].join(' · '),
                                style: ctx.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;

    final path = await _run(
        'list', () => ref.read(driveServiceProvider).download(picked));
    if (path != null) await _restorePath(path);
  }

  Future<void> _restoreFromFile() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Choisir une sauvegarde FinTrack',
      type: FileType.any,
    );
    if (picked?.path != null) await _restorePath(picked!.path!);
  }

  /// Validate → (ask password if needed) → confirm → restore.
  Future<void> _restorePath(String path) async {
    final service = ref.read(backupServiceProvider);
    setState(() => _busy = 'restore');
    var inspection = await service.inspect(path);

    // Archive from another phone, or made with an older password.
    while (inspection.needsPassword || inspection.wrongPassword) {
      if (!mounted) return;
      setState(() => _busy = null);
      final password = await _askArchivePassword(wrong: inspection.wrongPassword);
      if (password == null) return;
      setState(() => _busy = 'restore');
      inspection = await service.inspect(path, password: password);
    }

    if (!mounted) return;
    setState(() => _busy = null);

    if (!inspection.isValid) {
      // §17: a corrupted archive is refused, never restored partially.
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: Icon(Icons.gpp_bad_rounded, color: ctx.c.error, size: 32),
          title: const Text('Restauration refusée'),
          content: Text(inspection.error ?? 'Sauvegarde invalide.'),
          actions: [
            FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Compris')),
          ],
        ),
      );
      return;
    }

    // BR-014: never overwrite local data without explicit confirmation.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: ctx.feeColor, size: 32),
        title: const Text('Remplacer les données actuelles ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sauvegarde du ${DateFmt.withTime(inspection.createdAt!)} : '
              '${inspection.rowCount} enregistrements, intégrité vérifiée.',
              style: ctx.text.bodyMedium,
            ),
            const SizedBox(height: Gap.md),
            Text(
              'Toutes les données actuelles seront remplacées. Une copie de '
              'sécurité de l’état actuel est créée juste avant.',
              style: ctx.text.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Restaurer')),
        ],
      ),
    );
    if (confirmed != true) return;

    final result = await _run(
        'restore', () => service.restore(inspection, confirmed: true));
    if (result == null) return;
    _report(
      result.ok
          ? '${result.rowsRestored} enregistrements restaurés. Soldes recalculés '
              'depuis les écritures.${result.safetyBackupPath == null ? '' : ' Copie de sécurité conservée.'}'
          : result.error ?? 'Restauration impossible.',
      error: !result.ok,
    );
  }

  Future<String?> _askArchivePassword({required bool wrong}) =>
      showDialog<String>(
        context: context,
        builder: (_) => _ArchivePasswordDialog(wrong: wrong),
      );

  Future<void> _share(BackupHistoryRow row) async {
    final path = await ref.read(backupServiceProvider).pathOf(row.fileName);
    if (path == null) {
      _report('Ce fichier n’est plus sur le téléphone.', error: true);
      return;
    }
    await SharePlus.instance.share(ShareParams(
      files: [XFile(path)],
      text: 'Sauvegarde FinTrack chiffrée du ${DateFmt.full(row.createdAt)}',
    ));
  }

  Future<void> _delete(BackupHistoryRow row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette sauvegarde ?'),
        content: Text(
          'La version du ${DateFmt.withTime(row.createdAt)} sera supprimée de '
          'ce téléphone. ${row.destination == 'drive' ? 'La copie sur Drive est conservée.' : ''}',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Conserver')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: ctx.c.error),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(backupServiceProvider).deleteBackup(row);
  }
}

/// Choose (or change) the backup password, with confirmation and a clear
/// warning that it cannot be recovered.
class _PasswordSheet extends ConsumerStatefulWidget {
  const _PasswordSheet({required this.change});
  final bool change;

  @override
  ConsumerState<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends ConsumerState<_PasswordSheet> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  bool _obscure = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.change
                  ? 'Changer le mot de passe'
                  : 'Mot de passe de sauvegarde',
              style: context.text.titleLarge,
            ),
            const SizedBox(height: Gap.md),
            FinCard(
              color: context.feeColor.withValues(alpha: 0.1),
              border: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded,
                      size: 18, color: context.feeColor),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text(
                      'Notez-le hors du téléphone. Sans lui, une sauvegarde ne '
                      'peut pas être ouverte sur un autre appareil — ni par '
                      'vous, ni par personne.'
                      '${widget.change ? ' Les anciennes archives gardent leur ancien mot de passe.' : ''}',
                      style: context.text.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Gap.lg),
            FinTextField(
              controller: _a,
              label: 'Mot de passe (8 caractères minimum)',
              icon: Icons.key_rounded,
              autofocus: true,
              textCapitalization: TextCapitalization.none,
              suffix: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(_obscure
                    ? Icons.visibility_rounded
                    : Icons.visibility_off_rounded),
              ),
              obscure: _obscure,
            ),
            const SizedBox(height: Gap.md),
            FinTextField(
              controller: _b,
              label: 'Confirmer',
              icon: Icons.key_rounded,
              textCapitalization: TextCapitalization.none,
              obscure: _obscure,
            ),
            if (_error != null) ...[
              const SizedBox(height: Gap.sm),
              Text(_error!,
                  style: context.text.bodySmall
                      ?.copyWith(color: context.c.error)),
            ],
            const SizedBox(height: Gap.xl),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.2, color: Colors.white),
                    )
                  : const Text('Enregistrer'),
            ),
          ],
        ),
      );

  Future<void> _save() async {
    if (_a.text.length < 8) {
      setState(() => _error = 'Au moins 8 caractères.');
      return;
    }
    if (_a.text != _b.text) {
      setState(() => _error = 'Les deux saisies ne correspondent pas.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(backupServiceProvider).setPassword(_a.text);
      if (mounted) Navigator.of(context).pop(true);
    } on BackupException catch (e) {
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }
}


/// Owns its controller so it is released after the dialog has closed.
class _ArchivePasswordDialog extends StatefulWidget {
  const _ArchivePasswordDialog({required this.wrong});
  final bool wrong;

  @override
  State<_ArchivePasswordDialog> createState() => _ArchivePasswordDialogState();
}

class _ArchivePasswordDialogState extends State<_ArchivePasswordDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        icon: const Icon(Icons.key_rounded, size: 30),
        title: const Text('Mot de passe de la sauvegarde'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.wrong
                  ? 'Mot de passe incorrect. Réessayez.'
                  : 'Cette sauvegarde a été chiffrée avec un mot de passe '
                      'qui n’est pas mémorisé sur ce téléphone.',
              style: context.text.bodySmall
                  ?.copyWith(color: widget.wrong ? context.c.error : null),
            ),
            const SizedBox(height: Gap.lg),
            TextField(
              controller: _password,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Mot de passe'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.of(context).pop(_password.text),
              child: const Text('Déverrouiller')),
        ],
      );
}
