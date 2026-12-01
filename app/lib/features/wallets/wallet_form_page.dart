import 'package:drift/drift.dart' show BooleanExpressionOperators, Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/ledger/views.dart';
import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/feature_providers.dart';
import '../../core/recurring/recurring_engine.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ids.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/pickers.dart';
import '../../shared/widgets/surfaces.dart';
import '../persons/person_form_sheet.dart';

/// Create or edit a wallet (§3.1, §3.4).
///
/// The initial balance is write-once on purpose: once operations exist, the
/// opening figure is the anchor every later balance is derived from, so
/// changing it silently would rewrite history. Editing it afterwards is
/// offered only through a traceable reconciliation on the detail screen.
class WalletFormPage extends ConsumerStatefulWidget {
  const WalletFormPage({super.key, this.walletId});

  final String? walletId;

  @override
  ConsumerState<WalletFormPage> createState() => _WalletFormPageState();
}

class _WalletFormPageState extends ConsumerState<WalletFormPage> {
  final _name = TextEditingController();
  final _provider = TextEditingController();
  final _initial = TextEditingController();
  final _purpose = TextEditingController();
  final _description = TextEditingController();
  final _identifier = TextEditingController();
  final _holder = TextEditingController();

  PersonRow? _owner;
  WalletType _type = WalletType.mobileMoney;
  String _currency = 'BIF';
  String _paletteId = FinColors.walletPalettes.first.id;
  String? _iconName;
  IdentifierType _identifierType = IdentifierType.phone;
  bool _excludeFromTotal = false;

  // Monthly account fee (bank-like wallets).
  final _feeAmount = TextEditingController();
  bool _feeOn = false;
  int _feeDay = 1;

  bool _loaded = false;
  bool _saving = false;
  String? _nameError;
  String? _ownerError;
  String? _error;

  bool get _isEdit => widget.walletId != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final people = ref.read(personsProvider).value ?? const <PersonRow>[];
    final defaultOwner = people.where((p) => p.isSelf).firstOrNull ??
        people.firstOrNull;

    if (!_isEdit) {
      setState(() {
        _owner = defaultOwner;
        _currency = ref.read(primaryCurrencyProvider);
        _loaded = true;
      });
      return;
    }

    final wallet = await ref
        .read(queriesProvider)
        .watchWallet(widget.walletId!)
        .first;
    if (wallet == null || !mounted) {
      setState(() => _loaded = true);
      return;
    }

    final feeRule =
        await ref.read(recurringEngineProvider).walletFeeRule(wallet.id);

