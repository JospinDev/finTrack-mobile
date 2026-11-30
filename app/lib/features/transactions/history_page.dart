import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/enums.dart';
import '../../core/ledger/views.dart';
import '../../core/money/money.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/surfaces.dart';
import '../../shared/widgets/transaction_tile.dart';

/// Full operation history with filters (§15 "Transaction History").
class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(txFilterProvider).search;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final filter = ref.watch(txFilterProvider);
    final txs =
        ref.watch(filteredTransactionsProvider).value ?? const <TxView>[];
    final currency = ref.watch(primaryCurrencyProvider);

    // Period totals for what is currently on screen, so the filter feels
    // like an answer and not just a shorter list.
    var inflow = Money.zero(currency);
    var outflow = Money.zero(currency);
    var fees = Money.zero(currency);
    for (final t in txs.where((t) => !t.isVoided)) {
      if (t.principalAmount.currencyCode != currency) continue;
      if (t.type.isInflow) inflow += t.principalAmount;
      if (t.type.isOutflow) outflow += t.principalAmount;
      if (t.fee.currencyCode == currency) fees += t.fee;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Historique'),
        actions: [
          VisibilityToggle(
            visible: !hidden,
            onToggle: () => ref.read(balanceVisibleProvider.notifier).toggle(),
          ),
          if (filter.isActive)
            IconButton(
              tooltip: 'Réinitialiser les filtres',
              onPressed: () {
                _search.clear();
                ref.read(txFilterProvider.notifier).reset();
              },
              icon: const Icon(Icons.filter_alt_off_rounded),
            ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.md),
            child: TextField(
              controller: _search,
              onChanged: (v) =>
                  ref.read(txFilterProvider.notifier).setSearch(v),
              decoration: InputDecoration(
                hintText: 'Description, référence, portefeuille…',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: filter.search.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _search.clear();
                          ref.read(txFilterProvider.notifier).setSearch('');
                        },
                      ),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: Gap.lg, vertical: Gap.md),
              ),
            ),
          ),

          SizedBox(
            height: 42,
            child: SegmentedChoice<ReportRange>(
              scrollable: true,
              values: const [
                ReportRange.all,
                ReportRange.day,
                ReportRange.week,
                ReportRange.month,
                ReportRange.year,
              ],
              selected: filter.range,
              labelOf: (r) => r == ReportRange.all ? 'Tout' : r.label,
              onChanged: (r) =>
                  ref.read(txFilterProvider.notifier).setRange(r),
            ),
          ),

          const SizedBox(height: Gap.sm),

          SizedBox(
            height: 42,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: Row(
                children: [
                  for (final t in TxType.values.where(
                    (t) => t != TxType.reversal,
                  ))
                    Padding(
                      padding: const EdgeInsets.only(right: Gap.sm),
                      child: FilterChip(
                        label: Text(t.label),
                        avatar: Icon(t.icon, size: 15),
                        selected: filter.types.contains(t),
                        onSelected: (_) =>
                            ref.read(txFilterProvider.notifier).toggleType(t),
                      ),
                    ),
                ],
              ),
            ),
          ),

          if (txs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, 0),
              child: FinCard(
                padding: const EdgeInsets.symmetric(
                    horizontal: Gap.lg, vertical: Gap.md),
                child: Row(
                  children: [
                    _total(context, 'Entrées', inflow, context.incomeColor,
                        hidden),
                    _sep(context),
                    _total(context, 'Sorties', outflow, context.expenseColor,
                        hidden),
                    _sep(context),
                    _total(context, 'Frais', fees, context.feeColor, hidden),
                  ],
                ),
              ),
            ),

          Expanded(
            child: txs.isEmpty
                ? EmptyState(
                    icon: filter.isActive
                        ? Icons.filter_alt_off_rounded
                        : Icons.receipt_long_rounded,
                    title: filter.isActive
                        ? 'Aucun résultat'
                        : 'Aucune opération',
                    message: filter.isActive
                        ? 'Aucune opération ne correspond à ces filtres.'
                        : 'Vos dépenses, revenus et transferts apparaîtront ici.',
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(
                        Gap.xl, 0, Gap.xl, Gap.xxxl),
                    children: buildGroupedTransactions(
                      items: txs,
                      hidden: hidden,
                      onTap: (tx) => context.push('/tx/${tx.id}'),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _sep(BuildContext context) => Container(
        width: 1,
        height: 28,
        margin: const EdgeInsets.symmetric(horizontal: Gap.sm),
        color: context.c.outlineVariant,
      );

  Widget _total(
    BuildContext context,
    String label,
    Money value,
    Color color,
    bool hidden,
  ) =>
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: context.text.labelSmall),
            AmountText(
              value,
              hidden: hidden,
              compact: true,
              withCode: false,
              color: color,
              style: context.text.titleSmall,
            ),
          ],
        ),
      );
}
