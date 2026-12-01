import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/ledger/views.dart';
import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ids.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/pickers.dart';
import '../../shared/widgets/surfaces.dart';

/// Savings goals (§6).
///
/// Each goal answers the question the spec poses directly: "to reach
/// 1 500 000 BIF in six months, how much must I save per month?" — so the
/// monthly effort is computed and shown rather than left to the user.
class GoalsPage extends ConsumerWidget {
  const GoalsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final goals = ref.watch(goalsProvider).value ?? const <GoalView>[];

    final active = goals.where((g) => g.status != GoalStatus.reached).toList();
    final done = goals.where((g) => g.status == GoalStatus.reached).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Objectifs'),
        actions: [
          VisibilityToggle(
            visible: !hidden,
            onToggle: () => ref.read(balanceVisibleProvider.notifier).toggle(),
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: goals.isEmpty
          ? EmptyState(
              icon: Icons.flag_rounded,
              title: 'Aucun objectif',
              message:
                  'Acheter un ordinateur, une moto, construire une maison, '
                  'financer un voyage : fixez un montant cible et suivez '
                  'votre progression.',
              actionLabel: 'Créer un objectif',
              onAction: () => showGoalFormSheet(context, ref),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 110),
              children: [
                for (var i = 0; i < active.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Gap.md),
                    child: StaggeredFadeIn(
                      index: i,
                      child: _GoalCard(goal: active[i], hidden: hidden),
                    ),
                  ),
                if (done.isNotEmpty) ...[
                  const SectionHeader(
                    'Objectifs atteints',
                    padding: EdgeInsets.only(top: Gap.xl, bottom: Gap.md),
                  ),
                  for (final g in done)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Gap.md),
                      child: _GoalCard(goal: g, hidden: hidden),
                    ),
                ],
              ],
            ),
      floatingActionButton: goals.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showGoalFormSheet(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Objectif'),
            ),
    );
  }
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard({required this.goal, required this.hidden});

  final GoalView goal;
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = goal.palette.end;
    final reached = goal.status == GoalStatus.reached;
    final days = goal.daysLeft;
    // Masked amounts stay masked here too: target + percentage would
    // otherwise reveal exactly how much has been saved.
    String m(Money v) =>
        hidden ? MoneyFormat.hidden(v.currencyCode) : MoneyFormat.amount(v);

    return FinCard(
      onTap: () => _showGoalActions(context, ref, goal),
      padding: const EdgeInsets.all(Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(goal.row.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium),
                    if (goal.wallet != null)
                      Text('Suivi sur ${goal.wallet!.name}',
                          style: context.text.bodySmall),
                  ],
                ),
              ),
              FinBadge(
                goal.status.label,
                color: reached ? context.incomeColor : accent,
                icon: reached ? Icons.check_rounded : null,
              ),
            ],
          ),
          const SizedBox(height: Gap.lg),
          AmountText(
            goal.saved,
            hidden: hidden,
            style: context.text.headlineMedium,
            color: accent,
          ),
          Text(
            'Objectif : ${m(goal.target)}',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: Gap.md),
          ProgressTrack(value: goal.progress, color: accent),
          const SizedBox(height: Gap.sm),
          Row(
            children: [
              Text(
                '${MoneyFormat.percent(goal.progress)} atteint',
                style: context.text.labelLarge?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: Gap.md),
              if (!reached)
                Expanded(
                  child: Text(
                    '${m(goal.remaining)} restants',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),
                ),
            ],
          ),

          // The calculator the spec asks for.
          if (!reached && goal.monthlyEffort != null) ...[
            const SizedBox(height: Gap.lg),
            Container(
              padding: const EdgeInsets.all(Gap.md),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: context.isDark ? 0.12 : 0.07),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Row(
                children: [
                  Icon(Icons.calculate_rounded, size: 18, color: accent),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text(
                      days != null && days > 0
                          ? 'Épargnez ${m(goal.monthlyEffort!)} '
                              'par mois pour atteindre cet objectif avant le '
                              '${DateFmt.full(goal.row.deadline!)} ($days jours).'
                          : 'L’échéance est dépassée : il reste '
                              '${m(goal.remaining)} à réunir.',
                      style: context.text.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (goal.wallet == null && !reached) ...[
            const SizedBox(height: Gap.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _contribute(context, ref, goal),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Ajouter une épargne'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _contribute(
    BuildContext context,
    WidgetRef ref,
    GoalView goal,
  ) async {
    final amount = await showModalBottomSheet<Money>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ContributionSheet(goal: goal),
    );
    if (amount == null || !amount.isPositive) return;
    final db = ref.read(databaseProvider);
    await db.into(db.goalContributions).insert(
          GoalContributionsCompanion.insert(
            id: Ids.newId(),
            goalId: goal.row.id,
            amountMinor: amount.minor,
            contributedAt: DateTime.now(),
          ),
        );
  }

  Future<void> _showGoalActions(
    BuildContext context,
    WidgetRef ref,
    GoalView goal,
  ) =>
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Modifier l’objectif'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  showGoalFormSheet(context, ref, existing: goal.row);
                },
              ),
              ListTile(
                leading: Icon(
                  goal.row.status == GoalStatus.paused.name
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                ),
                title: Text(
                  goal.row.status == GoalStatus.paused.name
                      ? 'Reprendre'
                      : 'Suspendre',
                ),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final db = ref.read(databaseProvider);
                  await (db.update(db.savingsGoals)
                        ..where((g) => g.id.equals(goal.row.id)))
                      .write(
                    SavingsGoalsCompanion(
                      status: Value(
                        goal.row.status == GoalStatus.paused.name
                            ? GoalStatus.active.name
                            : GoalStatus.paused.name,
                      ),
                      updatedAt: Value(DateTime.now()),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.archive_outlined),
                title: const Text('Archiver'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final db = ref.read(databaseProvider);
                  await (db.update(db.savingsGoals)
                        ..where((g) => g.id.equals(goal.row.id)))
                      .write(
                    SavingsGoalsCompanion(
                      status: Value(GoalStatus.archived.name),
                      updatedAt: Value(DateTime.now()),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      );
}

/// Goal creation / edition sheet.
Future<void> showGoalFormSheet(
  BuildContext context,
  WidgetRef ref, {
  GoalRow? existing,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: _GoalForm(existing: existing),
      ),
    );

class _GoalForm extends ConsumerStatefulWidget {
  const _GoalForm({this.existing});
  final GoalRow? existing;

  @override
  ConsumerState<_GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends ConsumerState<_GoalForm> {
  late final _name =
      TextEditingController(text: widget.existing?.name ?? '');
  late final _target = TextEditingController(
    text: widget.existing == null
        ? ''
        : (widget.existing!.targetMinor /
                Money(0, widget.existing!.currencyCode).currency.scale)
            .toStringAsFixed(0),
  );
  late final _note =
      TextEditingController(text: widget.existing?.note ?? '');

  late String _currency =
      widget.existing?.currencyCode ?? ref.read(primaryCurrencyProvider);
  late String _paletteId = widget.existing?.paletteId ?? 'emerald';
  late GoalPriority _priority =
      GoalPriority.parse(widget.existing?.priority ?? 'medium');
  late DateTime? _deadline = widget.existing?.deadline;
  WalletView? _wallet;

  bool _saving = false;
  String? _nameError;
  String? _targetError;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    if (widget.existing?.walletId != null) {
      final wallets = ref.read(walletsProvider).value ?? const <WalletView>[];
      _wallet =
          wallets.where((w) => w.id == widget.existing!.walletId).firstOrNull;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _target, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = FinColors.paletteById(_paletteId).end;
    final target = parseAmount(_target.text, _currency);
    final months = _deadline == null
        ? null
        : (_deadline!.difference(DateTime.now()).inDays / 30.44).ceil();

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_isEdit ? 'Modifier l’objectif' : 'Nouvel objectif',
                style: context.text.titleLarge),
            const SizedBox(height: Gap.xl),
            FinTextField(
              controller: _name,
              label: 'Nom de l’objectif',
              hint: 'Acheter un ordinateur, une moto…',
              icon: Icons.flag_outlined,
              autofocus: !_isEdit,
              errorText: _nameError,
              onChanged: (_) => setState(() => _nameError = null),
            ),
            const SizedBox(height: Gap.xl),
            AmountField(
              controller: _target,
              currencyCode: _currency,
              label: 'Montant cible',
              accent: accent,
              errorText: _targetError,
              onCurrencyTap: _isEdit
                  ? null
                  : () async {
                      final c = await pickCurrency(context,
                          selectedCode: _currency);
                      if (c != null) {
                        setState(() {
                          _currency = c.code;
                          _target.clear();
                        });
                      }
                    },
              onChanged: (_) => setState(() => _targetError = null),
            ),
            const SizedBox(height: Gap.xl),
            PickerRow(
              label: 'Portefeuille associé (facultatif)',
              value: _wallet?.name,
              placeholder: 'Suivi manuel',
              icon: Icons.wallet_outlined,
              onTap: () async {
                final w = await pickWallet(
                  context,
                  ref,
                  title: 'Portefeuille d’épargne',
                  onlyCurrency: _currency,
                  selectedId: _wallet?.id,
                );
                if (w != null) setState(() => _wallet = w);
              },
            ),
            if (_wallet != null)
              Padding(
                padding: const EdgeInsets.only(left: Gap.lg, top: Gap.xs),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'La progression suivra automatiquement le solde de '
                        '${_wallet!.name}.',
                        style: context.text.bodySmall,
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _wallet = null),
                      child: const Text('Retirer'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: Gap.lg),
            PickerRow(
              label: 'Date limite (facultatif)',
              value: _deadline == null ? null : DateFmt.full(_deadline!),
              placeholder: 'Sans échéance',
              icon: Icons.event_rounded,
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _deadline ??
                      DateTime.now().add(const Duration(days: 180)),
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 3650)),
                );
                if (d != null) setState(() => _deadline = d);
              },
            ),
            if (target != null && target.isPositive && months != null && months > 0) ...[
              const SizedBox(height: Gap.md),
              FinCard(
                color: accent.withValues(alpha: context.isDark ? 0.12 : 0.07),
                border: false,
                child: Row(
                  children: [
                    Icon(Icons.calculate_rounded, size: 18, color: accent),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Text(
                        'Soit ${MoneyFormat.amount(Money((target.minor / months).ceil(), _currency))} '
                        'par mois pendant $months mois.',
                        style: context.text.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: Gap.lg),
            MicroLabel('Priorité'),
            const SizedBox(height: Gap.sm),
            SegmentedChoice<GoalPriority>(
              values: GoalPriority.values,
              selected: _priority,
              labelOf: (p) => p.label,
              onChanged: (p) => setState(() => _priority = p),
            ),
            const SizedBox(height: Gap.lg),
            MicroLabel('Couleur'),
            const SizedBox(height: Gap.sm),
            SizedBox(
              height: 46,
              child: PaletteSelector(
                selectedId: _paletteId,
                onSelect: (id) => setState(() => _paletteId = id),
                palettes: [
                  for (final p in FinColors.walletPalettes)
                    (id: p.id, gradient: p.gradient, label: p.label),
                ],
              ),
            ),
            const SizedBox(height: Gap.lg),
            FinTextField(
              controller: _note,
              label: 'Note (facultatif)',
              maxLines: 2,
              icon: Icons.notes_rounded,
            ),
            const SizedBox(height: Gap.xxl),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(backgroundColor: accent),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.2, color: Colors.white),
                    )
                  : Text(_isEdit ? 'Enregistrer' : 'Créer l’objectif'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final target = parseAmount(_target.text, _currency);
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = 'Donnez un nom à cet objectif.');
      return;
    }
    if (target == null || !target.isPositive) {
      setState(() => _targetError = 'Indiquez un montant cible.');
      return;
    }

    setState(() => _saving = true);
    final db = ref.read(databaseProvider);

    try {
      if (_isEdit) {
        await (db.update(db.savingsGoals)
              ..where((g) => g.id.equals(widget.existing!.id)))
            .write(
          SavingsGoalsCompanion(
            name: Value(_name.text.trim()),
            targetMinor: Value(target.minor),
            walletId: Value(_wallet?.id),
            deadline: Value(_deadline),
            paletteId: Value(_paletteId),
            priority: Value(_priority.name),
            note: Value(_note.text.trim().isEmpty ? null : _note.text.trim()),
            updatedAt: Value(DateTime.now()),
          ),
        );
      } else {
        await db.into(db.savingsGoals).insert(
              SavingsGoalsCompanion.insert(
                id: Ids.newId(),
                name: _name.text.trim(),
                targetMinor: target.minor,
                currencyCode: _currency,
                walletId: Value(_wallet?.id),
                deadline: Value(_deadline),
                paletteId: Value(_paletteId),
                priority: Value(_priority.name),
                status: Value(GoalStatus.active.name),
                note: Value(
                    _note.text.trim().isEmpty ? null : _note.text.trim()),
              ),
            );
      }
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Enregistrement impossible : $e')),
      );
    }
  }
}


/// Owns its text controller: it is disposed with the sheet, after the closing
/// animation, never while the field is still on screen. Disposing it from the
/// caller right after `await showModalBottomSheet` crashed on a system back
/// press while typing.
class _ContributionSheet extends StatefulWidget {
  const _ContributionSheet({required this.goal});
  final GoalView goal;

  @override
  State<_ContributionSheet> createState() => _ContributionSheetState();
}

class _ContributionSheetState extends State<_ContributionSheet> {
  final _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final goal = widget.goal;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Épargne vers ${goal.row.name}',
                  style: context.text.titleLarge),
              const SizedBox(height: 2),
              Text(
                'Ce montant suit votre progression. Il ne déplace pas '
                'd’argent entre vos portefeuilles.',
                style: context.text.bodySmall,
              ),
              const SizedBox(height: Gap.xl),
              AmountField(
                controller: _amount,
                currencyCode: goal.row.currencyCode,
                label: 'Montant épargné',
                autofocus: true,
                accent: goal.palette.end,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: Gap.xxl),
              FilledButton(
                onPressed: _amount.text.isEmpty
                    ? null
                    : () => Navigator.of(context).pop(
                          parseAmount(_amount.text, goal.row.currencyCode),
                        ),
                child: const Text('Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
