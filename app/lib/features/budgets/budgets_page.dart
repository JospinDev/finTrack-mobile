import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/budgets/budget_service.dart';
import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/ledger/views.dart';
import '../../core/money/money_format.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/feature_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/pickers.dart';
import '../../shared/widgets/surfaces.dart';

/// Budgets (V2, §11.2): a limit per period, with alerts at 70 / 90 / 100 %.
///
/// Each card answers three questions in order: how much is left, how much I
/// can spend per day to stay inside, and whether my current pace will blow
/// through the limit before the period ends.
class BudgetsPage extends ConsumerWidget {
  const BudgetsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final budgets = ref.watch(budgetsProvider).value ?? const <BudgetView>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Budgets'),
        actions: [
          VisibilityToggle(
            visible: !hidden,
            onToggle: () => ref.read(balanceVisibleProvider.notifier).toggle(),
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: budgets.isEmpty
          ? EmptyState(
              icon: Icons.donut_large_rounded,
              title: 'Aucun budget',
              message: 'Fixez une limite mensuelle, globale ou par catégorie. '
                  'Vous serez prévenu à 70 %, 90 % et 100 %.',
              actionLabel: 'Créer un budget',
              onAction: () => showBudgetSheet(context, ref),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 110),
              itemCount: budgets.length,
              separatorBuilder: (_, _) => const SizedBox(height: Gap.md),
              itemBuilder: (_, i) => StaggeredFadeIn(
                index: i,
                child: _BudgetCard(view: budgets[i], hidden: hidden),
              ),
            ),
      floatingActionButton: budgets.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showBudgetSheet(context, ref),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Budget'),
            ),
    );
  }
}

class _BudgetCard extends ConsumerWidget {
  const _BudgetCard({required this.view, required this.hidden});

  final BudgetView view;
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = view.ratio >= 1
        ? context.expenseColor
        : view.ratio >= 0.9
            ? context.feeColor
            : view.ratio >= 0.7
                ? context.c.secondary
                : context.incomeColor;

