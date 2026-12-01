import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import '../../shared/widgets/pickers.dart';
import '../../shared/widgets/surfaces.dart';
import '../budgets/budgets_page.dart' show showBudgetAlerts;

/// One screen records every kind of money movement.
///
/// The design decision that matters: the fee is a first-class field next to
/// the amount, and a live summary panel shows exactly what will leave the
/// wallet. That is the spec's worked example — withdraw 100 000, operator
/// takes 2 000, the wallet drops by 102 000 — made visible *before* the user
/// commits, so the number can never surprise them afterwards (§4.1, BR-007).
class TransactionFormPage extends ConsumerStatefulWidget {
  const TransactionFormPage({
    super.key,
    required this.initialType,
    this.presetWalletId,
  });

  final TxType initialType;
  final String? presetWalletId;

  @override
  ConsumerState<TransactionFormPage> createState() =>
      _TransactionFormPageState();
}

class _TransactionFormPageState extends ConsumerState<TransactionFormPage> {
  late TxType _type = widget.initialType;

  final _amount = TextEditingController();
  final _fee = TextEditingController();
  final _received = TextEditingController();
  final _rate = TextEditingController();
  final _description = TextEditingController();
  final _counterparty = TextEditingController();
  final _reason = TextEditingController();
  final _notes = TextEditingController();

  WalletView? _wallet;
  WalletView? _destination;
  CategoryRow? _category;
  DateTime _date = DateTime.now();

  bool _feeOpen = false;
  bool _detailsOpen = false;
  bool _submitting = false;

  /// Receipts picked before saving; copied into private storage once the
  /// operation exists.
  final List<XFile> _receipts = [];
  String? _amountError;
  String? _walletError;
  String? _destinationError;
  String? _formError;

