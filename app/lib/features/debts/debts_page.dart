import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/debts/debt_service.dart';
import '../../core/ledger/ledger_models.dart';
import '../../core/ledger/views.dart';
import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/feature_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/pickers.dart';
import '../../shared/widgets/surfaces.dart';
import '../persons/person_form_sheet.dart';

/// Debts and receivables (V2, §11.5).
class DebtsPage extends ConsumerStatefulWidget {
  const DebtsPage({super.key, this.openNew = false});

  /// Opens the creation sheet on arrival (from the quick-actions grid).
  final bool openNew;

  @override
  ConsumerState<DebtsPage> createState() => _DebtsPageState();
}

class _DebtsPageState extends ConsumerState<DebtsPage> {
  DebtDirection _tab = DebtDirection.owedToMe;
  bool _showSettled = false;

  @override
  void initState() {
    super.initState();
    if (widget.openNew) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => showDebtSheet(context, ref));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final all = ref.watch(debtsProvider).value ?? const <DebtView>[];
    final list = all
        .where((d) => d.direction == _tab)
        .where((d) => _showSettled || !d.isSettled)
        .toList();

    MoneyBag openTotal(DebtDirection dir) {
      final bag = MoneyBag();
      for (final d in all.where((d) => d.direction == dir && !d.isSettled)) {
        bag.add(d.remaining);
      }
      return bag;
    }

