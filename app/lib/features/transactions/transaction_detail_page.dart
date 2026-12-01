import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/attachments/attachment_store.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/ledger/ledger_models.dart';
import '../../core/ledger/views.dart';
import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/feature_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/surfaces.dart';

/// One operation, movement by movement.
///
/// The screen shows the double-entry truth rather than a summary: which wallet
/// was debited, which was credited, and what the fee was. The two ways to
/// undo it are offered explicitly — void (the operation never really happened)
/// or reverse (post the opposite and keep both on file) — because the spec
/// forbids silent deletion (BR-010, §10.3).
class TransactionDetailPage extends ConsumerWidget {
  const TransactionDetailPage({super.key, required this.transactionId});

  final String transactionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final tx = ref.watch(transactionProvider(transactionId)).value;

    if (tx == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.search_off_rounded,
          title: 'Opération introuvable',
          message: 'Cette opération n’existe pas ou plus.',
        ),
      );
    }

    final accent = tx.type == TxType.transfer
        ? context.transferColor
        : tx.type.isInflow
            ? context.incomeColor
            : context.expenseColor;

    return Scaffold(
      appBar: AppBar(
        title: Text(tx.type.label),
        actions: [
          if (!tx.isVoided)
            PopupMenuButton<String>(
              onSelected: (v) => switch (v) {
                'void' => _void(context, ref, tx),
                'reverse' => _reverse(context, ref, tx),
                _ => Future<void>.value(),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'reverse',
                  child: Row(children: [
                    Icon(Icons.undo_rounded, size: 18),
                    SizedBox(width: Gap.md),
                    Text('Contre-passer'),
                  ]),
                ),
                PopupMenuItem(
                  value: 'void',
                  child: Row(children: [
                    Icon(Icons.block_rounded, size: 18),
                    SizedBox(width: Gap.md),
                    Text('Annuler l’opération'),
                  ]),
                ),
              ],
            ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.xxxl),
        children: [
          // ── Headline ─────────────────────────────────────────────────
          FinCard(
            padding: const EdgeInsets.all(Gap.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconChip(tx.type.icon, color: accent, size: 46,
                        iconSize: 21),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tx.title, style: context.text.titleMedium),
                          Text(DateFmt.withTime(tx.date),
                              style: context.text.bodySmall),
                        ],
                      ),
                    ),
                    if (tx.isVoided)
                      FinBadge('Annulée',
                          color: context.c.onSurfaceVariant,
                          icon: Icons.block_rounded)
                    else
                      FinBadge('Validée',
                          color: context.incomeColor,
                          icon: Icons.check_rounded),
                  ],
                ),
                const SizedBox(height: Gap.xl),
                AmountText(
                  tx.principalAmount,
                  hidden: hidden,
                  style: context.text.displaySmall,
                  color: accent,
                ),
                if (tx.fee.isPositive) ...[
                  const SizedBox(height: Gap.md),
                  Divider(color: context.c.outlineVariant),
                  const SizedBox(height: Gap.sm),
                  // The worked example of §4.1, rendered for real data.
                  _calcLine(context, 'Montant principal', tx.principalAmount,
                      hidden),
                  _calcLine(context, 'Frais', tx.fee, hidden,
                      color: context.feeColor),
                  if (tx.type == TxType.transfer && tx.receivedAmount != null)
                    _calcLine(
                        context, 'Montant reçu', tx.receivedAmount!, hidden,
                        color: context.incomeColor),
                  const SizedBox(height: Gap.sm),
                  Divider(color: context.c.outlineVariant),
                  const SizedBox(height: Gap.sm),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tx.type.isInflow ? 'Crédit net' : 'Débit total',
                          style: context.text.titleSmall,
                        ),
                      ),
                      AmountText(
                        tx.sourceWallet == null
                            ? tx.principalAmount + tx.fee
                            : tx.netFor(tx.sourceWallet!.id).abs,
                        hidden: hidden,
                        style: context.text.titleLarge,
                        color: tx.type.isInflow
                            ? context.incomeColor
                            : context.expenseColor,
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.sm),
                  Text(
                    'Les frais sont comptabilisés séparément du montant '
                    'principal : vos rapports distinguent ce que vous avez '
                    'dépensé de ce que les opérations vous ont coûté.',
                    style: context.text.bodySmall,
                  ),
                ],
              ],
            ),
          ),

          if (tx.isVoided && tx.row.voidReason != null) ...[
            const SizedBox(height: Gap.md),
            FinCard(
              color: context.c.surfaceContainerHighest,
              border: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MicroLabel('Motif de l’annulation'),
                  const SizedBox(height: Gap.xs),
                  Text(tx.row.voidReason!, style: context.text.bodyMedium),
                  if (tx.row.voidedAt != null)
                    Text('Le ${DateFmt.withTime(tx.row.voidedAt!)}',
                        style: context.text.bodySmall),
                ],
              ),
            ),
          ],

          // ── Movements ────────────────────────────────────────────────
          const SectionHeader(
            'Mouvements',
            subtitle: 'Les écritures qui composent cette opération',
            padding: EdgeInsets.only(top: Gap.xxl, bottom: Gap.md),
          ),
          FinCard(
            child: Column(
              children: [
                for (var i = 0; i < tx.entries.length; i++) ...[
                  if (i > 0) Divider(color: context.c.outlineVariant),
                  _EntryRow(
                    entry: tx.entries[i],
                    walletName:
                        tx.walletsById[tx.entries[i].walletId]?.name ?? '?',
                    hidden: hidden,
                  ),
                ],
              ],
            ),
          ),

          // ── Details ──────────────────────────────────────────────────
          const SectionHeader(
            'Détails',
            padding: EdgeInsets.only(top: Gap.xxl, bottom: Gap.md),
          ),
          FinCard(
            child: Column(
              children: [
                _info(context, 'Référence', tx.row.reference),
                if (tx.category != null)
                  _info(context, 'Catégorie', tx.category!.name),
                if (tx.sourceWallet != null)
                  _info(
                    context,
                    tx.type == TxType.transfer ? 'Depuis' : 'Portefeuille',
                    tx.sourceWallet!.name,
                    onTap: () =>
                        context.push('/wallets/${tx.sourceWallet!.id}'),
                  ),
                if (tx.type == TxType.transfer && tx.destinationWallet != null)
                  _info(context, 'Vers', tx.destinationWallet!.name,
                      onTap: () =>
                          context.push('/wallets/${tx.destinationWallet!.id}')),
                if (tx.row.counterparty?.isNotEmpty == true)
                  _info(context, 'Tiers', tx.row.counterparty!),
                if (tx.row.location?.isNotEmpty == true)
                  _info(context, 'Lieu', tx.row.location!),
                if (tx.row.reason?.isNotEmpty == true)
                  _info(context, 'Motif', tx.row.reason!),
                if (tx.row.useOfFunds?.isNotEmpty == true)
                  _info(context, 'Usage des fonds', tx.row.useOfFunds!),
                if (tx.row.notes?.isNotEmpty == true)
                  _info(context, 'Notes', tx.row.notes!),
                _info(context, 'Enregistrée le',
                    DateFmt.withTime(tx.row.createdAt)),
                if (tx.row.updatedAt.difference(tx.row.createdAt).inSeconds > 2)
                  _info(context, 'Modifiée le',
                      DateFmt.withTime(tx.row.updatedAt), last: true),
              ],
            ),
          ),

          // ── Receipts ─────────────────────────────────────────────────
          _Receipts(transactionId: tx.id),

          if (tx.isAutomatic) ...[
            const SizedBox(height: Gap.md),
            FinCard(
              onTap: () => context.push('/recurring'),
              child: Row(
                children: [
                  IconChip(Icons.event_repeat_rounded,
                      color: context.feeColor, size: 40, iconSize: 18),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text(
                      'Enregistr\u00E9e automatiquement par une op\u00E9ration '
                      'r\u00E9currente, \u00E0 sa date d\u2019\u00E9ch\u00E9ance.',
                      style: context.text.bodySmall,
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ],

          if (tx.row.reversesTransactionId != null) ...[
            const SizedBox(height: Gap.md),
            FinCard(
              onTap: () =>
                  context.push('/tx/${tx.row.reversesTransactionId}'),
              child: Row(
                children: [
                  IconChip(Icons.undo_rounded, size: 40, iconSize: 18),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text(
                      'Cette écriture contre-passe une opération antérieure.',
                      style: context.text.bodySmall,
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _calcLine(
    BuildContext context,
    String label,
    Money value,
    bool hidden, {
    Color? color,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(child: Text(label, style: context.text.bodyMedium)),
            AmountText(value,
                hidden: hidden, style: context.text.labelLarge, color: color),
          ],
        ),
      );

  Widget _info(
    BuildContext context,
    String label,
    String value, {
    VoidCallback? onTap,
    bool last = false,
  }) =>
      Column(
        children: [
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(Radii.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Gap.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 112,
                    child: Text(label, style: context.text.bodySmall),
                  ),
                  Expanded(
                    child: Text(value, style: context.text.bodyMedium),
                  ),
                  if (onTap != null)
                    Icon(Icons.chevron_right_rounded,
                        size: 18, color: context.c.onSurfaceVariant),
                ],
              ),
            ),
          ),
          if (!last) Divider(color: context.c.outlineVariant, height: 1),
        ],
      );

  Future<void> _void(BuildContext context, WidgetRef ref, TxView tx) async {
    final reason = await _askReason(
      context,
      title: 'Annuler cette opération ?',
      message:
          'L’opération restera visible dans l’historique, marquée comme '
          'annulée, et cessera d’être comptée dans les soldes. '
          'Un motif est obligatoire.',
      confirmLabel: 'Annuler l’opération',
    );
    if (reason == null) return;
    try {
      await ref.read(ledgerProvider).voidTransaction(tx.id, reason);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Opération annulée.')),
      );
    } on LedgerException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _reverse(
      BuildContext context, WidgetRef ref, TxView tx) async {
    final reason = await _askReason(
      context,
      title: 'Contre-passer cette opération ?',
      message:
          'Une écriture inverse sera enregistrée : les deux opérations '
          'restent visibles et les soldes reviennent à leur état antérieur. '
          'C’est la méthode recommandée pour corriger une opération '
          'déjà validée.',
      confirmLabel: 'Contre-passer',
    );
    if (reason == null) return;
    try {
      final posted =
          await ref.read(ledgerProvider).reverseTransaction(tx.id, reason);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Contre-passation enregistrée · ${posted.reference}')),
      );
    } on LedgerException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<String?> _askReason(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
  }) =>
      showDialog<String>(
        context: context,
        builder: (_) => _ReasonDialog(
          title: title,
          message: message,
          confirmLabel: confirmLabel,
        ),
      );
}

/// Owns its controller so it outlives the dialog's closing animation.
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
  });

  final String title;
  final String message;
  final String confirmLabel;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.message, style: context.text.bodyMedium),
            const SizedBox(height: Gap.lg),
            FinTextField(
              controller: _reason,
              label: 'Motif',
              autofocus: true,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Retour'),
          ),
          FilledButton(
            onPressed: _reason.text.trim().isEmpty
                ? null
                : () => Navigator.of(context).pop(_reason.text.trim()),
            child: Text(widget.confirmLabel),
          ),
        ],
      );
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.walletName,
    required this.hidden,
  });

  final EntryRow entry;
  final String walletName;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final type = EntryType.parse(entry.entryType);
    final kind = EntryKind.parse(entry.entryKind);
    final isCredit = type == EntryType.credit;
    final color = kind == EntryKind.fee
        ? context.feeColor
        : isCredit
            ? context.incomeColor
            : context.expenseColor;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.sm),
      child: Row(
        children: [
          IconChip(
            kind == EntryKind.fee
                ? Icons.bolt_rounded
                : isCredit
                    ? Icons.add_rounded
                    : Icons.remove_rounded,
            color: color,
            size: 36,
            iconSize: 17,
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(walletName, style: context.text.titleSmall),
                Text(
                  [
                    kind == EntryKind.fee
                        ? 'Frais'
                        : isCredit
                            ? 'Crédit'
                            : 'Débit',
                    if (entry.memo?.isNotEmpty == true) entry.memo!,
                    if (entry.exchangeRate != null)
                      'taux ${entry.exchangeRate}',
                  ].join(' · '),
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          AmountText(
            Money(
              isCredit ? entry.amountMinor : -entry.amountMinor,
              entry.currencyCode,
            ),
            hidden: hidden,
            signed: true,
            color: color,
            style: context.text.labelLarge,
          ),
        ],
      ),
    );
  }
}