  /// The type choices offered at the top. Deposit, refund and the external
  /// kinds live behind "Autre" so the common path stays three options wide.
  static const _primaryTypes = [
    TxType.expense,
    TxType.income,
    TxType.transfer,
  ];
  static const _otherTypes = [
    TxType.withdrawal,
    TxType.deposit,
    TxType.receive,
    TxType.refund,
    TxType.externalTransfer,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _primeWallet());
  }

  void _primeWallet() {
    final wallets = ref.read(walletsProvider).value ?? const <WalletView>[];
    if (wallets.isEmpty) return;
    setState(() {
      _wallet = widget.presetWalletId == null
          ? wallets.first
          : wallets.firstWhere(
              (w) => w.id == widget.presetWalletId,
              orElse: () => wallets.first,
            );
      if (_type == TxType.transfer && wallets.length > 1) {
        _destination = wallets.firstWhere(
          (w) => w.id != _wallet!.id,
          orElse: () => wallets.first,
        );
      }
    });
  }

  @override
  void dispose() {
    for (final c in [
      _amount,
      _fee,
      _received,
      _rate,
      _description,
      _counterparty,
      _reason,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ─────────────────────────────── Derived ────────────────────────────────

  String get _currency => _wallet?.row.currencyCode ?? 'BIF';

  Money get _amountValue =>
      parseAmount(_amount.text, _currency) ?? Money.zero(_currency);

  Money get _feeValue =>
      parseAmount(_fee.text, _currency) ?? Money.zero(_currency);

  bool get _isTransfer => _type == TxType.transfer;
  bool get _isOutflow => _type.isOutflow;

  bool get _crossCurrency =>
      _isTransfer &&
      _destination != null &&
      _wallet != null &&
      _destination!.row.currencyCode != _wallet!.row.currencyCode;

  Money get _receivedValue {
    if (!_isTransfer || _destination == null) return Money.zero(_currency);
    final code = _destination!.row.currencyCode;
    if (!_crossCurrency) return Money(_amountValue.minor, code);
    return parseAmount(_received.text, code) ?? Money.zero(code);
  }

  /// What actually leaves (or enters) the source wallet.
  Money get _walletImpact {
    if (_isOutflow || _isTransfer) return _amountValue + _feeValue;
    return _amountValue - _feeValue;
  }

  Color get _accent => switch (_type) {
        TxType.transfer => context.transferColor,
        _ when _type.isInflow => context.incomeColor,
        _ => context.expenseColor,
      };

  CategoryKind get _categoryKind =>
      _type.isInflow ? CategoryKind.income : CategoryKind.expense;

  @override
  Widget build(BuildContext context) {
    final wallets = ref.watch(walletsProvider).value ?? const <WalletView>[];
    final hidden = !ref.watch(balanceVisibleProvider);

    if (wallets.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Nouvelle opération')),
        body: EmptyState(
          icon: Icons.wallet_rounded,
          title: 'Aucun portefeuille',
          message:
              'Créez un portefeuille avant d’enregistrer une opération : '
              'toute somme doit provenir d’un endroit identifié.',
          actionLabel: 'Créer un portefeuille',
          onAction: () => Navigator.of(context).pop(),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_type.label),
        actions: [
          IconButton(
            tooltip: 'Autres types d’opération',
            onPressed: _pickOtherType,
            icon: const Icon(Icons.more_horiz_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                    Gap.xl, Gap.sm, Gap.xl, Gap.xxxl),
                children: [
                  if (_primaryTypes.contains(_type))
                    SegmentedChoice<TxType>(
                      values: _primaryTypes,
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
                      onChanged: _changeType,
                    )
                  else
                    FinCard(
                      onTap: _pickOtherType,
                      padding: const EdgeInsets.all(Gap.md),
                      child: Row(
                        children: [
                          IconChip(_type.icon, color: _accent),
                          const SizedBox(width: Gap.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_type.label,
                                    style: context.text.titleSmall),
                                Text(_typeHint(_type),
                                    style: context.text.bodySmall),
                              ],
                            ),
                          ),
                          const Icon(Icons.unfold_more_rounded, size: 18),
                        ],
                      ),
                    ),

                  const SizedBox(height: Gap.xxl),

                  AmountField(
                    controller: _amount,
                    currencyCode: _currency,
                    autofocus: true,
                    accent: _accent,
                    errorText: _amountError,
                    label: _isTransfer ? 'Montant à transférer' : 'Montant',
                    onChanged: (_) => setState(() => _amountError = null),
                  ),

                  const SizedBox(height: Gap.xl),

                  // ── Wallets ──────────────────────────────────────────
                  PickerRow(
                    label: _isTransfer
                        ? 'Depuis'
                        : _type.isInflow
                            ? 'Portefeuille bénéficiaire'
                            : 'Source de l’argent',
                    value: _wallet == null
                        ? null
                        : '${_wallet!.name} · ${_wallet!.owner.fullName}',
                    errorText: _walletError,
                    leading: _wallet == null
                        ? null
                        : Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              gradient: _wallet!.palette.gradient,
                              borderRadius: BorderRadius.circular(Radii.sm),
                            ),
                            child: Icon(_wallet!.icon,
                                color: Colors.white, size: 18),
                          ),
                    onTap: _chooseSource,
                  ),

                  if (_wallet != null)
                    Padding(
                      padding: const EdgeInsets.only(
                          left: Gap.lg, top: Gap.sm, bottom: Gap.xs),
                      child: Row(
                        children: [
                          Text('Solde disponible : ',
                              style: context.text.bodySmall),
                          Flexible(
                            child: AmountText(
                              _wallet!.balance,
                              hidden: hidden,
                              style: context.text.labelLarge,
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (_isTransfer) ...[
                    const SizedBox(height: Gap.md),
                    Center(
                      child: Icon(Icons.arrow_downward_rounded,
                          color: context.c.onSurfaceVariant, size: 20),
                    ),
                    const SizedBox(height: Gap.md),
                    PickerRow(
                      label: 'Vers',
                      value: _destination == null
                          ? null
                          : '${_destination!.name} · ${_destination!.owner.fullName}',
                      errorText: _destinationError,
                      leading: _destination == null
                          ? null
                          : Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                gradient: _destination!.palette.gradient,
                                borderRadius: BorderRadius.circular(Radii.sm),
                              ),
                              child: Icon(_destination!.icon,
                                  color: Colors.white, size: 18),
                            ),
                      onTap: _chooseDestination,
                    ),
                  ],

                  // ── Fee ──────────────────────────────────────────────
                  const SizedBox(height: Gap.lg),
                  _FeeSection(
                    open: _feeOpen,
                    controller: _fee,
                    currencyCode: _currency,
                    onToggle: (v) => setState(() {
                      _feeOpen = v;
                      if (!v) _fee.clear();
                    }),
                    onChanged: (_) => setState(() {}),
                  ),

                  // ── Cross-currency ───────────────────────────────────
                  if (_crossCurrency) ...[
                    const SizedBox(height: Gap.lg),
                    _CrossCurrencyBox(
                      from: _wallet!.row.currencyCode,
                      to: _destination!.row.currencyCode,
                      received: _received,
                      rate: _rate,
                      sent: _amountValue,
                      onChanged: () => setState(() {}),
                    ),
                  ],

                  // ── Category ─────────────────────────────────────────
                  if (!_isTransfer && _type != TxType.adjustment) ...[
                    const SizedBox(height: Gap.lg),
                    PickerRow(
                      label: 'Catégorie',
                      value: _category?.name,
                      icon: Icons.sell_rounded,
                      leading: _category == null
                          ? null
                          : IconChip(
                              iconByName(_category!.iconName,
                                  fallback: Icons.label_rounded),
                              color: colorFromHex(_category!.colorHex),
                              size: 36,
                              iconSize: 18,
                            ),
                      onTap: () async {
                        final c = await pickCategory(
                          context,
                          ref,
                          _categoryKind,
                          selectedId: _category?.id,
                        );
                        if (c != null) setState(() => _category = c);
                      },
                    ),
                  ],

                  const SizedBox(height: Gap.lg),
                  FinTextField(
                    controller: _description,
                    label: 'Description',
                    hint: _isTransfer
                        ? 'Motif du transfert'
                        : _type.isInflow
                            ? 'Origine de l’argent'
                            : 'Motif de la dépense',
                    icon: Icons.notes_rounded,
                  ),

                  const SizedBox(height: Gap.lg),
                  PickerRow(
                    label: 'Date et heure',
                    value: DateFmt.withTime(_date),
                    icon: Icons.event_rounded,
                    onTap: () async {
                      final d = await pickDateTime(context, initial: _date);
                      if (d != null) setState(() => _date = d);
                    },
                  ),

                  // ── Receipts ─────────────────────────────────────────
                  const SizedBox(height: Gap.lg),
                  _ReceiptsSection(
                    files: _receipts,
                    onAdd: _addReceipt,
                    onRemove: (f) => setState(() => _receipts.remove(f)),
                  ),

                  // ── Optional details ─────────────────────────────────
                  const SizedBox(height: Gap.lg),
                  _DetailsSection(
                    open: _detailsOpen,
                    onToggle: (v) => setState(() => _detailsOpen = v),
                    type: _type,
                    counterparty: _counterparty,
                    reason: _reason,
                    notes: _notes,
                  ),

                  if (_formError != null) ...[
                    const SizedBox(height: Gap.lg),
                    FinCard(
                      color: context.c.errorContainer,
                      border: false,
                      padding: const EdgeInsets.all(Gap.md),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline_rounded,
                              color: context.c.onErrorContainer, size: 20),
                          const SizedBox(width: Gap.md),
                          Expanded(
                            child: Text(
                              _formError!,
                              style: context.text.bodyMedium?.copyWith(
                                color: context.c.onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // ── Sticky summary + submit ──────────────────────────────────
            _SummaryBar(
              type: _type,
              amount: _amountValue,
              fee: _feeValue,
              impact: _walletImpact,
              received: _isTransfer ? _receivedValue : null,
              walletName: _wallet?.name,
              destinationName: _destination?.name,
              accent: _accent,
              submitting: _submitting,
              onSubmit: _submit,
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────── Interactions ─────────────────────────────

  void _changeType(TxType t) {
    setState(() {
      _type = t;
      _category = null;
      _formError = null;
      if (t == TxType.transfer) {
        final wallets = ref.read(walletsProvider).value ?? const [];
        _destination ??= wallets
            .where((w) => w.id != _wallet?.id)
            .cast<WalletView?>()
            .firstWhere((_) => true, orElse: () => null);
      }
    });
  }

  Future<void> _pickOtherType() async {
    final picked = await showFinSheet<TxType>(
      context: context,
      title: 'Type d’opération',
      subtitle: 'Chaque type a sa propre logique de solde.',
      builder: (ctx) => ListView(
        padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xxxl),
        children: [
          for (final t in [..._primaryTypes, ..._otherTypes])
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: FinCard(
                onTap: () => Navigator.of(ctx).pop(t),
                padding: const EdgeInsets.all(Gap.md),
                child: Row(
                  children: [
                    IconChip(
                      t.icon,
                      color: t == TxType.transfer
                          ? ctx.transferColor
                          : t.isInflow
                              ? ctx.incomeColor
                              : ctx.expenseColor,
                    ),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.label, style: ctx.text.titleSmall),
                          Text(_typeHint(t), style: ctx.text.bodySmall),
                        ],
                      ),
                    ),
                    if (t == _type)
                      Icon(Icons.check_circle_rounded,
                          size: 20, color: ctx.c.primary),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (picked != null) _changeType(picked);
  }

  Future<void> _chooseSource() async {
    final w = await pickWallet(
      context,
      ref,
      title: _isTransfer ? 'Portefeuille source' : 'Choisir un portefeuille',
      excludeId: _isTransfer ? _destination?.id : null,
      selectedId: _wallet?.id,
    );
    if (w != null) {
      setState(() {
        _wallet = w;
        _walletError = null;
        // Amount and fee are expressed in the wallet's currency, so a change
        // of wallet invalidates what was typed.
        _amount.clear();
        _fee.clear();
        _received.clear();
      });
    }
  }

  Future<void> _chooseDestination() async {
    final w = await pickWallet(
      context,
      ref,
      title: 'Portefeuille destinataire',
      excludeId: _wallet?.id,
      selectedId: _destination?.id,
    );
    if (w != null) {
      setState(() {
        _destination = w;
        _destinationError = null;
        _received.clear();
      });
    }
  }

  Future<void> _submit() async {
    setState(() {
      _amountError = null;
      _walletError = null;
      _destinationError = null;
      _formError = null;
    });

    if (_wallet == null) {
      setState(() => _walletError = 'Choisissez un portefeuille.');
      return;
    }
    if (!_amountValue.isPositive) {
      setState(() => _amountError = 'Saisissez un montant supérieur à zéro.');
      return;
    }
    if (_isTransfer && _destination == null) {
      setState(() => _destinationError = 'Choisissez la destination.');
      return;
    }

    setState(() => _submitting = true);
    final ledger = ref.read(ledgerProvider);

    try {
      final common = (
        date: _date,
        description: _description.text.trim().isEmpty
            ? null
            : _description.text.trim(),
        categoryId: _category?.id,
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        counterparty: _counterparty.text.trim().isEmpty
            ? null
            : _counterparty.text.trim(),
        reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
      );

      final PostedTx posted;
      if (_isTransfer) {
        posted = await ledger.post(
          TransferDraft(
            fromWalletId: _wallet!.id,
            toWalletId: _destination!.id,
            amountSent: _amountValue,
            amountReceived: _receivedValue,
            fee: _feeValue,
            exchangeRate: _crossCurrency
                ? double.tryParse(_rate.text.replaceAll(',', '.'))
                : null,
            date: common.date,
            description: common.description,
            notes: common.notes,
            counterparty: common.counterparty,
            reason: common.reason,
          ),
        );
      } else if (_type.isInflow) {
        posted = await ledger.post(
          InflowDraft(
            walletId: _wallet!.id,
            amount: _amountValue,
            fee: _feeValue,
            type: _type,
            date: common.date,
            description: common.description,
            categoryId: common.categoryId,
            notes: common.notes,
            counterparty: common.counterparty,
            reason: common.reason,
          ),
        );
      } else {
        posted = await ledger.post(
          OutflowDraft(
            walletId: _wallet!.id,
            amount: _amountValue,
            fee: _feeValue,
            type: _type,
            date: common.date,
            description: common.description,
            categoryId: common.categoryId,
            notes: common.notes,
            counterparty: common.counterparty,
            reason: common.reason,
          ),
        );
      }

      final db = ref.read(databaseProvider);
      if (_receipts.isNotEmpty) {
        await AttachmentStore(db).attach(posted.id, _receipts);
      }

      // An outflow may have pushed a budget over 70 / 90 / 100 %. Warn now,
      // while the user still has the context of what they just spent.
      if (_isOutflow || _type == TxType.transfer) {
        final alerts = await ref.read(budgetServiceProvider).evaluateAlerts();
        if (alerts.isNotEmpty && mounted) {
          await showBudgetAlerts(context, alerts);
        }
      }

      if (!mounted) return;
      // Captured before popping: this page's context is about to go away.
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text('${_type.label} enregistr\u00E9e \u00B7 ${posted.reference}'
              '${_receipts.isEmpty ? '' : ' \u00B7 ${_receipts.length} justificatif${_receipts.length > 1 ? 's' : ''}'}'),
          duration: const Duration(seconds: 3),
        ),
      );
    } on LedgerException catch (e) {
      setState(() {
        _submitting = false;
        _formError = e.message;
      });
    } catch (e) {
      setState(() {
        _submitting = false;
        _formError = 'Enregistrement impossible : $e';
      });
    }
  }

  Future<void> _addReceipt() async {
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
    final file =
        await AttachmentStore(ref.read(databaseProvider)).pick(source);
    if (file != null && mounted) setState(() => _receipts.add(file));
  }

  static String _typeHint(TxType t) => switch (t) {
        TxType.expense => 'Argent utilisé depuis un portefeuille',
        TxType.income => 'Argent ajouté à un portefeuille',
        TxType.transfer => 'Entre deux de mes portefeuilles',
        TxType.withdrawal => 'Retrait en espèces, frais inclus',
        TxType.deposit => 'Dépôt sur un compte',
        TxType.receive => 'Argent reçu d’une autre personne',
        TxType.refund => 'Remboursement reçu',
        TxType.externalTransfer => 'Envoi vers un compte externe',
        TxType.adjustment => 'Correction de solde tracée',
        TxType.reversal => 'Contre-passation d’une opération',
        TxType.fee => 'Frais sans montant principal',
        TxType.debtOut => 'Prêt accordé ou dette remboursée',
        TxType.debtIn => 'Emprunt ou remboursement reçu',
      };
}

// ────────────────────────────── Sub-sections ────────────────────────────────

class _FeeSection extends StatelessWidget {
  const _FeeSection({
    required this.open,
    required this.controller,
    required this.currencyCode,
    required this.onToggle,
    required this.onChanged,
  });

  final bool open;
  final TextEditingController controller;
  final String currencyCode;
  final ValueChanged<bool> onToggle;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => FinCard(
        padding: const EdgeInsets.all(Gap.md),
        color: open
            ? context.feeColor.withValues(alpha: context.isDark ? 0.1 : 0.06)
            : null,
        child: Column(
          children: [
            Row(
              children: [
                IconChip(Icons.bolt_rounded, color: context.feeColor, size: 38,
                    iconSize: 18),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Frais prélevés',
                          style: context.text.titleSmall),
                      Text(
                        'Comptés à part du montant principal',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                Switch(value: open, onChanged: onToggle),
              ],
            ),
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 220),
              crossFadeState: open
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              firstChild: const SizedBox(width: double.infinity),
              secondChild: Padding(
                padding: const EdgeInsets.only(top: Gap.md),
                child: AmountField(
                  controller: controller,
                  currencyCode: currencyCode,
                  label: 'Montant des frais',
                  accent: context.feeColor,
                  onChanged: onChanged,
                ),
              ),
            ),
          ],
        ),
      );
}

class _CrossCurrencyBox extends StatelessWidget {
  const _CrossCurrencyBox({
    required this.from,
    required this.to,
    required this.received,
    required this.rate,
    required this.sent,
    required this.onChanged,
  });

  final String from;
  final String to;
  final TextEditingController received;
  final TextEditingController rate;
  final Money sent;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => FinCard(
        color: context.c.secondaryContainer.withValues(alpha: 0.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.currency_exchange_rounded,
                    size: 18, color: context.c.secondary),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Text(
                    'Transfert $from → $to',
                    style: context.text.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.xs),
            Text(
              'Un transfert entre deux devises exige un taux. Le taux et sa '
              'date sont enregistrés avec l’opération.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: Gap.lg),
            AmountField(
              controller: received,
              currencyCode: to,
              label: 'Montant reçu en $to',
              onChanged: (_) => onChanged(),
            ),
            const SizedBox(height: Gap.lg),
            FinTextField(
              controller: rate,
              label: 'Taux appliqué (1 $from = ? $to)',
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              icon: Icons.swap_vert_rounded,
              onChanged: (_) => onChanged(),
            ),
          ],
        ),
      );
}

class _DetailsSection extends StatelessWidget {
  const _DetailsSection({
    required this.open,
    required this.onToggle,
    required this.type,
    required this.counterparty,
    required this.reason,
    required this.notes,
  });

  final bool open;
  final ValueChanged<bool> onToggle;
  final TxType type;
  final TextEditingController counterparty;
  final TextEditingController reason;
  final TextEditingController notes;

  @override
  Widget build(BuildContext context) => FinCard(
        padding: const EdgeInsets.all(Gap.md),
        child: Column(
          children: [
            InkWell(
              onTap: () => onToggle(!open),
              borderRadius: BorderRadius.circular(Radii.sm),
              child: Row(
                children: [
                  IconChip(Icons.tune_rounded, size: 38, iconSize: 18),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Détails complémentaires',
                            style: context.text.titleSmall),
                        Text(
                          'Opérateur, motif, notes',
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(Icons.expand_more_rounded),
                  ),
                ],
              ),
            ),
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 220),
              crossFadeState:
                  open ? CrossFadeState.showSecond : CrossFadeState.showFirst,
              firstChild: const SizedBox(width: double.infinity),
              secondChild: Padding(
                padding: const EdgeInsets.only(top: Gap.lg),
                child: Column(
                  children: [
                    FinTextField(
                      controller: counterparty,
                      label: type.isInflow
                          ? 'Reçu de'
                          : 'Opérateur, agent ou commerçant',
                      icon: Icons.storefront_rounded,
                    ),
                    const SizedBox(height: Gap.md),
                    FinTextField(
                      controller: reason,
                      label: type == TxType.withdrawal
                          ? 'Pourquoi ce retrait ?'
                          : 'Motif',
                      icon: Icons.help_outline_rounded,
                    ),
                    const SizedBox(height: Gap.md),
                    FinTextField(
                      controller: notes,
                      label: 'Notes',
                      maxLines: 3,
                      icon: Icons.sticky_note_2_outlined,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}

/// The live calculation panel. This is the screen's most important piece of
/// communication: it states what will happen to the balance, before it does.
class _SummaryBar extends StatelessWidget {
  const _SummaryBar({
    required this.type,
    required this.amount,
    required this.fee,
    required this.impact,
    required this.received,
    required this.walletName,
    required this.destinationName,
    required this.accent,
    required this.submitting,
    required this.onSubmit,
  });

  final TxType type;
  final Money amount;
  final Money fee;
  final Money impact;
  final Money? received;
  final String? walletName;
  final String? destinationName;
  final Color accent;
  final bool submitting;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final hasFee = fee.isPositive;
    final isTransfer = type == TxType.transfer;
    final isOutflow = type.isOutflow || isTransfer;

    return Container(
      decoration: BoxDecoration(
        color: context.c.surface,
        border: Border(top: BorderSide(color: context.c.outlineVariant)),
      ),
      padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasFee || isTransfer) ...[
            _line(
              context,
              isTransfer ? 'Montant transféré' : 'Montant',
              amount,
            ),
            if (hasFee)
              _line(context, 'Frais', fee, color: context.feeColor),
            if (isTransfer && received != null)
              _line(
                context,
                'Crédit${destinationName == null ? '' : ' sur $destinationName'}',
                received!,
                color: context.incomeColor,
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Gap.sm),
              child: Divider(color: context.c.outlineVariant),
            ),
          ],
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isOutflow
                          ? 'Débit total${walletName == null ? '' : ' · $walletName'}'
                          : 'Crédit net${walletName == null ? '' : ' · $walletName'}',
                      style: context.text.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    AmountText(
                      impact,
                      style: context.text.headlineSmall,
                      color: isOutflow ? context.expenseColor : context.incomeColor,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Gap.lg),
              SizedBox(
                width: 150,
                child: FilledButton(
                  onPressed: submitting ? null : onSubmit,
                  style: FilledButton.styleFrom(backgroundColor: accent),
                  child: submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Enregistrer'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _line(BuildContext context, String label, Money value, {Color? color}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  style: context.text.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
            AmountText(value, style: context.text.labelLarge, color: color),
          ],
        ),
      );
}


/// Receipt thumbnails with an add tile. The proof sits right next to the
/// amount it justifies.
class _ReceiptsSection extends StatelessWidget {
  const _ReceiptsSection({
    required this.files,
    required this.onAdd,
    required this.onRemove,
  });

  final List<XFile> files;
  final VoidCallback onAdd;
  final ValueChanged<XFile> onRemove;

  @override
  Widget build(BuildContext context) => FinCard(
        padding: const EdgeInsets.all(Gap.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconChip(Icons.receipt_long_rounded, size: 38, iconSize: 18),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Justificatifs', style: context.text.titleSmall),
                      Text(
                        files.isEmpty
                            ? 'Re\u00E7u, facture ou capture du SMS'
                            : '${files.length} photo${files.length > 1 ? 's' : ''}',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (files.isEmpty)
                  IconButton.filledTonal(
                    onPressed: onAdd,
                    icon: const Icon(Icons.add_a_photo_rounded, size: 20),
                  ),
              ],
            ),
            if (files.isNotEmpty) ...[
              const SizedBox(height: Gap.md),
              SizedBox(
                height: 76,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final f in files)
                      Padding(
                        padding: const EdgeInsets.only(right: Gap.sm),
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(Radii.md),
                              child: Image.file(
                                File(f.path),
                                width: 76,
                                height: 76,
                                fit: BoxFit.cover,
                                cacheWidth: 200,
                              ),
                            ),
                            Positioned(
                              top: 2,
                              right: 2,
                              child: GestureDetector(
                                onTap: () => onRemove(f),
                                child: const CircleAvatar(
                                  radius: 11,
                                  backgroundColor: Colors.black54,
                                  child: Icon(Icons.close_rounded,
                                      size: 14, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    InkWell(
                      onTap: onAdd,
                      borderRadius: BorderRadius.circular(Radii.md),
                      child: Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          border: Border.all(color: context.c.outline),
                          borderRadius: BorderRadius.circular(Radii.md),
                        ),
                        child: Icon(Icons.add_rounded,
                            color: context.c.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
}