    final id = wallet.primaryIdentifier;
    setState(() {
      if (feeRule != null && feeRule.isActive) {
        _feeOn = true;
        _feeDay = feeRule.dayOfMonth ?? 1;
        _feeAmount.text = Money(feeRule.amountMinor, feeRule.currencyCode)
            .asDouble
            .toStringAsFixed(
                Money(0, feeRule.currencyCode).currency.decimalDigits);
      }
      _name.text = wallet.name;
      _provider.text = wallet.row.providerName ?? '';
      _purpose.text = wallet.row.purpose ?? '';
      _description.text = wallet.row.description ?? '';
      _initial.text = Money(wallet.row.initialBalanceMinor,
              wallet.row.currencyCode)
          .asDouble
          .toStringAsFixed(0);
      _owner = wallet.owner;
      _type = wallet.type;
      _currency = wallet.row.currencyCode;
      _paletteId = wallet.row.paletteId;
      _iconName = wallet.row.iconName;
      _excludeFromTotal = wallet.row.excludeFromTotal;
      if (id != null) {
        _identifier.text = id.identifierValue;
        _holder.text = id.accountHolderName ?? '';
        _identifierType = IdentifierType.parse(id.identifierType);
      }
      _loaded = true;
    });
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _provider,
      _initial,
      _purpose,
      _description,
      _identifier,
      _holder,
      _feeAmount,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final palette = FinColors.paletteById(_paletteId);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Modifier le portefeuille' : 'Nouveau portefeuille'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Gap.xxxl),
        children: [
          // ── Live preview ─────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: GradientPanel(
              gradient: palette.gradient,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _name.text.isEmpty
                              ? 'Nom du portefeuille'
                              : _name.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleMedium?.copyWith(
                            color: Colors.white.withValues(
                                alpha: _name.text.isEmpty ? 0.5 : 1),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(Gap.sm),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(Radii.md),
                        ),
                        child: Icon(
                          iconByName(_iconName, fallback: _type.icon),
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.lg),
                  Text(
                    _previewBalance(),
                    style: context.text.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: Gap.md),
                  Divider(color: Colors.white.withValues(alpha: 0.22)),
                  const SizedBox(height: Gap.sm),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            MicroLabel('Titulaire',
                                color: Colors.white.withValues(alpha: 0.66)),
                            Text(
                              _holder.text.isNotEmpty
                                  ? _holder.text
                                  : _owner?.fullName ?? '—',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleSmall
                                  ?.copyWith(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            MicroLabel(_identifierType.label,
                                color: Colors.white.withValues(alpha: 0.66)),
                            Text(
                              _identifier.text.isEmpty
                                  ? '—'
                                  : WalletView.maskIdentifier(
                                      _identifier.text),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleSmall
                                  ?.copyWith(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SectionHeader('Identification'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: Column(
              children: [
                FinTextField(
                  controller: _name,
                  label: 'Nom du portefeuille',
                  hint: 'Mon EcoCash, Lumicash famille…',
                  icon: Icons.badge_outlined,
                  errorText: _nameError,
                  onChanged: (_) => setState(() => _nameError = null),
                ),
                const SizedBox(height: Gap.md),
                PickerRow(
                  label: 'Propriétaire',
                  value: _owner?.fullName,
                  icon: Icons.person_outline_rounded,
                  errorText: _ownerError,
                  onTap: () async {
                    final p = await pickPerson(
                      context,
                      ref,
                      selectedId: _owner?.id,
                      onCreate: () async {
                        final created = await showPersonFormSheet(context, ref);
                        if (created != null) {
                          setState(() {
                            _owner = created;
                            _ownerError = null;
                          });
                        }
                      },
                    );
                    if (p != null) {
                      setState(() {
                        _owner = p;
                        _ownerError = null;
                      });
                    }
                  },
                ),
                const SizedBox(height: Gap.md),
                PickerRow(
                  label: 'Type',
                  value: _type.label,
                  icon: Icons.category_outlined,
                  onTap: () async {
                    final t = await pickWalletType(context, selected: _type);
                    if (t != null) setState(() => _type = t);
                  },
                ),
                const SizedBox(height: Gap.md),
                FinTextField(
                  controller: _provider,
                  label: 'Opérateur ou banque (facultatif)',
                  hint: 'Lumicash, EcoCash, BANCOBU…',
                  icon: Icons.business_outlined,
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),

          const SectionHeader(
            'Argent',
            subtitle: 'La devise et le solde initial ancrent tous les calculs.',
          ),
          Padding
          (
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: Column(
              children: [
                PickerRow(
                  label: 'Devise de référence',
                  value: _currency,
                  icon: Icons.payments_outlined,
                  onTap: _isEdit
                      ? () => _warn(
                            'La devise d’un portefeuille ne peut pas changer : '
                            'ses opérations sont déjà enregistrées dans $_currency.',
                          )
                      : () async {
                          final c = await pickCurrency(context,
                              selectedCode: _currency);
                          if (c != null) {
                            setState(() {
                              _currency = c.code;
                              _initial.clear();
                            });
                          }
                        },
                ),
                const SizedBox(height: Gap.lg),
                if (_isEdit)
                  FinCard(
                    color: context.c.surfaceContainerHighest,
                    child: Row(
                      children: [
                        Icon(Icons.lock_outline_rounded,
                            size: 18, color: context.c.onSurfaceVariant),
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: Text(
                            'Le solde initial n’est plus modifiable. Pour aligner '
                            'ce portefeuille sur le solde réel, utilisez le '
                            'rapprochement depuis sa fiche : l’écart est alors '
                            'enregistré comme une correction tracée.',
                            style: context.text.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  AmountField(
                    controller: _initial,
                    currencyCode: _currency,
                    label: 'Solde initial',
                    onChanged: (_) => setState(() {}),
                  ),
              ],
            ),
          ),

          if (_feeApplies || _feeOn) ...[
            const SectionHeader(
              'Frais mensuels',
              subtitle:
                  'Tenue de compte pr\u00E9lev\u00E9e automatiquement par la banque.',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: _MonthlyFeeSection(
                enabled: _feeOn,
                amount: _feeAmount,
                currencyCode: _currency,
                day: _feeDay,
                onToggle: (v) => setState(() => _feeOn = v),
                onDay: (d) => setState(() => _feeDay = d),
                onChanged: () => setState(() {}),
              ),
            ),
          ],

          const SectionHeader(
            'Numéro associé',
            subtitle: 'Pour reconnaître le compte parmi plusieurs similaires.',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: Column(
              children: [
                SegmentedChoice<IdentifierType>(
                  values: const [
                    IdentifierType.phone,
                    IdentifierType.bankAccount,
                    IdentifierType.cardNumber,
                  ],
                  selected: _identifierType,
                  labelOf: (t) => switch (t) {
                    IdentifierType.phone => 'Téléphone',
                    IdentifierType.bankAccount => 'Compte',
                    _ => 'Carte',
                  },
                  iconOf: (t) => t.icon,
                  onChanged: (t) => setState(() => _identifierType = t),
                ),
                const SizedBox(height: Gap.md),
                FinTextField(
                  controller: _identifier,
                  label: '${_identifierType.label} (facultatif)',
                  hint: _identifierType == IdentifierType.phone
                      ? '+257 79 00 00 00'
                      : null,
                  icon: _identifierType.icon,
                  keyboardType: TextInputType.phone,
                  textCapitalization: TextCapitalization.none,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: Gap.md),
                FinTextField(
                  controller: _holder,
                  label: 'Nom inscrit sur le compte (facultatif)',
                  icon: Icons.person_pin_rounded,
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),

          const SectionHeader('Apparence'),
          PaletteSelector(
            selectedId: _paletteId,
            onSelect: (id) => setState(() => _paletteId = id),
            palettes: [
              for (final p in FinColors.walletPalettes)
                (id: p.id, gradient: p.gradient, label: p.label),
            ],
          ),
          const SizedBox(height: Gap.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: PickerRow(
              label: 'Icône',
              value: _iconName ?? 'Par défaut (${_type.label})',
              leading: IconChip(iconByName(_iconName, fallback: _type.icon),
                  size: 36, iconSize: 18),
              onTap: () async {
                final picked = await pickIcon(context, selectedName: _iconName);
                if (picked != null) {
                  final name = iconRegistry.entries
                      .firstWhere((e) => e.value == picked)
                      .key;
                  setState(() => _iconName = name);
                }
              },
            ),
          ),

          const SectionHeader('Précisions'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: Column(
              children: [
                FinTextField(
                  controller: _purpose,
                  label: 'Objectif du portefeuille (facultatif)',
                  hint: 'Épargne, dépenses, salaire…',
                  icon: Icons.flag_outlined,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: Gap.md),
                FinTextField(
                  controller: _description,
                  label: 'Description (facultatif)',
                  maxLines: 3,
                  icon: Icons.notes_rounded,
                ),
                const SizedBox(height: Gap.md),
                FinCard(
                  padding: const EdgeInsets.symmetric(
                      horizontal: Gap.lg, vertical: Gap.sm),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Exclure du patrimoine total',
                                style: context.text.titleSmall),
                            Text(
                              'Le portefeuille reste suivi, mais son solde '
                              'n’entre pas dans le total du tableau de bord.',
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _excludeFromTotal,
                        onChanged: (v) => setState(() => _excludeFromTotal = v),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, 0),
              child: FinCard(
                color: context.c.errorContainer,
                border: false,
                child: Text(
                  _error!,
                  style: context.text.bodyMedium
                      ?.copyWith(color: context.c.onErrorContainer),
                ),
              ),
            ),

          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xxl, Gap.xl, 0),
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.2, color: Colors.white),
                    )
                  : Text(_isEdit ? 'Enregistrer les modifications' : 'Créer le portefeuille'),
            ),
          ),
        ],
      ),
    );
  }

  String _previewBalance() {
    final m = parseAmount(_initial.text, _currency) ?? Money.zero(_currency);
    return m.isZero && _initial.text.isEmpty
        ? '0 $_currency'
        : '${_initial.text.isEmpty ? '0' : _initial.text} $_currency';
  }

  void _warn(String message) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );

  Future<void> _save() async {
    setState(() {
      _nameError = null;
      _ownerError = null;
      _error = null;
    });

    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = 'Donnez un nom à ce portefeuille.');
      return;
    }
    if (_owner == null) {
      // BR-001.
      setState(() => _ownerError = 'Chaque portefeuille appartient à une personne.');
      return;
    }

    if (_feeOn) {
      final fee = parseAmount(_feeAmount.text, _currency);
      if (fee == null || !fee.isPositive) {
        setState(() => _error =
            'Indiquez le montant des frais mensuels, ou d\u00E9sactivez-les.');
        return;
      }
    }

    setState(() => _saving = true);
    final db = ref.read(databaseProvider);

    try {
      final initial =
          parseAmount(_initial.text, _currency) ?? Money.zero(_currency);

      if (_isEdit) {
        await db.transaction(() async {
          await (db.update(db.wallets)
                ..where((w) => w.id.equals(widget.walletId!)))
              .write(
            WalletsCompanion(
              name: Value(_name.text.trim()),
              personId: Value(_owner!.id),
              walletType: Value(_type.name),
              providerName: Value(_nullable(_provider.text)),
              paletteId: Value(_paletteId),
              iconName: Value(_iconName),
              purpose: Value(_nullable(_purpose.text)),
              description: Value(_nullable(_description.text)),
              excludeFromTotal: Value(_excludeFromTotal),
              updatedAt: Value(DateTime.now()),
            ),
          );
          await _saveIdentifier(db, widget.walletId!);
          await _saveMonthlyFee(db, widget.walletId!);
          await db.logAudit(
            entity: 'wallet',
            entityId: widget.walletId!,
            action: 'edit',
            newValue: _name.text.trim(),
          );
        });
      } else {
        final id = Ids.newId();
        final count = (ref.read(allWalletsProvider).value ?? const []).length;
        await db.transaction(() async {
          await db.into(db.wallets).insert(
                WalletsCompanion.insert(
                  id: id,
                  personId: _owner!.id,
                  name: _name.text.trim(),
                  walletType: _type.name,
                  currencyCode: _currency,
                  providerName: Value(_nullable(_provider.text)),
                  initialBalanceMinor: Value(initial.minor),
                  // The cache starts equal to the opening balance; every later
                  // value is recomputed from the entries.
                  cachedBalanceMinor: Value(initial.minor),
                  paletteId: Value(_paletteId),
                  iconName: Value(_iconName),
                  purpose: Value(_nullable(_purpose.text)),
                  description: Value(_nullable(_description.text)),
                  excludeFromTotal: Value(_excludeFromTotal),
                  sortOrder: Value(count),
                ),
              );
          await _saveIdentifier(db, id);
          await _saveMonthlyFee(db, id);
          await db.logAudit(
            entity: 'wallet',
            entityId: id,
            action: 'create',
            newValue: '${_name.text.trim()} / ${initial.minor} $_currency',
          );
        });
      }

      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      setState(() {
        _saving = false;
        _error = 'Enregistrement impossible : $e';
      });
    }
  }

  /// Bank, card and savings accounts are the ones banks charge a monthly
  /// maintenance fee on; the section stays out of the way for the others.
  bool get _feeApplies =>
      _type == WalletType.bank ||
      _type == WalletType.card ||
      _type == WalletType.savings;

  /// Saved inside the wallet's own transaction: either both are recorded or
  /// neither is.
  Future<void> _saveMonthlyFee(AppDatabase db, String walletId) async {
    final amount = _feeOn ? parseAmount(_feeAmount.text, _currency) : null;
    final feeCategory = await (db.select(db.categories)
          ..where((c) =>
              c.name.equals('Frais bancaires') &
              c.kind.equals(CategoryKind.expense.name))
          ..limit(1))
        .getSingleOrNull();
    await RecurringEngine(db).setWalletFee(
      walletId: walletId,
      walletName: _name.text.trim(),
      currencyCode: _currency,
      amount: amount,
      dayOfMonth: _feeDay,
      categoryId: feeCategory?.id,
    );
  }

  Future<void> _saveIdentifier(AppDatabase db, String walletId) async {
    final value = _identifier.text.trim();
    await (db.delete(db.walletIdentifiers)
          ..where((i) => i.walletId.equals(walletId)))
        .go();
    if (value.isEmpty && _holder.text.trim().isEmpty) return;
    await db.into(db.walletIdentifiers).insert(
          WalletIdentifiersCompanion.insert(
            id: Ids.newId(),
            walletId: walletId,
            identifierType: _identifierType.name,
            identifierValue: value,
            accountHolderName: Value(_nullable(_holder.text)),
            isPrimary: const Value(true),
          ),
        );
  }

  static String? _nullable(String s) => s.trim().isEmpty ? null : s.trim();
}


/// The monthly fee block: a switch, the amount, the day, and a plain-language
/// confirmation of exactly what will happen and when.
class _MonthlyFeeSection extends StatelessWidget {
  const _MonthlyFeeSection({
    required this.enabled,
    required this.amount,
    required this.currencyCode,
    required this.day,
    required this.onToggle,
    required this.onDay,
    required this.onChanged,
  });

  final bool enabled;
  final TextEditingController amount;
  final String currencyCode;
  final int day;
  final ValueChanged<bool> onToggle;
  final ValueChanged<int> onDay;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final fee = parseAmount(amount.text, currencyCode);
    final first = RecurringEngine.nextMonthlyAfter(DateTime.now(), day);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: enabled
            ? context.feeColor.withValues(alpha: context.isDark ? 0.1 : 0.06)
            : context.c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(
          color: enabled
              ? context.feeColor.withValues(alpha: 0.35)
              : context.c.outlineVariant,
        ),
      ),
      padding: const EdgeInsets.all(Gap.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconChip(Icons.event_repeat_rounded,
                  color: context.feeColor, size: 38, iconSize: 18),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('La banque prélève des frais chaque mois',
                        style: context.text.titleSmall),
                    Text(
                      enabled ? 'Activé' : 'Aucun frais mensuel',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              Switch(value: enabled, onChanged: onToggle),
            ],
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 240),
            crossFadeState:
                enabled ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.only(top: Gap.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AmountField(
                    controller: amount,
                    currencyCode: currencyCode,
                    label: 'Montant prélevé chaque mois',
                    accent: context.feeColor,
                    onChanged: (_) => onChanged(),
                  ),
                  const SizedBox(height: Gap.lg),
                  PickerRow(
                    label: 'Jour du prélèvement',
                    value: day == 1
                        ? 'Le 1er de chaque mois'
                        : 'Le $day de chaque mois',
                    icon: Icons.calendar_month_rounded,
                    onTap: () async {
                      final picked = await _pickDay(context, day);
                      if (picked != null) onDay(picked);
                    },
                  ),
                  const SizedBox(height: Gap.md),
                  Container(
                    padding: const EdgeInsets.all(Gap.md),
                    decoration: BoxDecoration(
                      color: context.c.surface,
                      borderRadius: BorderRadius.circular(Radii.md),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded,
                            size: 17, color: context.feeColor),
                        const SizedBox(width: Gap.sm),
                        Expanded(
                          child: Text(
                            fee == null || !fee.isPositive
                                ? 'Saisissez le montant pour activer le prélèvement.'
                                : '${MoneyFormat.amount(fee)} seront débités '
                                    'automatiquement le $day de chaque mois et '
                                    'enregistrés dans l’historique comme frais. '
                                    'Premier prélèvement : ${DateFmt.full(first)}. '
                                    'Si l’application est fermée ce jour-là, '
                                    'le prélèvement est enregistré à la '
                                    'prochaine ouverture, daté du bon jour.',
                            style: context.text.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Future<int?> _pickDay(BuildContext context, int current) =>
      showFinSheet<int>(
        context: context,
        title: 'Jour du prélèvement',
        subtitle: 'Les mois plus courts utilisent leur dernier jour.',
        builder: (ctx) => GridView.builder(
          padding:
              const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xxxl),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: Gap.sm,
            crossAxisSpacing: Gap.sm,
          ),
          itemCount: 31,
          itemBuilder: (_, i) {
            final d = i + 1;
            final selected = d == current;
            return Material(
              color:
                  selected ? ctx.c.primary : ctx.c.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(Radii.sm),
              child: InkWell(
                borderRadius: BorderRadius.circular(Radii.sm),
                onTap: () => Navigator.of(ctx).pop(d),
                child: Center(
                  child: Text(
                    '$d',
                    style: ctx.text.labelLarge?.copyWith(
                      color: selected ? ctx.c.onPrimary : null,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
}
