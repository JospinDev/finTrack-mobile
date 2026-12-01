import 'package:flutter/material.dart';

import '../../core/database/enums.dart';
import '../../core/ledger/views.dart';
import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/theme/app_theme.dart';
import 'amount_text.dart';
import 'surfaces.dart';

/// One operation in a list.
///
/// Signals, in order of visual weight: the amount and its direction, what it
/// was, which wallet it touched, and — only when there is one — the fee, shown
/// on its own line so the real cost of an operation is never hidden inside the
/// headline figure (BR-007).
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.tx,
    this.hidden = false,
    this.onTap,
    this.walletContext,
    this.showDate = true,
  });

  final TxView tx;
  final bool hidden;
  final VoidCallback? onTap;

  /// When shown inside one wallet's history, amounts are the net effect on
  /// that wallet rather than the operation's headline amount.
  final String? walletContext;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final type = tx.type;
    final (color, icon) = _visual(context, type);

    final Money shown = walletContext != null
        ? tx.netFor(walletContext!)
        : tx.principalAmount;

    final signed = walletContext != null ||
        type.isInflow ||
        type.isOutflow ||
        type == TxType.adjustment;

    final displayed = walletContext != null
        ? shown
        : type.isOutflow
            ? -shown
            : shown;

    return FinCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
          horizontal: Gap.md, vertical: Gap.md),
      child: Opacity(
        opacity: tx.isVoided ? 0.55 : 1,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconChip(icon, color: color),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tx.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleSmall?.copyWith(
                            decoration: tx.isVoided
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: Gap.sm),
                      AmountText(
                        displayed,
                        hidden: hidden,
                        signed: signed,
                        semantic: type == TxType.transfer
                            ? AmountSemantic.transfer
                            : AmountSemantic.auto,
                        style: context.text.titleSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          [
                            if (showDate) DateFmt.relative(tx.date),
                            if (tx.subtitle.isNotEmpty) tx.subtitle,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall,
                        ),
                      ),
                      if (tx.fee.isPositive) ...[
                        const SizedBox(width: Gap.sm),
                        Row(
                          children: [
                            Icon(Icons.bolt_rounded,
                                size: 12, color: context.feeColor),
                            const SizedBox(width: 2),
                            AmountText(
                              tx.fee,
                              hidden: hidden,
                              withCode: false,
                              compact: true,
                              semantic: AmountSemantic.fee,
                              style: context.text.labelMedium,
                            ),
                            Text(
                              ' frais',
                              style: context.text.labelSmall
                                  ?.copyWith(color: context.feeColor),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                  if (tx.isVoided)
                    Padding(
                      padding: const EdgeInsets.only(top: Gap.sm),
                      child: FinBadge(
                        'Annulée',
                        color: context.c.onSurfaceVariant,
                        icon: Icons.block_rounded,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  (Color, IconData) _visual(BuildContext context, TxType type) => switch (type) {
        TxType.expense => (context.expenseColor, Icons.arrow_outward_rounded),
        TxType.withdrawal => (context.expenseColor, Icons.upload_rounded),
        TxType.externalTransfer => (context.expenseColor, Icons.send_rounded),
        TxType.income => (context.incomeColor, Icons.south_west_rounded),
        TxType.deposit => (context.incomeColor, Icons.download_rounded),
        TxType.receive => (context.incomeColor, Icons.call_received_rounded),
        TxType.refund => (context.incomeColor, Icons.replay_rounded),
        TxType.transfer => (context.transferColor, Icons.swap_horiz_rounded),
        TxType.adjustment => (context.feeColor, Icons.tune_rounded),
        TxType.reversal => (context.c.onSurfaceVariant, Icons.undo_rounded),
        TxType.fee => (context.feeColor, Icons.bolt_rounded),
        TxType.debtOut => (context.c.secondary, Icons.north_east_rounded),
        TxType.debtIn => (context.c.secondary, Icons.south_west_rounded),
      };
}

/// Date separator inside a transaction list.
class DateDivider extends StatelessWidget {
  const DateDivider(this.date, {super.key, this.total});

  final DateTime date;
  final Money? total;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(
            left: Gap.xs, right: Gap.xs, top: Gap.xl, bottom: Gap.sm),
        child: Row(
          children: [
            Text(
              DateFmt.relative(date),
              style: context.text.labelLarge
                  ?.copyWith(color: context.c.onSurfaceVariant),
            ),
            const SizedBox(width: Gap.md),
            Expanded(child: Divider(color: context.c.outlineVariant)),
            if (total != null) ...[
              const SizedBox(width: Gap.md),
              AmountText(
                total!,
                signed: true,
                semantic: AmountSemantic.auto,
                style: context.text.labelLarge,
              ),
            ],
          ],
        ),
      );
}

/// Groups operations by calendar day and renders dividers between them.
List<Widget> buildGroupedTransactions({
  required List<TxView> items,
  required bool hidden,
  required void Function(TxView) onTap,
  String? walletContext,
}) {
  final out = <Widget>[];
  DateTime? currentDay;
  var index = 0;

  for (final tx in items) {
    final day = DateTime(tx.date.year, tx.date.month, tx.date.day);
    if (currentDay == null || day != currentDay) {
      currentDay = day;
      out.add(DateDivider(day));
    }
    out.add(
      StaggeredFadeIn(
        index: index++,
        child: Padding(
          padding: const EdgeInsets.only(bottom: Gap.sm),
          child: TransactionTile(
            tx: tx,
            hidden: hidden,
            walletContext: walletContext,
            showDate: false,
            onTap: () => onTap(tx),
          ),
        ),
      ),
    );
  }
  return out;
}
