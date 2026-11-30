import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/money/money_format.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/surfaces.dart';

/// The change log (§10.3, BR-018).
///
/// Every create, edit, void, reversal and archive is recorded with a
/// timestamp. Showing it to the user is the point: a financial record that
/// can be altered invisibly is not a record.
class AuditPage extends ConsumerWidget {
  const AuditPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(auditLogProvider).value ?? const <AuditLogRow>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Journal des modifications')),
      body: entries.isEmpty
          ? const EmptyState(
              icon: Icons.history_rounded,
              title: 'Journal vide',
              message:
                  'Chaque création, modification ou annulation sera '
                  'enregistrée ici avec sa date.',
            )
          : ListView.separated(
              padding:
                  const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.xxxl),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
              itemBuilder: (_, i) {
                final e = entries[i];
                final (icon, color) = _visual(context, e.action);
                return FinCard(
                  padding: const EdgeInsets.all(Gap.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconChip(icon, color: color, size: 38, iconSize: 17),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${_actionLabel(e.action)} · ${_entityLabel(e.entity)}',
                              style: context.text.titleSmall,
                            ),
                            Text(DateFmt.withTime(e.createdAt),
                                style: context.text.bodySmall),
                            if (e.newValue != null) ...[
                              const SizedBox(height: Gap.xs),
                              Text(e.newValue!,
                                  style: context.text.bodySmall?.copyWith(
                                    color: context.c.onSurface,
                                  )),
                            ],
                            if (e.oldValue != null)
                              Text(
                                'Avant : ${e.oldValue}',
                                style: context.text.labelSmall,
                              ),
                            if (e.reason != null) ...[
                              const SizedBox(height: Gap.xs),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: Gap.sm, vertical: 3),
                                decoration: BoxDecoration(
                                  color: context.c.surfaceContainerHighest,
                                  borderRadius:
                                      BorderRadius.circular(Radii.sm),
                                ),
                                child: Text('Motif : ${e.reason}',
                                    style: context.text.labelSmall),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  (IconData, Color) _visual(BuildContext context, String action) =>
      switch (action) {
        'create' => (Icons.add_circle_outline_rounded, context.incomeColor),
        'post' => (Icons.check_circle_outline_rounded, context.incomeColor),
        'edit' => (Icons.edit_outlined, context.c.secondary),
        'void' => (Icons.block_rounded, context.expenseColor),
        'reverse' => (Icons.undo_rounded, context.feeColor),
        'adjust' => (Icons.tune_rounded, context.feeColor),
        'archive' => (Icons.archive_outlined, context.c.onSurfaceVariant),
        'restore' => (Icons.unarchive_outlined, context.transferColor),
        _ => (Icons.circle_outlined, context.c.onSurfaceVariant),
      };

  String _actionLabel(String a) => switch (a) {
        'create' => 'Création',
        'post' => 'Opération enregistrée',
        'edit' => 'Modification',
        'void' => 'Annulation',
        'reverse' => 'Contre-passation',
        'adjust' => 'Correction de solde',
        'archive' => 'Archivage',
        'restore' => 'Restauration',
        _ => a,
      };

  String _entityLabel(String e) => switch (e) {
        'wallet' => 'portefeuille',
        'person' => 'personne',
        'transaction' => 'opération',
        'goal' => 'objectif',
        _ => e,
      };
}
