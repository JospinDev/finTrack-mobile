import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/ledger/views.dart';
import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/feature_providers.dart';
import '../../core/recurring/recurring_engine.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ids.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/pickers.dart';
import '../../shared/widgets/surfaces.dart';

/// Recurring operations (V2, §11.3): rent, subscriptions, salary, bank fees.
class RecurringPage extends ConsumerStatefulWidget {
  const RecurringPage({super.key, this.openNew = false});
  final bool openNew;

  @override
  ConsumerState<RecurringPage> createState() => _RecurringPageState();
}

class _RecurringPageState extends ConsumerState<RecurringPage> {
  @override
  void initState() {
    super.initState();
    if (widget.openNew) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => showRecurringSheet(context, ref));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final rules =
        ref.watch(recurringRulesProvider).value ?? const <RecurringRow>[];
    final wallets = {
      for (final w in ref.watch(allWalletsProvider).value ?? const <WalletView>[])
        w.id: w,
    };
    final now = DateTime.now();
    final due = rules
        .where((r) => r.isActive && !r.autoPost && !r.nextRunOn.isAfter(now))
        .toList();
    final active = rules.where((r) => r.isActive && !due.contains(r)).toList();
    final paused = rules.where((r) => !r.isActive).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Opérations récurrentes')),
      body: rules.isEmpty
          ? EmptyState(
              icon: Icons.event_repeat_rounded,
              title: 'Aucune opération récurrente',
              message: 'Loyer, abonnement, salaire, frais bancaires : '
                  'enregistrez-les une fois, FinTrack s’en souvient chaque mois.',
              actionLabel: 'Ajouter',
              onAction: () => showRecurringSheet(context, ref),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 110),
              children: [
                if (due.isNotEmpty) ...[
                  const SectionHeader(
                    'À confirmer',
                    subtitle: 'Ces opérations attendent votre accord.',
                    padding: EdgeInsets.only(bottom: Gap.md),
                  ),
                  for (final r in due)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Gap.sm),
                      child: _RuleCard(
                          rule: r, wallet: wallets[r.walletId], hidden: hidden, due: true),
                    ),
                ],
                if (active.isNotEmpty) ...[
                  SectionHeader(
                    'Actives',
                    padding: EdgeInsets.only(
                        top: due.isEmpty ? 0 : Gap.xl, bottom: Gap.md),
                  ),
                  for (final r in active)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Gap.sm),
                      child: _RuleCard(
                          rule: r, wallet: wallets[r.walletId], hidden: hidden),
                    ),
                ],
                if (paused.isNotEmpty) ...[
                  const SectionHeader(
                    'En pause',
                    padding: EdgeInsets.only(top: Gap.xl, bottom: Gap.md),
                  ),
                  for (final r in paused)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Gap.sm),
                      child: Opacity(
                        opacity: 0.6,
                        child: _RuleCard(
                            rule: r, wallet: wallets[r.walletId], hidden: hidden),
                      ),
                    ),
                ],
              ],
            ),
      floatingActionButton: rules.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showRecurringSheet(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Récurrente'),
            ),
    );
  }
}

class _RuleCard extends ConsumerWidget {
  const _RuleCard({
    required this.rule,
    required this.wallet,
    required this.hidden,
    this.due = false,
  });

  final RecurringRow rule;
  final WalletView? wallet;
  final bool hidden;
  final bool due;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = TxType.parse(rule.transactionType);
    final freq = RecurrenceFrequency.parse(rule.frequency);
    final isFee = rule.source == 'walletFee';
    final color = type == TxType.fee
        ? context.feeColor
        : type.isInflow
            ? context.incomeColor
            : type == TxType.transfer
                ? context.transferColor
                : context.expenseColor;
    final amount = Money(rule.amountMinor, rule.currencyCode);