    return FinCard(
      onTap: () => showBudgetSheet(context, ref, existing: view),
      padding: const EdgeInsets.all(Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Ring(ratio: view.ratio, color: color, elapsed: view.elapsedShare),
              const SizedBox(width: Gap.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(view.row.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      '${view.period.label} · '
                      '${view.isGlobal ? 'toutes dépenses, frais inclus' : view.categories.map((c) => c.name).join(', ')}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall,
                    ),
                    const SizedBox(height: Gap.sm),
                    AnimatedAmount(
                      view.spent,
                      hidden: hidden,
                      style: context.text.titleLarge,
                      color: color,
                    ),
                    Text(
                      'sur ${hidden ? MoneyFormat.masked : MoneyFormat.amount(view.limit)}',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.lg),
          // The track shows spending; the tick shows how much of the period
          // has elapsed. Bar ahead of tick = spending too fast.
          LayoutBuilder(
            builder: (_, c) => Stack(
              clipBehavior: Clip.none,
              children: [
                ProgressTrack(value: view.ratio, color: color, height: 8),
                Positioned(
                  left: (c.maxWidth * view.elapsedShare - 1).clamp(0, c.maxWidth - 2),
                  top: -3,
                  child: Container(
                    width: 2,
                    height: 14,
                    decoration: BoxDecoration(
                      color: context.c.onSurface.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.md),
          Row(
            children: [
              Expanded(
                child: _Fact(
                  label: view.remaining.isNegative ? 'Dépassement' : 'Restant',
                  value: hidden
                      ? MoneyFormat.masked
                      : MoneyFormat.amount(view.remaining.abs),
                  color: view.remaining.isNegative ? context.expenseColor : null,
                ),
              ),
              Expanded(
                child: _Fact(
                  label: 'Par jour',
                  value: view.dailyAllowance == null
                      ? '—'
                      : hidden
                          ? MoneyFormat.masked
                          : MoneyFormat.compact(view.dailyAllowance!, withCode: true),
                ),
              ),
              Expanded(
                child: _Fact(
                  label: 'Fin de période',
                  value: hidden
                      ? MoneyFormat.masked
                      : MoneyFormat.compact(view.projected, withCode: true),
                  color: view.projected > view.limit ? context.feeColor : null,
                ),
              ),
            ],
          ),
          if (view.aheadOfPace) ...[
            const SizedBox(height: Gap.md),
            Row(
              children: [
                Icon(Icons.speed_rounded, size: 15, color: context.feeColor),
                const SizedBox(width: Gap.xs),
                Expanded(
                  child: Text(
                    'Vous dépensez plus vite que le temps ne passe.',
                    style: context.text.labelMedium
                        ?.copyWith(color: context.feeColor),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.ratio, required this.color, required this.elapsed});

  final double ratio;
  final double elapsed;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 68,
        height: 68,
        child: Stack(
          alignment: Alignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: ratio.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => SizedBox(
                width: 68,
                height: 68,
                child: CircularProgressIndicator(
                  value: v,
                  strokeWidth: 7,
                  strokeCap: StrokeCap.round,
                  backgroundColor: color.withValues(alpha: 0.14),
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
            ),
            Text(
              MoneyFormat.percent(ratio),
              style: context.text.titleSmall?.copyWith(color: color),
            ),
          ],
        ),
      );
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.text.labelSmall),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelLarge?.copyWith(
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      );
}

// ───────────────────────────────── Form ─────────────────────────────────────

Future<void> showBudgetSheet(
  BuildContext context,
  WidgetRef ref, {
  BudgetView? existing,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: _BudgetForm(existing: existing),
      ),
    );

class _BudgetForm extends ConsumerStatefulWidget {
  const _BudgetForm({this.existing});
  final BudgetView? existing;

  @override
  ConsumerState<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends ConsumerState<_BudgetForm> {
  late final _name =
      TextEditingController(text: widget.existing?.row.name ?? '');
  late final _amount = TextEditingController(
    text: widget.existing == null
        ? ''
        : widget.existing!.limit.asDouble
            .toStringAsFixed(widget.existing!.limit.currency.decimalDigits),
  );
  late String _currency =
      widget.existing?.row.currencyCode ?? ref.read(primaryCurrencyProvider);
  late BudgetPeriod _period = widget.existing?.period ?? BudgetPeriod.monthly;
  late final Set<String> _categories = {
    ...?widget.existing?.categories.map((c) => c.id),
  };
  late bool _at70 = widget.existing?.row.notifyAt70 ?? true;
  late bool _at90 = widget.existing?.row.notifyAt90 ?? true;
  late bool _at100 = widget.existing?.row.notifyAt100 ?? true;

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cats =
        ref.watch(expenseCategoriesProvider).value ?? const <CategoryRow>[];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.existing == null ? 'Nouveau budget' : 'Modifier le budget',
                  style: context.text.titleLarge,
                ),
              ),
              if (widget.existing != null)
                IconButton(
                  tooltip: 'Archiver',
                  onPressed: () async {
                    await ref
                        .read(budgetServiceProvider)
                        .archive(widget.existing!.row.id);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.archive_outlined),
                ),
            ],
          ),
          const SizedBox(height: Gap.xl),
          FinTextField(
            controller: _name,
            label: 'Nom',
            hint: 'Courses du mois, Sorties…',
            icon: Icons.label_outline_rounded,
            autofocus: widget.existing == null,
          ),
          const SizedBox(height: Gap.xl),
          AmountField(
            controller: _amount,
            currencyCode: _currency,
            label: 'Limite',
            onCurrencyTap: widget.existing != null
                ? null
                : () async {
                    final c =
                        await pickCurrency(context, selectedCode: _currency);
                    if (c != null) {
                      setState(() {
                        _currency = c.code;
                        _amount.clear();
                      });
                    }
                  },
          ),
          const SizedBox(height: Gap.xl),
          MicroLabel('Période'),
          const SizedBox(height: Gap.sm),
          SegmentedChoice<BudgetPeriod>(
            values: BudgetPeriod.values,
            selected: _period,
            labelOf: (p) => p.label,
            onChanged: (p) => setState(() => _period = p),
          ),
          const SizedBox(height: Gap.xl),
          Row(
            children: [
              Expanded(child: MicroLabel('Catégories')),
              Text(
                _categories.isEmpty
                    ? 'Toutes, frais inclus'
                    : '${_categories.length} sélectionnée${_categories.length > 1 ? 's' : ''}',
                style: context.text.labelSmall,
              ),
            ],
          ),
          const SizedBox(height: Gap.sm),
          Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.sm,
            children: [
              for (final c in cats)
                FilterChip(
                  label: Text(c.name),
                  avatar: Icon(
                    iconByName(c.iconName, fallback: Icons.label_rounded),
                    size: 16,
                    color: colorFromHex(c.colorHex),
                  ),
                  selected: _categories.contains(c.id),
                  onSelected: (v) => setState(() =>
                      v ? _categories.add(c.id) : _categories.remove(c.id)),
                ),
            ],
          ),
          const SizedBox(height: Gap.xl),
          MicroLabel('Alertes'),
          const SizedBox(height: Gap.sm),
          Row(
            children: [
              for (final (label, value, set) in [
                ('70 %', _at70, (bool v) => _at70 = v),
                ('90 %', _at90, (bool v) => _at90 = v),
                ('100 %', _at100, (bool v) => _at100 = v),
              ])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: Gap.sm),
                    child: FilterChip(
                      label: Text(label),
                      selected: value,
                      onSelected: (v) => setState(() => set(v)),
                    ),
                  ),
                ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: Gap.md),
            Text(_error!,
                style: context.text.bodySmall?.copyWith(color: context.c.error)),
          ],
          const SizedBox(height: Gap.xxl),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(widget.existing == null ? 'Créer le budget' : 'Enregistrer'),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final amount = parseAmount(_amount.text, _currency);
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Donnez un nom à ce budget.');
      return;
    }
    if (amount == null || !amount.isPositive) {
      setState(() => _error = 'Indiquez une limite supérieure à zéro.');
      return;
    }
    setState(() => _saving = true);
    await ref.read(budgetServiceProvider).save(
          id: widget.existing?.row.id,
          name: _name.text.trim(),
          amount: amount,
          period: _period,
          categoryIds: _categories.toList(),
          notifyAt70: _at70,
          notifyAt90: _at90,
          notifyAt100: _at100,
        );
    if (mounted) Navigator.of(context).pop();
  }
}

/// Shown right after an expense that pushed a budget over a threshold.
Future<void> showBudgetAlerts(
  BuildContext context,
  List<BudgetAlert> alerts,
) async {
  if (alerts.isEmpty) return;
  final a = alerts.reduce((x, y) => x.level >= y.level ? x : y);
  final color = a.level == 3
      ? context.expenseColor
      : a.level == 2
          ? context.feeColor
          : FinColors.accent;

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(
        a.level == 3 ? Icons.report_rounded : Icons.warning_amber_rounded,
        color: color,
        size: 34,
      ),
      title: Text(a.headline),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '« ${a.view.row.name} » : ${MoneyFormat.amount(a.view.spent)} '
            'dépensés sur ${MoneyFormat.amount(a.view.limit)}.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Gap.lg),
          ProgressTrack(value: a.view.ratio, color: color),
          if (a.view.dailyAllowance != null) ...[
            const SizedBox(height: Gap.md),
            Text(
              'Pour tenir, limitez-vous à '
              '${MoneyFormat.amount(a.view.dailyAllowance!)} par jour '
              'pendant ${a.view.daysLeft} jour${a.view.daysLeft > 1 ? 's' : ''}.',
              textAlign: TextAlign.center,
              style: ctx.text.bodySmall,
            ),
          ],
          if (alerts.length > 1) ...[
            const SizedBox(height: Gap.sm),
            Text(
              '+ ${alerts.length - 1} autre${alerts.length > 2 ? 's' : ''} budget${alerts.length > 2 ? 's' : ''} concerné${alerts.length > 2 ? 's' : ''}',
              style: ctx.text.labelSmall,
            ),
          ],
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Compris'),
        ),
      ],
    ),
  );
}
