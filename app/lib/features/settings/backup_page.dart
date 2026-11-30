import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/backup/backup_service.dart';
import '../../core/database/database.dart';
import '../../core/money/money_format.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/surfaces.dart';

/// Backup and restore (§9.3).
///
/// What works today is a complete, encrypted, integrity-checked archive that
/// the user owns and can put anywhere — including their own Drive folder via
/// the system share sheet. The in-app Google Drive link needs OAuth client
/// credentials that belong to the project's own Google Cloud console, so the
/// screen says so plainly instead of showing a button that cannot work.
class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  bool _working = false;
  String? _status;

  @override
  Widget build(BuildContext context) {
    final history =
        ref.watch(backupHistoryProvider).value ?? const <BackupHistoryRow>[];
    final last = history.firstOrNull;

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
                colors: last == null
                    ? const [Color(0xFF9A3412), Color(0xFFEA580C)]
                    : const [Color(0xFF0E5C7C), Color(0xFF0EA5E9)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        last == null
                            ? Icons.cloud_off_rounded
                            : Icons.cloud_done_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Text(
                          last == null
                              ? 'Aucune sauvegarde'
                              : 'Dernière sauvegarde',
                          style: context.text.titleMedium
                              ?.copyWith(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.md),
                  Text(
                    last == null
                        ? 'Si vous perdez ce téléphone, vos données '
                            'financières sont perdues avec lui.'
                        : DateFmt.withTime(last.createdAt),
                    style: context.text.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                  if (last != null) ...[
                    const SizedBox(height: Gap.xs),
                    Text(
                      '${last.fileName} · ${_size(last.sizeBytes)}',
                      style: context.text.labelSmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // ── Actions ──────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, 0),
            child: Column(
              children: [
                FilledButton.icon(
                  onPressed: _working ? null : _backupNow,
                  icon: _working
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.2, color: Colors.white),
                        )
                      : const Icon(Icons.backup_rounded),
                  label: Text(_working
                      ? 'Sauvegarde en cours…'
                      : 'Sauvegarder maintenant'),
                ),
                const SizedBox(height: Gap.sm),
                OutlinedButton.icon(
                  onPressed: _working ? null : _restoreFromFile,
                  icon: const Icon(Icons.restore_rounded),
                  label: const Text('Restaurer une sauvegarde'),
                ),
              ],
            ),
          ),

          if (_status != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, 0),
              child: FinCard(
                color: context.c.surfaceContainerHighest,
                border: false,
                child: Text(_status!, style: context.text.bodySmall),
              ),
            ),

          // ── How it works ─────────────────────────────────────────────
          const SectionHeader('Comment fonctionne la sauvegarde'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FinCard(
              child: Column(
                children: [
                  _step(context, '1', 'Préparation',
                      'Une copie cohérente de toutes vos données est '
                      'extraite en une seule lecture.'),
                  _step(context, '2', 'Chiffrement',
                      'L’archive est chiffrée en AES-256 avec une clé '
                      'conservée dans le coffre sécurisé de l’appareil.'),
                  _step(context, '3', 'Empreinte d’intégrité',
                      'Une empreinte SHA-256 est inscrite dans l’entête : '
                      'une archive altérée sera refusée à la restauration.'),
                  _step(context, '4', 'Destination',
                      'Le fichier reste sur l’appareil et peut être '
                      'partagé vers Drive, une carte SD ou un ordinateur.',
                      last: true),
                ],
              ),
            ),
          ),

          // ── Google Drive ─────────────────────────────────────────────
          const SectionHeader('Google Drive'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FinCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconChip(Icons.cloud_rounded,
                          color: context.transferColor, size: 42),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Envoi automatique vers Drive',
                                style: context.text.titleSmall),
                            Text('Non encore activé',
                                style: context.text.bodySmall),
                          ],
                        ),
                      ),
                      FinBadge('À configurer', color: context.feeColor),
                    ],
                  ),
                  const SizedBox(height: Gap.md),
                  Text(
                    'L’envoi direct dans le dossier privé appDataFolder de '
                    'Drive exige des identifiants OAuth propres à '
                    'l’application, créés dans la console Google Cloud et '
                    'liés à la signature de l’APK. Tant qu’ils ne sont pas '
                    'configurés, utilisez « Partager » sur une sauvegarde '
                    'ci-dessous : le fichier est déjà chiffré, et Drive le '
                    'reçoit tel quel.',
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
          ),

          // ── History ──────────────────────────────────────────────────
          SectionHeader(
            'Historique des sauvegardes',
            subtitle: history.isEmpty
                ? null
                : '${history.length} version${history.length > 1 ? 's' : ''}',
          ),
          if (history.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: FinCard(
                child: Text('Aucune sauvegarde enregistrée.',
                    style: context.text.bodyMedium),
              ),
            )
          else
            for (final h in history)
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
                child: FinCard(
                  padding: const EdgeInsets.all(Gap.md),
                  child: Row(
                    children: [
                      IconChip(Icons.inventory_2_rounded,
                          size: 40, iconSize: 18),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(DateFmt.withTime(h.createdAt),
                                style: context.text.titleSmall),
                            Text(
                              '${_size(h.sizeBytes)} · schéma v${h.schemaVersion ?? 1}'
                              '${h.checksum == null ? '' : ' · ${h.checksum!.substring(0, 8)}'}',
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
                        icon: const Icon(Icons.delete_outline_rounded,
                            size: 20),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _step(BuildContext context, String n, String title, String body,
          {bool last = false}) =>
      Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : Gap.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: context.c.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(n,
                  style: context.text.labelSmall
                      ?.copyWith(color: context.c.primary)),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.text.titleSmall),
                  Text(body, style: context.text.bodySmall),
                ],
              ),
            ),
          ],
        ),
      );

  static String _size(int? bytes) {
    if (bytes == null) return '—';
    if (bytes < 1024) return '$bytes o';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} Ko';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }

  Future<void> _backupNow() async {
    setState(() {
      _working = true;
      _status = null;
    });
    try {
      final file = await ref.read(backupServiceProvider).createBackup();
      if (!mounted) return;
      setState(() {
        _working = false;
        _status = 'Sauvegarde créée : ${file.fileName} '
            '(${file.rowCount} enregistrements, ${_size(file.sizeBytes)}). '
            'Empreinte vérifiée.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _status = 'Sauvegarde impossible : $e';
      });
    }
  }

  Future<void> _share(BackupHistoryRow row) async {
    try {
      final path = await ref.read(backupServiceProvider).pathOf(row.fileName);
      if (path == null) {
        if (!mounted) return;
        setState(() => _status =
            'Fichier introuvable sur cet appareil : ${row.fileName}');
        return;
      }
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path)],
          text: 'Sauvegarde FinTrack chiffrée du '
              '${DateFmt.full(row.createdAt)}',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Partage impossible : $e');
    }
  }

  Future<void> _restoreFromFile() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Choisir une sauvegarde FinTrack',
      type: FileType.any,
    );
    final path = picked?.path;
    if (path == null) return;

    setState(() {
      _working = true;
      _status = null;
    });

    final service = ref.read(backupServiceProvider);
    final inspection = await service.inspect(path);

    if (!mounted) return;
    setState(() => _working = false);

    if (!inspection.isValid) {
      // §17: a corrupted archive is refused, not restored partially.
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: Icon(Icons.gpp_bad_rounded, color: ctx.c.error, size: 32),
          title: const Text('Restauration refusée'),
          content: Text(inspection.error ?? 'Sauvegarde invalide.'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Compris'),
            ),
          ],
        ),
      );
      return;
    }

    // BR-014: never overwrite local data without an explicit confirmation.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded,
            color: ctx.feeColor, size: 32),
        title: const Text('Remplacer les données actuelles ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cette sauvegarde du ${DateFmt.withTime(inspection.createdAt!)} '
              'contient ${inspection.rowCount} enregistrements. Son '
              'intégrité a été vérifiée.',
              style: ctx.text.bodyMedium,
            ),
            const SizedBox(height: Gap.md),
            Text(
              'Toutes les données actuellement sur cet appareil seront '
              'remplacées. Une copie de sécurité de l’état actuel sera '
              'créée avant le remplacement.',
              style: ctx.text.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restaurer'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _working = true);
    final result =
        await service.restore(inspection, confirmed: true);

    if (!mounted) return;
    setState(() {
      _working = false;
      _status = result.ok
          ? '${result.rowsRestored} enregistrements restaurés. '
              'Les soldes ont été recalculés depuis les écritures.'
          : result.error;
    });
  }

  Future<void> _delete(BackupHistoryRow row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette sauvegarde ?'),
        content: Text(
          'La version du ${DateFmt.withTime(row.createdAt)} sera '
          'définitivement supprimée de cet appareil.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Conserver'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: ctx.c.error),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(backupServiceProvider).deleteBackup(row);
    }
  }
}
