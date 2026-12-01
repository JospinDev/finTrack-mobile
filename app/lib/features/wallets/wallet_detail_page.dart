import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
import '../../shared/widgets/transaction_tile.dart';
import '../../shared/widgets/wallet_card.dart';

/// Everything about one wallet (§3.5), plus the two operations that belong
/// here rather than in a global menu: recording a movement from this wallet,
/// and reconciling it against what the operator actually shows.
class WalletDetailPage extends ConsumerStatefulWidget {
  const WalletDetailPage({super.key, required this.walletId, this.heroTag});

  final String walletId;

  /// Matches the tag of the card that was tapped, so it flies into place.
  final String? heroTag;

  @override
  ConsumerState<WalletDetailPage> createState() => _WalletDetailPageState();
}

class _WalletDetailPageState extends ConsumerState<WalletDetailPage> {
  bool _revealIdentifier = false;

  @override
  Widget build(BuildContext context) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final wallet = ref.watch(walletProvider(widget.walletId)).value;
    final stats = ref.watch(walletStatsProvider(widget.walletId)).value;
    final txs =
        ref.watch(walletTransactionsProvider(widget.walletId)).value ??
        const <TxView>[];

    if (wallet == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.search_off_rounded,
          title: 'Portefeuille introuvable',
          message: 'Ce portefeuille a peut-être été supprimé.',
        ),
      );
    }

    final s = stats ?? WalletStats.empty(wallet.row.currencyCode);

    return Scaffold(
      appBar: AppBar(
        title: Text(wallet.name),
        actions: [
          VisibilityToggle(
            visible: !hidden,
            onToggle: () => ref.read(balanceVisibleProvider.notifier).toggle(),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => _onMenu(v, wallet),
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'edit',
                child: Row(
                  children: [
                    Icon(Icons.edit_outlined, size: 18),
                    SizedBox(width: Gap.md),
                    Text('Modifier'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'reconcile',
                child: Row(
                  children: [
                    Icon(Icons.rule_rounded, size: 18),
                    SizedBox(width: Gap.md),
                    Text('Rapprocher le solde'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'archive',
                child: Row(
                  children: [
                    Icon(
                      wallet.row.isArchived
                          ? Icons.unarchive_outlined
                          : Icons.archive_outlined,
                      size: 18,
                    ),
                    const SizedBox(width: Gap.md),
                    Text(wallet.row.isArchived ? 'Restaurer' : 'Archiver'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 110),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: WalletCard(
              wallet: wallet,
              hidden: hidden,
              heroTag: widget.heroTag,
              shine: false,
              revealIdentifier: _revealIdentifier,
              onToggleIdentifier: wallet.primaryIdentifier == null
                  ? null
                  : () =>
                        setState(() => _revealIdentifier = !_revealIdentifier),
            ),
          ),

          // ── Quick actions ────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, 0),
            child: Row(
              children: [
                Expanded(
                  child: _ActionButton(
                    icon: Icons.arrow_outward_rounded,
                    label: 'Dépense',
                    color: context.expenseColor,
                    onTap: () => context.push(
                      '/tx/new?type=${TxType.expense.name}&wallet=${wallet.id}',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: _ActionButton(
                    icon: Icons.south_west_rounded,
                    label: 'Revenu',
                    color: context.incomeColor,
                    onTap: () => context.push(
                      '/tx/new?type=${TxType.income.name}&wallet=${wallet.id}',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: _ActionButton(
                    icon: Icons.swap_horiz_rounded,
                    label: 'Transfert',
                    color: context.transferColor,
                    onTap: () => context.push(
                      '/tx/new?type=${TxType.transfer.name}&wallet=${wallet.id}',
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Breakdown ────────────────────────────────────────────────
          const SectionHeader(
            'Décomposition du solde',
            subtitle: 'Solde initial + crédits − débits',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FinCard(
              child: Column(
                children: [
                  _row(context, 'Solde initial', s.initial, hidden),
                  _divider(context),
                  _row(
                    context,
                    'Revenus encaissés',
                    s.income,
                    hidden,
                    color: context.incomeColor,
                    sign: '+',
                  ),
                  _row(
                    context,
                    'Transferts entrants',
                    s.transferIn,
                    hidden,
                    color: context.transferColor,
                    sign: '+',
                  ),
                  _divider(context),
                  _row(
                    context,
                    'Dépenses et retraits',
                    s.expense,
                    hidden,
                    color: context.expenseColor,
                    sign: '−',
                  ),
                  _row(
                    context,
                    'Transferts sortants',
                    s.transferOut,
                    hidden,
                    color: context.transferColor,
                    sign: '−',
                  ),
                  _row(
                    context,
                    'Frais payés',
                    s.fees,
                    hidden,
                    color: context.feeColor,
                    sign: '−',
                  ),
                  _divider(context),
                  Padding(
                    padding: const EdgeInsets.only(top: Gap.xs),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Solde actuel',
                            style: context.text.titleSmall,
                          ),
                        ),
                        AmountText(
                          s.current,
                          hidden: hidden,
                          style: context.text.titleLarge,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // A sentence quoting the exact fee total is itself an amount, so it
          // only appears once balances are revealed.
          if (s.fees.isPositive && !hidden)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, 0),
              child: FinCard(
                color: context.feeColor.withValues(
                  alpha: context.isDark ? 0.12 : 0.07,
                ),
                border: false,
                child: Row(
                  children: [
                    Icon(Icons.bolt_rounded, size: 18, color: context.feeColor),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Text(
                        'Les frais de ce portefeuille vous ont coûté '
                        '${MoneyFormat.amount(s.fees)} '
                        '${s.expense.isPositive ? '(${MoneyFormat.percent(s.fees.ratioTo(s.expense), digits: 1)} de vos dépenses)' : ''}.',
                        style: context.text.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ── Monthly fee ──────────────────────────────────────────────
          _MonthlyFeeCard(walletId: wallet.id, hidden: hidden),

          // ── Identity ─────────────────────────────────────────────────
          const SectionHeader('Informations'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: FinCard(
              child: Column(
                children: [
                  _info(
                    context,
                    'Propriétaire',
                    wallet.owner.fullName,
                    icon: Icons.person_outline_rounded,
                    onTap: () => context.push('/persons/${wallet.owner.id}'),
                  ),
                  _info(
                    context,
                    'Type',
                    wallet.type.label,
                    icon: Icons.category_outlined,
                  ),
                  if (wallet.row.providerName?.isNotEmpty == true)
                    _info(
                      context,
                      'Opérateur',
                      wallet.row.providerName!,
                      icon: Icons.business_outlined,
                    ),
                  _info(
                    context,
                    'Devise',
                    '${wallet.row.currencyCode} · ${wallet.balance.currency.name}',
                    icon: Icons.payments_outlined,
                  ),
                  for (final id in wallet.identifiers)
                    _info(
                      context,
                      IdentifierType.parse(id.identifierType).label,
                      _revealIdentifier
                          ? id.identifierValue
                          : WalletView.maskIdentifier(id.identifierValue),
                      icon: IdentifierType.parse(id.identifierType).icon,
                      trailing: IconButton(
                        onPressed: () => setState(
                          () => _revealIdentifier = !_revealIdentifier,
                        ),
                        icon: Icon(
                          _revealIdentifier
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          size: 18,
                        ),
                      ),
                    ),
                  if (wallet.holderName != null)
                    _info(
                      context,
                      'Nom sur le compte',
                      wallet.holderName!,
                      icon: Icons.person_pin_rounded,
                    ),
                  if (wallet.row.purpose?.isNotEmpty == true)
                    _info(
                      context,
                      'Objectif',
                      wallet.row.purpose!,
                      icon: Icons.flag_outlined,
                    ),
                  if (wallet.row.description?.isNotEmpty == true)
                    _info(
                      context,
                      'Description',
                      wallet.row.description!,
                      icon: Icons.notes_rounded,
                    ),
                  _info(
                    context,
                    'Opérations',
                    '${s.txCount}',
                    icon: Icons.receipt_long_outlined,
                    last: true,
                  ),
                ],
              ),
            ),
          ),

          // ── History ──────────────────────────────────────────────────
          SectionHeader(
            'Historique',
            subtitle: txs.isEmpty
                ? null
                : '${txs.length} opération${txs.length > 1 ? 's' : ''}',
            actionLabel: txs.isEmpty ? null : 'Filtrer',
            onAction: () {
              ref.read(txFilterProvider.notifier).setWallet(wallet.id);
              context.push('/history');
            },
          ),
          if (txs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: FinCard(
                child: Text(
                  'Aucune opération sur ce portefeuille pour le moment.',
                  style: context.text.bodyMedium,
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: Column(
                children: buildGroupedTransactions(
                  items: txs,
                  hidden: hidden,
                  walletContext: wallet.id,
                  onTap: (tx) => context.push('/tx/${tx.id}'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _divider(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Gap.sm),
    child: Divider(color: context.c.outlineVariant),
  );

  Widget _row(
    BuildContext context,
    String label,
    Money value,
    bool hidden, {
    Color? color,
    String? sign,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        if (sign != null) ...[
          SizedBox(
            width: 14,
            child: Text(
              sign,
              style: context.text.labelLarge?.copyWith(color: color),
            ),
          ),
        ],
        Expanded(child: Text(label, style: context.text.bodyMedium)),
        AmountText(
          value,
          hidden: hidden,
          withCode: false,
          style: context.text.labelLarge,
          color: color,
        ),
      ],
    ),
  );

  Widget _info(
    BuildContext context,
    String label,
    String value, {
    IconData? icon,
    VoidCallback? onTap,
    Widget? trailing,
    bool last = false,
  }) => Column(
    children: [
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Gap.sm),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: context.c.onSurfaceVariant),
                const SizedBox(width: Gap.md),
              ],
              Expanded(child: Text(label, style: context.text.bodyMedium)),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelLarge,
                ),
              ),
              ?trailing,
              if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: context.c.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
      if (!last) Divider(color: context.c.outlineVariant, height: 1),
    ],
  );

  Future<void> _onMenu(String value, WalletView wallet) async {
    switch (value) {
      case 'edit':
        context.push('/wallets/${wallet.id}/edit');
      case 'reconcile':
        await _reconcile(wallet);
      case 'archive':
        await _toggleArchive(wallet);
    }
  }

  /// BR-017: archiving keeps every operation on file. Nothing is deleted.
  Future<void> _toggleArchive(WalletView wallet) async {
    final archiving = !wallet.row.isArchived;
    if (archiving) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Archiver ce portefeuille ?'),
          content: const Text(
            'Il disparaîtra des listes et du patrimoine total, mais tout son '
            'historique est conservé et reste consultable.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Archiver'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    final db = ref.read(databaseProvider);
    await (db.update(db.wallets)..where((w) => w.id.equals(wallet.id))).write(
      WalletsCompanion(
        isArchived: Value(archiving),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await db.logAudit(
      entity: 'wallet',
      entityId: wallet.id,
      action: archiving ? 'archive' : 'restore',
    );
  }

  /// §11.6 — compare the computed balance with what EcoCash, Lumicash or the
  /// bank actually shows, and post the gap as a traceable correction rather
  /// than overwriting the balance.
  Future<void> _reconcile(WalletView wallet) async {
    // The sheet owns its controllers (see _ReconcileSheet): disposing them
    // here, right after the await, crashed when back was pressed mid-typing.
    final result = await showModalBottomSheet<({Money gap, String reason})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ReconcileSheet(wallet: wallet),
    );
    if (result == null || !mounted) return;

    try {
      await ref
          .read(ledgerProvider)
          .post(
            AdjustmentDraft(
              walletId: wallet.id,
              delta: result.gap,
              date: DateTime.now(),
              reason: result.reason,
              description: 'Rapprochement de ${wallet.name}',
            ),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Correction enregistrée.')));
    } on LedgerException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

class _ReconcileSheet extends StatefulWidget {
  const _ReconcileSheet({required this.wallet});
  final WalletView wallet;

  @override
  State<_ReconcileSheet> createState() => _ReconcileSheetState();
}

class _ReconcileSheetState extends State<_ReconcileSheet> {
  final _declared = TextEditingController();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _declared.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final declared =
        parseAmount(_declared.text, widget.wallet.row.currencyCode) ??
        Money.zero(widget.wallet.row.currencyCode);
    final gap = declared - widget.wallet.balance;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Rapprochement du solde', style: context.text.titleLarge),
              const SizedBox(height: 2),
              Text(
                'Saisissez le solde que ${widget.wallet.name} affiche réellement. '
                'L’écart sera enregistré comme une correction tracée.',
                style: context.text.bodySmall,
              ),
              const SizedBox(height: Gap.xl),
              FinCard(
                color: context.c.surfaceContainerHighest,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Solde calculé par FinTrack',
                        style: context.text.bodyMedium,
                      ),
                    ),
                    AmountText(
                      widget.wallet.balance,
                      style: context.text.titleSmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Gap.xl),
              AmountField(
                controller: _declared,
                currencyCode: widget.wallet.row.currencyCode,
                label: 'Solde réel affiché',
                autofocus: true,
                onChanged: (_) => setState(() {}),
              ),
              if (_declared.text.isNotEmpty) ...[
                const SizedBox(height: Gap.lg),
                FinCard(
                  color: gap.isZero
                      ? context.incomeColor.withValues(alpha: 0.1)
                      : context.feeColor.withValues(alpha: 0.1),
                  border: false,
                  child: Row(
                    children: [
                      Icon(
                        gap.isZero
                            ? Icons.check_circle_rounded
                            : Icons.warning_amber_rounded,
                        size: 18,
                        color: gap.isZero
                            ? context.incomeColor
                            : context.feeColor,
                      ),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Text(
                          gap.isZero
                              ? 'Les soldes concordent, aucune correction n’est nécessaire.'
                              : 'Écart de ${MoneyFormat.amount(gap, signed: true)} '
                                    'à enregistrer comme correction.',
                          style: context.text.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (!gap.isZero && _declared.text.isNotEmpty) ...[
                const SizedBox(height: Gap.lg),
                FinTextField(
                  controller: _reason,
                  label: 'Motif de la correction',
                  hint: 'Opération oubliée, frais non enregistrés…',
                  icon: Icons.help_outline_rounded,
                  onChanged: (_) => setState(() {}),
                ),
              ],
              const SizedBox(height: Gap.xxl),
              FilledButton(
                onPressed:
                    _declared.text.isEmpty ||
                        gap.isZero ||
                        _reason.text.trim().isEmpty
                    ? null
                    : () =>
                          Navigator.of(context)
                              .pop((gap: gap, reason: _reason.text.trim())),
                child: const Text('Enregistrer la correction'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FinCard(
    onTap: onTap,
    padding: const EdgeInsets.symmetric(vertical: Gap.md),
    child: Column(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(height: Gap.xs),
        Text(
          label,
          style: context.text.labelMedium,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
}

/// Shows the automatic monthly charge configured on this wallet, if any.
class _MonthlyFeeCard extends ConsumerWidget {
  const _MonthlyFeeCard({required this.walletId, required this.hidden});

  final String walletId;
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rule = ref.watch(walletFeeRuleProvider(walletId)).value;
    if (rule == null || !rule.isActive) return const SizedBox.shrink();

    final fee = Money(rule.amountMinor, rule.currencyCode);
    final day = rule.dayOfMonth ?? rule.nextRunOn.day;

    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, 0),
      child: FinCard(
        onTap: () => context.push('/wallets/$walletId/edit'),
        child: Row(
          children: [
            IconChip(
              Icons.event_repeat_rounded,
              color: context.feeColor,
              size: 44,
              iconSize: 20,
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Frais mensuels',
                          style: context.text.titleSmall,
                        ),
                      ),
                      const SizedBox(width: Gap.sm),
                      AmountText(
                        fee,
                        hidden: hidden,
                        semantic: AmountSemantic.fee,
                        style: context.text.labelLarge,
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Pr\u00E9lev\u00E9s le ${day == 1 ? '1er' : '$day'} de chaque mois '
                    '\u00B7 prochain : ${DateFmt.dayMonth(rule.nextRunOn)}'
                    '${rule.occurrences > 0 ? ' \u00B7 ${rule.occurrences} d\u00E9j\u00E0 enregistr\u00E9${rule.occurrences > 1 ? 's' : ''}' : ''}',
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: context.c.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