class _Receipts extends ConsumerWidget {
  const _Receipts({required this.transactionId});
  final String transactionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items =
        ref.watch(attachmentsProvider(transactionId)).value ?? const <AttachmentRow>[];
    final store = AttachmentStore(ref.read(databaseProvider));

    Future<void> add() async {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        useSafeArea: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_rounded),
                title: const Text('Prendre une photo'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded),
                title: const Text('Choisir dans la galerie'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (source == null) return;
      final f = await store.pick(source);
      if (f != null) await store.attach(transactionId, [f]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          'Justificatifs',
          subtitle: items.isEmpty ? 'Aucun justificatif joint' : null,
          actionLabel: 'Ajouter',
          onAction: add,
          padding: const EdgeInsets.only(top: Gap.xxl, bottom: Gap.md),
        ),
        if (items.isNotEmpty)
          SizedBox(
            height: 104,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: Gap.sm),
              itemBuilder: (_, i) {
                final a = items[i];
                return GestureDetector(
                  onTap: () => _open(context, store, a),
                  child: Hero(
                    tag: 'receipt-${a.id}',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.md),
                      child: Image.file(
                        File(a.filePath),
                        width: 104,
                        height: 104,
                        fit: BoxFit.cover,
                        cacheWidth: 260,
                        errorBuilder: (_, _, _) => Container(
                          width: 104,
                          height: 104,
                          color: context.c.surfaceContainerHighest,
                          child: const Icon(Icons.broken_image_rounded),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  void _open(BuildContext context, AttachmentStore store, AttachmentRow a) =>
      Navigator.of(context).push(
        PageRouteBuilder<void>(
          opaque: false,
          barrierColor: Colors.black,
          pageBuilder: (ctx, _, _) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              actions: [
                IconButton(
                  tooltip: 'Retirer ce justificatif',
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    await store.remove(a);
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
            body: Center(
              child: Hero(
                tag: 'receipt-${a.id}',
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Image.file(File(a.filePath)),
                ),
              ),
            ),
          ),
          transitionsBuilder: (_, anim, _, child) =>
              FadeTransition(opacity: anim, child: child),
        ),
      );
}