    return FinCard(
      onTap: isFee
          ? () => context.push('/wallets/${rule.walletId}/edit')
          : () => _actions(context, ref),
      color: due ? context.feeColor.withValues(alpha: context.isDark ? 0.1 : 0.06) : null,
      padding: const EdgeInsets.all(Gap.md),
      child: Column(
        children: [
          Row(
            children: [
              IconChip(isFee ? Icons.account_balance_rounded : type.icon,
                  color: color),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(rule.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleSmall),
                    Text(
                      [
                        freq.label,
                        if (wallet != null) wallet!.name,
                        rule.autoPost ? 'automatique' : 'sur confirmation',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Gap.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AmountText(
                    type.isInflow ? amount : -amount,
                    hidden: hidden,
                    signed: true,
                    color: color,
                    style: context.text.titleSmall,
                  ),
                  Text(
                    rule.isActive
                        ? '${due ? 'Dû le' : 'Le'} ${DateFmt.dayMonth(rule.nextRunOn)}'
                        : 'En pause',
                    style: context.text.labelSmall,
                  ),
                ],
              ),
            ],
          ),
          if (due) ...[
            const SizedBox(height: Gap.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(42)),
                    onPressed: () => ref
                        .read(recurringEngineProvider)
                        .skip(rule.id, reason: 'Ignorée par l’utilisateur'),
                    child: const Text('Ignorer'),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(42)),
                    onPressed: () async {
                      final posted =
                          await ref.read(recurringEngineProvider).confirm(rule.id);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(posted == null
                            ? 'Enregistrement impossible.'
                            : '${rule.name} enregistrée · ${posted.reference}'),
                      ));
                    },
                    child: const Text('Enregistrer'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _actions(BuildContext context, WidgetRef ref) =>
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(rule.isActive
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded),
                title: Text(rule.isActive ? 'Mettre en pause' : 'Reprendre'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final db = ref.read(databaseProvider);
                  final resume = !rule.isActive;
                  await (db.update(db.recurringTransactions)
                        ..where((r) => r.id.equals(rule.id)))
                      .write(RecurringTransactionsCompanion(
                    isActive: Value(resume),
                    // Resuming restarts from the next future date, so the
                    // paused months are not charged retroactively.
                    nextRunOn: resume
                        ? Value(_nextFuture(rule))
                        : const Value.absent(),
                  ));
                },
              ),
              if (rule.isActive && rule.nextRunOn.isAfter(DateTime.now()))
                ListTile(
                  leading: const Icon(Icons.bolt_rounded),
                  title: const Text('Enregistrer la prochaine maintenant'),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await ref.read(recurringEngineProvider).confirm(rule.id);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.skip_next_rounded),
                title: const Text('Ignorer la prochaine'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await ref.read(recurringEngineProvider).skip(rule.id);
                },
              ),
            ],
          ),
        ),
      );

  static DateTime _nextFuture(RecurringRow r) {
    var next = r.nextRunOn;
    final now = DateTime.now();
    final freq = RecurrenceFrequency.parse(r.frequency);
    var guard = 0;
    while (!next.isAfter(now) && guard++ < 500) {
      next = RecurringEngine.advance(next, freq, dayOfMonth: r.dayOfMonth);
    }
    return next;
  }
}

// ──────────────────────────────── Creation ──────────────────────────────────

Future<void> showRecurringSheet(BuildContext context, WidgetRef ref) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: const _RecurringForm(),
      ),
    );

class _RecurringForm extends ConsumerStatefulWidget {
  const _RecurringForm();

  @override
  ConsumerState<_RecurringForm> createState() => _RecurringFormState();
}

class _RecurringFormState extends ConsumerState<_RecurringForm> {
  TxType _type = TxType.expense;
  final _name = TextEditingController();
  final _amount = TextEditingController();
  WalletView? _wallet;
  WalletView? _destination;
  CategoryRow? _category;
  RecurrenceFrequency _freq = RecurrenceFrequency.monthly;
  DateTime _first = DateTime.now().add(const Duration(days: 1));
  bool _auto = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  String get _currency => _wallet?.row.currencyCode ?? ref.read(primaryCurrencyProvider);