    final currency = ref.watch(primaryCurrencyProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dettes et prêts'),
        actions: [
          VisibilityToggle(
            visible: !hidden,
            onToggle: () => ref.read(balanceVisibleProvider.notifier).toggle(),
          ),
          IconButton(
            tooltip: _showSettled ? 'Masquer les soldées' : 'Afficher les soldées',
            onPressed: () => setState(() => _showSettled = !_showSettled),
            icon: Icon(_showSettled
                ? Icons.check_circle_rounded
                : Icons.check_circle_outline_rounded),
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 110),
        children: [
          Row(
            children: [
              Expanded(
                child: _TotalTile(
                  label: 'On me doit',
                  bag: openTotal(DebtDirection.owedToMe),
                  currency: currency,
                  hidden: hidden,
                  color: context.incomeColor,
                  icon: Icons.call_received_rounded,
                  selected: _tab == DebtDirection.owedToMe,
                  onTap: () => setState(() => _tab = DebtDirection.owedToMe),
                ),
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: _TotalTile(
                  label: 'Je dois',
                  bag: openTotal(DebtDirection.iOwe),
                  currency: currency,
                  hidden: hidden,
                  color: context.expenseColor,
                  icon: Icons.call_made_rounded,
                  selected: _tab == DebtDirection.iOwe,
                  onTap: () => setState(() => _tab = DebtDirection.iOwe),
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.lg),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Gap.xxl),
              child: EmptyState(
                icon: Icons.handshake_rounded,
                title: _tab == DebtDirection.owedToMe
                    ? 'Personne ne vous doit d’argent'
                    : 'Vous ne devez rien',
                message: 'Notez l’argent prêté ou emprunté, avec son '
                    'échéance, et suivez chaque remboursement.',
                actionLabel: 'Ajouter',
                onAction: () => showDebtSheet(context, ref, direction: _tab),
              ),
            )
          else
            for (var i = 0; i < list.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.md),
                child: StaggeredFadeIn(
                  index: i,
                  child: _DebtCard(debt: list[i], hidden: hidden),
                ),
              ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showDebtSheet(context, ref, direction: _tab),
        icon: const Icon(Icons.add_rounded),
        label: Text(_tab == DebtDirection.owedToMe ? 'Prêt' : 'Dette'),
      ),
    );
  }
}

class _TotalTile extends StatelessWidget {
  const _TotalTile({
    required this.label,
    required this.bag,
    required this.currency,
    required this.hidden,
    required this.color,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final MoneyBag bag;
  final String currency;
  final bool hidden;
  final Color color;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: context.isDark ? 0.16 : 0.09)
              : context.c.surface,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(
            color: selected ? color : context.c.outlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(Radii.lg),
            child: Padding(
              padding: const EdgeInsets.all(Gap.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 16, color: color),
                      const SizedBox(width: Gap.xs),
                      Flexible(
                        child: Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.labelLarge),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.sm),
                  MoneyBagText(
                    bag,
                    primaryCurrency: currency,
                    hidden: hidden,
                    primaryStyle: context.text.titleLarge,
                    secondaryStyle: context.text.labelSmall,
                    color: color,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _DebtCard extends ConsumerWidget {
  const _DebtCard({required this.debt, required this.hidden});

  final DebtView debt;
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owedToMe = debt.direction == DebtDirection.owedToMe;
    final color = debt.isSettled
        ? context.c.onSurfaceVariant
        : owedToMe
            ? context.incomeColor
            : context.expenseColor;
    final palette = FinColors.paletteById(debt.person.colorId);

    return FinCard(
      onTap: () => _showDetail(context, ref, debt),
      padding: const EdgeInsets.all(Gap.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: palette.gradient,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  initialsOf(debt.person.fullName),
                  style: context.text.titleSmall?.copyWith(color: Colors.white),
                ),
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(debt.person.fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleSmall),
                    Text(
                      debt.row.description?.isNotEmpty == true
                          ? debt.row.description!
                          : 'Depuis le ${DateFmt.dayMonth(debt.row.openedOn)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              if (debt.isSettled)
                FinBadge('Soldée', color: context.incomeColor, icon: Icons.check_rounded)
              else if (debt.isOverdue)
                FinBadge('En retard', color: context.expenseColor, icon: Icons.event_busy_rounded)
              else if (debt.daysLeft != null)
                FinBadge(
                  debt.daysLeft == 0 ? 'Aujourd’hui' : 'J-${debt.daysLeft}',
                  color: debt.daysLeft! <= 7 ? context.feeColor : context.c.secondary,
                ),
            ],
          ),
          const SizedBox(height: Gap.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MicroLabel(debt.isSettled ? 'Remboursé' : 'Reste'),
                    AmountText(
                      debt.isSettled ? debt.principal : debt.remaining,
                      hidden: hidden,
                      style: context.text.titleLarge,
                      color: color,
                    ),
                  ],
                ),
              ),
              Text(
                'sur ${hidden ? MoneyFormat.masked : MoneyFormat.amount(debt.principal)}',
                style: context.text.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: Gap.sm),
          ProgressTrack(value: debt.progress, color: color, height: 7),
        ],
      ),
    );
  }

  Future<void> _showDetail(BuildContext context, WidgetRef ref, DebtView d) =>
      showFinSheet<void>(
        context: context,
        title: d.person.fullName,
        subtitle: d.direction == DebtDirection.owedToMe
            ? 'Vous a emprunté ${MoneyFormat.amount(d.principal)}'
            : 'Vous lui devez ${MoneyFormat.amount(d.principal)}',
        builder: (ctx) => ListView(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xxxl),
          children: [
            if (!d.isSettled)
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _recordPayment(context, ref, d);
                },
                icon: const Icon(Icons.payments_rounded),
                label: Text(d.direction == DebtDirection.owedToMe
                    ? 'Enregistrer un remboursement reçu'
                    : 'Enregistrer un remboursement versé'),
              ),
            const SizedBox(height: Gap.lg),
            if (d.row.dueOn != null)
              _line(ctx, 'Échéance', DateFmt.full(d.row.dueOn!)),
            _line(ctx, 'Ouverte le', DateFmt.full(d.row.openedOn)),
            _line(ctx, 'Remboursé', MoneyFormat.amount(d.paid)),
            _line(ctx, 'Reste', MoneyFormat.amount(d.remaining)),
            const SizedBox(height: Gap.lg),
            MicroLabel('Remboursements (${d.payments.length})'),
            const SizedBox(height: Gap.sm),
            if (d.payments.isEmpty)
              Text('Aucun remboursement pour l’instant.',
                  style: ctx.text.bodySmall)
            else
              for (final p in d.payments)
                Padding(
                  padding: const EdgeInsets.only(bottom: Gap.sm),
                  child: FinCard(
                    padding: const EdgeInsets.all(Gap.md),
                    child: Row(
                      children: [
                        IconChip(Icons.check_rounded,
                            color: ctx.incomeColor, size: 34, iconSize: 16),
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(DateFmt.full(p.paidOn),
                                  style: ctx.text.titleSmall),
                              Text(
                                p.transactionId == null
                                    ? 'Sans mouvement de portefeuille'
                                    : 'Enregistré dans un portefeuille',
                                style: ctx.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        AmountText(Money(p.amountMinor, d.row.currencyCode),
                            style: ctx.text.labelLarge),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      );

  Widget _line(BuildContext context, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(child: Text(label, style: context.text.bodyMedium)),
            Text(value, style: context.text.labelLarge),
          ],
        ),
      );

  Future<void> _recordPayment(
    BuildContext context,
    WidgetRef ref,
    DebtView d,
  ) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: _PaymentForm(debt: d),
        ),
      );
}

class _PaymentForm extends ConsumerStatefulWidget {
  const _PaymentForm({required this.debt});
  final DebtView debt;

  @override
  ConsumerState<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends ConsumerState<_PaymentForm> {
  final _amount = TextEditingController();
  WalletView? _wallet;
  DateTime _date = DateTime.now();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _amount.text = widget.debt.remaining.asDouble
        .toStringAsFixed(widget.debt.remaining.currency.decimalDigits);
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.debt;
    final incoming = d.direction == DebtDirection.owedToMe;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Remboursement', style: context.text.titleLarge),
          Text(
            'Il reste ${MoneyFormat.amount(d.remaining)}.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: Gap.xl),
          AmountField(
            controller: _amount,
            currencyCode: d.row.currencyCode,
            label: 'Montant',
            accent: incoming ? context.incomeColor : context.expenseColor,
            autofocus: true,
          ),
          const SizedBox(height: Gap.xl),
          PickerRow(
            label: incoming ? 'Reçu sur (facultatif)' : 'Payé depuis (facultatif)',
            value: _wallet?.name,
            placeholder: 'Ne pas toucher aux portefeuilles',
            icon: Icons.wallet_outlined,
            onTap: () async {
              final w = await pickWallet(
                context,
                ref,
                onlyCurrency: d.row.currencyCode,
                selectedId: _wallet?.id,
              );
              if (w != null) setState(() => _wallet = w);
            },
          ),
          const SizedBox(height: Gap.md),
          PickerRow(
            label: 'Date',
            value: DateFmt.full(_date),
            icon: Icons.event_rounded,
            onTap: () async {
              final picked = await pickDateTime(context, initial: _date);
              if (picked != null) setState(() => _date = picked);
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: Gap.md),
            Text(_error!,
                style: context.text.bodySmall?.copyWith(color: context.c.error)),
          ],
          const SizedBox(height: Gap.xxl),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final amount = parseAmount(_amount.text, widget.debt.row.currencyCode);
    if (amount == null || !amount.isPositive) {
      setState(() => _error = 'Saisissez un montant.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(debtServiceProvider).recordPayment(
            debt: widget.debt,
            amount: amount,
            paidOn: _date,
            walletId: _wallet?.id,
          );
      if (mounted) Navigator.of(context).pop();
    } on LedgerException catch (e) {
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }
}

// ──────────────────────────────── Creation ──────────────────────────────────

Future<void> showDebtSheet(
  BuildContext context,
  WidgetRef ref, {
  DebtDirection direction = DebtDirection.owedToMe,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: _DebtForm(direction: direction),
      ),
    );

class _DebtForm extends ConsumerStatefulWidget {
  const _DebtForm({required this.direction});
  final DebtDirection direction;

  @override
  ConsumerState<_DebtForm> createState() => _DebtFormState();
}

class _DebtFormState extends ConsumerState<_DebtForm> {
  late DebtDirection _direction = widget.direction;
  final _amount = TextEditingController();
  final _description = TextEditingController();
  PersonRow? _person;
  WalletView? _wallet;
  late String _currency = ref.read(primaryCurrencyProvider);
  DateTime _opened = DateTime.now();
  DateTime? _due;
  bool _moveMoney = true;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lending = _direction == DebtDirection.owedToMe;
    final accent = lending ? context.incomeColor : context.expenseColor;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Nouvelle dette', style: context.text.titleLarge),
          const SizedBox(height: Gap.lg),
          SegmentedChoice<DebtDirection>(
            values: DebtDirection.values,
            selected: _direction,
            labelOf: (d) => d == DebtDirection.owedToMe ? 'J’ai prêté' : 'J’ai emprunté',
            iconOf: (d) => d == DebtDirection.owedToMe
                ? Icons.call_made_rounded
                : Icons.call_received_rounded,
            colorOf: (d) => d == DebtDirection.owedToMe
                ? context.incomeColor
                : context.expenseColor,
            onChanged: (d) => setState(() => _direction = d),
          ),
          const SizedBox(height: Gap.xl),
          PickerRow(
            label: lending ? 'À qui ?' : 'Auprès de qui ?',
            value: _person?.fullName,
            icon: Icons.person_outline_rounded,
            onTap: () async {
              final p = await pickPerson(
                context,
                ref,
                selectedId: _person?.id,
                onCreate: () async {
                  final created = await showPersonFormSheet(context, ref);
                  if (created != null) setState(() => _person = created);
                },
              );
              if (p != null) setState(() => _person = p);
            },
          ),
          const SizedBox(height: Gap.xl),
          AmountField(
            controller: _amount,
            currencyCode: _currency,
            label: 'Montant',
            accent: accent,
            onCurrencyTap: () async {
              final c = await pickCurrency(context, selectedCode: _currency);
              if (c != null) {
                setState(() {
                  _currency = c.code;
                  _wallet = null;
                  _amount.clear();
                });
              }
            },
          ),
          const SizedBox(height: Gap.xl),
          FinCard(
            padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.sm),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lending
                            ? 'L’argent est sorti d’un portefeuille'
                            : 'L’argent est entré dans un portefeuille',
                        style: context.text.titleSmall,
                      ),
                      Text(
                        'Le solde est ajusté, sans compter en dépense ni en revenu.',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _moveMoney,
                  onChanged: (v) => setState(() => _moveMoney = v),
                ),
              ],
            ),
          ),
          if (_moveMoney) ...[
            const SizedBox(height: Gap.md),
            PickerRow(
              label: lending ? 'Depuis' : 'Vers',
              value: _wallet?.name,
              icon: Icons.wallet_outlined,
              onTap: () async {
                final w = await pickWallet(context, ref,
                    onlyCurrency: _currency, selectedId: _wallet?.id);
                if (w != null) setState(() => _wallet = w);
              },
            ),
          ],
          const SizedBox(height: Gap.md),
          PickerRow(
            label: 'Échéance (facultatif)',
            value: _due == null ? null : DateFmt.full(_due!),
            placeholder: 'Sans échéance',
            icon: Icons.event_rounded,
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _due ?? DateTime.now().add(const Duration(days: 30)),
                firstDate: DateTime(2015),
                lastDate: DateTime.now().add(const Duration(days: 3650)),
              );
              if (d != null) setState(() => _due = d);
            },
          ),
          const SizedBox(height: Gap.md),
          PickerRow(
            label: 'Date',
            value: DateFmt.full(_opened),
            icon: Icons.today_rounded,
            onTap: () async {
              final d = await pickDateTime(context, initial: _opened);
              if (d != null) setState(() => _opened = d);
            },
          ),
          const SizedBox(height: Gap.md),
          FinTextField(
            controller: _description,
            label: 'Motif (facultatif)',
            icon: Icons.notes_rounded,
          ),
          if (_error != null) ...[
            const SizedBox(height: Gap.md),
            Text(_error!,
                style: context.text.bodySmall?.copyWith(color: context.c.error)),
          ],
          const SizedBox(height: Gap.xxl),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(backgroundColor: accent),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final amount = parseAmount(_amount.text, _currency);
    if (_person == null) {
      setState(() => _error = 'Choisissez la personne concernée.');
      return;
    }
    if (amount == null || !amount.isPositive) {
      setState(() => _error = 'Saisissez un montant.');
      return;
    }
    if (_moveMoney && _wallet == null) {
      setState(() => _error = 'Choisissez le portefeuille, ou désactivez le mouvement.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(debtServiceProvider).create(
            personId: _person!.id,
            personName: _person!.fullName,
            direction: _direction,
            amount: amount,
            openedOn: _opened,
            dueOn: _due,
            description: _description.text.trim().isEmpty
                ? null
                : _description.text.trim(),
            walletId: _moveMoney ? _wallet?.id : null,
          );
      if (mounted) Navigator.of(context).pop();
    } on LedgerException catch (e) {
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }
}