  @override
  Widget build(BuildContext context) {
    final accent = _type == TxType.income
        ? context.incomeColor
        : _type == TxType.transfer
            ? context.transferColor
            : context.expenseColor;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Opération récurrente', style: context.text.titleLarge),
          const SizedBox(height: Gap.lg),
          SegmentedChoice<TxType>(
            values: const [TxType.expense, TxType.income, TxType.transfer],
            selected: _type,
            labelOf: (t) => switch (t) {
              TxType.expense => 'Dépense',
              TxType.income => 'Revenu',
              _ => 'Transfert',
            },
            iconOf: (t) => t.icon,
            colorOf: (t) => switch (t) {
              TxType.expense => context.expenseColor,
              TxType.income => context.incomeColor,
              _ => context.transferColor,
            },
            onChanged: (t) => setState(() {
              _type = t;
              _category = null;
            }),
          ),
          const SizedBox(height: Gap.lg),
          FinTextField(
            controller: _name,
            label: 'Nom',
            hint: 'Loyer, Canal+, Salaire…',
            icon: Icons.label_outline_rounded,
          ),
          const SizedBox(height: Gap.xl),
          AmountField(
            controller: _amount,
            currencyCode: _currency,
            label: 'Montant',
            accent: accent,
          ),
          const SizedBox(height: Gap.xl),
          PickerRow(
            label: _type == TxType.income ? 'Vers' : 'Depuis',
            value: _wallet?.name,
            icon: Icons.wallet_outlined,
            onTap: () async {
              final w = await pickWallet(context, ref, selectedId: _wallet?.id);
              if (w != null) {
                setState(() {
                  _wallet = w;
                  _amount.clear();
                });
              }
            },
          ),
          if (_type == TxType.transfer) ...[
            const SizedBox(height: Gap.md),
            PickerRow(
              label: 'Vers',
              value: _destination?.name,
              icon: Icons.south_rounded,
              onTap: () async {
                final w = await pickWallet(context, ref,
                    excludeId: _wallet?.id,
                    onlyCurrency: _wallet?.row.currencyCode,
                    selectedId: _destination?.id);
                if (w != null) setState(() => _destination = w);
              },
            ),
          ] else ...[
            const SizedBox(height: Gap.md),
            PickerRow(
              label: 'Catégorie',
              value: _category?.name,
              icon: Icons.sell_outlined,
              onTap: () async {
                final c = await pickCategory(
                  context,
                  ref,
                  _type == TxType.income
                      ? CategoryKind.income
                      : CategoryKind.expense,
                  selectedId: _category?.id,
                );
                if (c != null) setState(() => _category = c);
              },
            ),
          ],
          const SizedBox(height: Gap.xl),
          MicroLabel('Fréquence'),
          const SizedBox(height: Gap.sm),
          SizedBox(
            height: 46,
            child: SegmentedChoice<RecurrenceFrequency>(
              scrollable: true,
              values: RecurrenceFrequency.values,
              selected: _freq,
              labelOf: (f) => f.label,
              onChanged: (f) => setState(() => _freq = f),
            ),
          ),
          const SizedBox(height: Gap.md),
          PickerRow(
            label: 'Première échéance',
            value: DateFmt.full(_first),
            icon: Icons.event_rounded,
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _first,
                firstDate: DateTime.now().subtract(const Duration(days: 60)),
                lastDate: DateTime.now().add(const Duration(days: 730)),
              );
              if (d != null) setState(() => _first = d);
            },
          ),
          const SizedBox(height: Gap.md),
          FinCard(
            padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.sm),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Enregistrer automatiquement',
                          style: context.text.titleSmall),
                      Text(
                        _auto
                            ? 'Ajoutée à l’historique dès l’échéance.'
                            : 'Vous confirmez chaque échéance (montant variable).',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                Switch(value: _auto, onChanged: (v) => setState(() => _auto = v)),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: Gap.md),
            Text(_error!,
                style: context.text.bodySmall?.copyWith(color: context.c.error)),
          ],
          const SizedBox(height: Gap.xxl),
          FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(backgroundColor: accent),
            child: const Text('Créer'),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final amount = parseAmount(_amount.text, _currency);
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Donnez un nom.');
      return;
    }
    if (amount == null || !amount.isPositive) {
      setState(() => _error = 'Saisissez un montant.');
      return;
    }
    if (_wallet == null) {
      setState(() => _error = 'Choisissez le portefeuille.');
      return;
    }
    if (_type == TxType.transfer && _destination == null) {
      setState(() => _error = 'Choisissez la destination.');
      return;
    }
    final db = ref.read(databaseProvider);
    final id = Ids.newId();
    final first = DateTime(_first.year, _first.month, _first.day, 6);
    await db.into(db.recurringTransactions).insert(
          RecurringTransactionsCompanion.insert(
            id: id,
            name: _name.text.trim(),
            transactionType: _type.name,
            walletId: _wallet!.id,
            destinationWalletId: Value(_destination?.id),
            categoryId: Value(_category?.id),
            amountMinor: amount.minor,
            currencyCode: _currency,
            frequency: _freq.name,
            nextRunOn: first,
            dayOfMonth: Value(first.day),
            autoPost: Value(_auto),
          ),
        );
    await db.logAudit(
      entity: 'recurring',
      entityId: id,
      action: 'create',
      newValue: '${_name.text.trim()} ${amount.minor} $_currency',
    );
    // A first date in the past may already be due.
    if (_auto) await ref.read(recurringEngineProvider).runDue();
    if (mounted) Navigator.of(context).pop();
  }
}
