import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/enums.dart';
import '../../core/ledger/ledger_queries.dart';
import '../../core/ledger/views.dart';
import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/surfaces.dart';
import 'export_sheet.dart';

/// Reports (§8).
///
/// Charts here are deliberately few and each answers one question: where did
/// the money go (donut), how is the trend moving (grouped bars), and what did
/// the operations themselves cost (the fee line, kept separate throughout).
class ReportsPage extends ConsumerWidget {
  const ReportsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final currency = ref.watch(primaryCurrencyProvider);
    final range = ref.watch(reportRangeProvider);
    final stats = ref.watch(reportStatsProvider).value ??
        PeriodStats.empty(currency);
    final expenses =
        ref.watch(reportExpenseBreakdownProvider).value ?? const <CategorySlice>[];
    final incomes =
        ref.watch(reportIncomeBreakdownProvider).value ?? const <CategorySlice>[];
    final series =
        ref.watch(monthlySeriesProvider).value ?? const <SeriesPoint>[];
    final thisMonth = ref.watch(thisMonthStatsProvider).value;
    final lastMonth = ref.watch(lastMonthStatsProvider).value;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            toolbarHeight: 64,
            title: const Text('Rapports'),
            actions: [
              VisibilityToggle(
                visible: !hidden,
                onToggle: () =>
                    ref.read(balanceVisibleProvider.notifier).toggle(),
              ),
              IconButton(
                tooltip: 'Exporter (PDF, Excel, CSV)',
                onPressed: () => showExportSheet(context),
                icon: const Icon(Icons.ios_share_rounded),
              ),
              IconButton(
                tooltip: 'Analyses avancées',
                onPressed: () => context.push('/analytics'),
                icon: const Icon(Icons.query_stats_rounded),
              ),
              const SizedBox(width: Gap.xs),
            ],
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.lg),
              child: SegmentedChoice<ReportRange>(
                values: const [
                  ReportRange.week,
                  ReportRange.month,
                  ReportRange.year,
                  ReportRange.all,
                ],
                selected: range,
                labelOf: (r) => r.label,
                onChanged: (r) =>
                    ref.read(reportRangeProvider.notifier).set(r),
              ),
            ),
          ),

          // ── Period summary ───────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: _SummaryCard(
                stats: stats,
                hidden: hidden,
                periodLabel: Period.of(range).label,
              ),
            ),
          ),

          // ── Expense breakdown ────────────────────────────────────────
          SliverToBoxAdapter(
            child: SectionHeader(
              'Répartition des dépenses',
              subtitle: expenses.isEmpty
                  ? null
                  : '${expenses.length} catégorie${expenses.length > 1 ? 's' : ''}',
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: expenses.isEmpty
                  ? _NoData(
                      message:
                          'Aucune dépense sur cette période.')
                  : _CategoryDonut(
                      slices: expenses,
                      total: stats.expense,
                      hidden: hidden,
                    ),
            ),
          ),

          // ── Trend ────────────────────────────────────────────────────
          const SliverToBoxAdapter(
            child: SectionHeader(
              'Évolution sur 6 mois',
              subtitle: 'Revenus, dépenses et frais',
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: series.every((p) =>
                      p.income.isZero && p.expense.isZero && p.fees.isZero)
                  ? _NoData(message: 'Pas encore assez d’historique.')
                  : _TrendChart(series: series, hidden: hidden),
            ),
          ),

          // ── Month comparison ─────────────────────────────────────────
          if (thisMonth != null && lastMonth != null) ...[
            const SliverToBoxAdapter(
              child: SectionHeader('Comparaison mensuelle'),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
                child: _ComparisonTable(
                  current: thisMonth,
                  previous: lastMonth,
                  hidden: hidden,
                ),
              ),
            ),
          ],

          // ── Income breakdown ─────────────────────────────────────────
          if (incomes.isNotEmpty) ...[
            const SliverToBoxAdapter(
              child: SectionHeader('Sources de revenus'),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
                child: FinCard(
                  child: Column(
                    children: [
                      for (var i = 0; i < incomes.length; i++) ...[
                        if (i > 0)
                          Divider(color: context.c.outlineVariant),
                        _SliceRow(
                          slice: incomes[i],
                          total: stats.income,
                          hidden: hidden,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],

          // ── Wallet distribution ──────────────────────────────────────
          const SliverToBoxAdapter(
            child: SectionHeader('Soldes par portefeuille'),
          ),
          SliverToBoxAdapter(
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: Gap.xl),
              child: _WalletDistribution(),
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: Gap.xxxl)),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.stats,
    required this.hidden,
    required this.periodLabel,
  });

  final PeriodStats stats;
  final bool hidden;
  final String periodLabel;

  @override
  Widget build(BuildContext context) {
    final net = stats.net;
    final ratio = stats.spendRatio;

    return FinCard(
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
                    MicroLabel(periodLabel),
                    const SizedBox(height: Gap.xs),
                    Text(
                      net.isNegative ? 'Vous avez puisé' : 'Économisé',
                      style: context.text.bodySmall,
                    ),
                    AmountText(
                      net.abs,
                      hidden: hidden,
                      style: context.text.headlineMedium,
                      color: net.isNegative
                          ? context.expenseColor
                          : context.incomeColor,
                    ),
                  ],
                ),
              ),
              if (ratio != null)
                _Gauge(
                  value: ratio.clamp(0.0, 1.5),
                  label: MoneyFormat.percent(ratio),
                  caption: 'des revenus\ndépensés',
                  color: ratio > 1
                      ? context.expenseColor
                      : ratio > 0.8
                          ? context.feeColor
                          : context.incomeColor,
                ),
            ],
          ),
          const SizedBox(height: Gap.xl),
          Divider(color: context.c.outlineVariant),
          const SizedBox(height: Gap.md),
          _line(context, 'Revenus', stats.income, context.incomeColor, hidden),
          _line(context, 'Dépenses', stats.expense, context.expenseColor,
              hidden),
          _line(context, 'Frais de transaction', stats.fees, context.feeColor,
              hidden),
          _line(context, 'Volume transféré en interne',
              stats.transferVolume, context.transferColor, hidden),
          const SizedBox(height: Gap.sm),
          Text(
            '${stats.txCount} opération${stats.txCount > 1 ? 's' : ''} · '
            'les transferts internes ne comptent ni comme revenu ni comme '
            'dépense.',
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _line(BuildContext context, String label, Money value, Color color,
          bool hidden) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: Gap.md),
            Expanded(child: Text(label, style: context.text.bodyMedium)),
            AmountText(value,
                hidden: hidden,
                withCode: false,
                style: context.text.labelLarge),
          ],
        ),
      );
}

/// A small radial gauge for the share-of-income figure.
class _Gauge extends StatelessWidget {
  const _Gauge({
    required this.value,
    required this.label,
    required this.caption,
    required this.color,
  });

  final double value;
  final String label;
  final String caption;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 92,
        child: Column(
          children: [
            SizedBox(
              width: 72,
              height: 72,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => SizedBox(
                      width: 72,
                      height: 72,
                      child: CircularProgressIndicator(
                        value: v,
                        strokeWidth: 7,
                        strokeCap: StrokeCap.round,
                        backgroundColor: context.c.surfaceContainerHighest,
                        valueColor: AlwaysStoppedAnimation(color),
                      ),
                    ),
                  ),
                  Text(
                    label,
                    style: context.text.titleSmall?.copyWith(color: color),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Gap.xs),
            Text(
              caption,
              textAlign: TextAlign.center,
              style: context.text.labelSmall,
            ),
          ],
        ),
      );
}

class _CategoryDonut extends StatefulWidget {
  const _CategoryDonut({
    required this.slices,
    required this.total,
    required this.hidden,
  });

  final List<CategorySlice> slices;
  final Money total;
  final bool hidden;

  @override
  State<_CategoryDonut> createState() => _CategoryDonutState();
}

class _CategoryDonutState extends State<_CategoryDonut> {
  int? _touched;

  @override
  Widget build(BuildContext context) {
    // Beyond eight slices a donut stops being readable, so the tail is
    // folded into one "Autres" wedge and the full list stays below it.
    final shown = widget.slices.take(7).toList();
    final rest = widget.slices.skip(7).toList();
    final restTotal = rest.isEmpty
        ? null
        : rest.map((s) => s.amount).reduce((a, b) => a + b);

    final wedges = [
      ...shown,
      if (restTotal != null)
        CategorySlice(
          categoryId: null,
          name: 'Autres',
          amount: restTotal,
          color: context.c.onSurfaceVariant,
          txCount: rest.fold(0, (s, r) => s + r.txCount),
        ),
    ];

    final focused = _touched == null ? null : wedges[_touched!];

    return FinCard(
      padding: const EdgeInsets.all(Gap.xl),
      child: Column(
        children: [
          SizedBox(
            height: 200,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    sectionsSpace: 2,
                    centerSpaceRadius: 62,
                    startDegreeOffset: -90,
                    pieTouchData: PieTouchData(
                      touchCallback: (event, response) => setState(() {
                        _touched = event.isInterestedForInteractions
                            ? response?.touchedSection?.touchedSectionIndex
                            : null;
                      }),
                    ),
                    sections: [
                      for (var i = 0; i < wedges.length; i++)
                        PieChartSectionData(
                          value: wedges[i].amount.minor.toDouble(),
                          color: wedges[i].color,
                          radius: _touched == i ? 30 : 24,
                          showTitle: false,
                        ),
                    ],
                  ),
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      focused?.name ?? 'Total',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelSmall,
                    ),
                    const SizedBox(height: 2),
                    AmountText(
                      focused?.amount ?? widget.total,
                      hidden: widget.hidden,
                      compact: true,
                      withCode: true,
                      style: context.text.titleMedium,
                      color: focused?.color,
                    ),
                    if (focused != null)
                      Text(
                        MoneyFormat.percent(
                            focused.amount.ratioTo(widget.total), digits: 1),
                        style: context.text.labelSmall
                            ?.copyWith(color: focused.color),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.lg),
          for (var i = 0; i < widget.slices.length; i++) ...[
            if (i > 0) Divider(color: context.c.outlineVariant),
            _SliceRow(
              slice: widget.slices[i],
              total: widget.total,
              hidden: widget.hidden,
            ),
          ],
        ],
      ),
    );
  }
}

class _SliceRow extends StatelessWidget {
  const _SliceRow({
    required this.slice,
    required this.total,
    required this.hidden,
  });

  final CategorySlice slice;
  final Money total;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final share = total.isZero ? 0.0 : slice.amount.ratioTo(total);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.sm),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration:
                BoxDecoration(color: slice.color, shape: BoxShape.circle),
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(slice.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall),
                const SizedBox(height: Gap.xs),
                ProgressTrack(
                  value: share,
                  color: slice.color,
                  height: 5,
                ),
              ],
            ),
          ),
          const SizedBox(width: Gap.md),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AmountText(
                slice.amount,
                hidden: hidden,
                compact: true,
                withCode: false,
                style: context.text.labelLarge,
              ),
              Text(MoneyFormat.percent(share),
                  style: context.text.labelSmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.series, required this.hidden});

  final List<SeriesPoint> series;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final maxValue = series.fold<int>(
      1,
      (m, p) => [
        m,
        p.income.minor,
        p.expense.minor + p.fees.minor,
      ].reduce((a, b) => a > b ? a : b),
    );

    return FinCard(
      padding: const EdgeInsets.fromLTRB(Gap.md, Gap.xl, Gap.lg, Gap.md),
      child: Column(
        children: [
          SizedBox(
            height: 196,
            child: BarChart(
              BarChartData(
                maxY: maxValue * 1.15,
                alignment: BarChartAlignment.spaceAround,
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => context.c.inverseSurface,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final p = series[groupIndex];
                      final label = rodIndex == 0 ? 'Revenus' : 'Sorties';
                      final value = rodIndex == 0
                          ? p.income
                          : p.expense + p.fees;
                      return BarTooltipItem(
                        '$label\n${MoneyFormat.compact(value, withCode: true)}',
                        TextStyle(
                          color: context.c.onInverseSurface,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    },
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: maxValue / 3,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: context.c.outlineVariant,
                    strokeWidth: 1,
                    dashArray: const [4, 4],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles:
                      const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles:
                      const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      interval: maxValue / 3,
                      getTitlesWidget: (value, meta) => Text(
                        hidden
                            ? '•••'
                            : MoneyFormat.compact(
                                Money(value.round(),
                                    series.first.income.currencyCode),
                              ),
                        style: context.text.labelSmall,
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (value, meta) {
                        final i = value.round();
                        if (i < 0 || i >= series.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: Gap.sm),
                          child: Text(series[i].label,
                              style: context.text.labelSmall),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < series.length; i++)
                    BarChartGroupData(
                      x: i,
                      barsSpace: 4,
                      barRods: [
                        BarChartRodData(
                          toY: series[i].income.minor.toDouble(),
                          color: context.incomeColor,
                          width: 9,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4)),
                        ),
                        BarChartRodData(
                          toY: (series[i].expense.minor + series[i].fees.minor)
                              .toDouble(),
                          width: 9,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4)),
                          // The fee share is stacked on top of the expense so
                          // the cost of transacting is visible, not buried.
                          rodStackItems: [
                            BarChartRodStackItem(
                              0,
                              series[i].expense.minor.toDouble(),
                              context.expenseColor,
                            ),
                            BarChartRodStackItem(
                              series[i].expense.minor.toDouble(),
                              (series[i].expense.minor + series[i].fees.minor)
                                  .toDouble(),
                              context.feeColor,
                            ),
                          ],
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Gap.md),
          Wrap(
            spacing: Gap.lg,
            runSpacing: Gap.xs,
            alignment: WrapAlignment.center,
            children: [
              _legend(context, 'Revenus', context.incomeColor),
              _legend(context, 'Dépenses', context.expenseColor),
              _legend(context, 'Frais', context.feeColor),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legend(BuildContext context, String label, Color color) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: Gap.xs),
          Text(label, style: context.text.labelSmall),
        ],
      );
}

class _ComparisonTable extends StatelessWidget {
  const _ComparisonTable({
    required this.current,
    required this.previous,
    required this.hidden,
  });

  final PeriodStats current;
  final PeriodStats previous;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final prevMonth = DateTime(now.year, now.month - 1, 1);

    return FinCard(
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(flex: 3, child: SizedBox()),
              Expanded(
                flex: 2,
                child: Text(
                  DateFmt.monthShort(prevMonth),
                  textAlign: TextAlign.end,
                  style: context.text.labelSmall,
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  DateFmt.monthShort(now),
                  textAlign: TextAlign.end,
                  style: context.text.labelSmall
                      ?.copyWith(color: context.c.primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.sm),
          _row(context, 'Revenus', previous.income, current.income, hidden),
          Divider(color: context.c.outlineVariant),
          _row(context, 'Dépenses', previous.expense, current.expense, hidden),
          Divider(color: context.c.outlineVariant),
          _row(context, 'Frais', previous.fees, current.fees, hidden),
          Divider(color: context.c.outlineVariant),
          _row(context, 'Économisé', previous.net, current.net, hidden),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    Money before,
    Money after,
    bool hidden,
  ) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: Gap.sm),
        child: Row(
          children: [
            Expanded(flex: 3, child: Text(label, style: context.text.bodyMedium)),
            Expanded(
              flex: 2,
              child: AmountText(
                before,
                hidden: hidden,
                compact: true,
                withCode: false,
                textAlign: TextAlign.end,
                style: context.text.labelLarge
                    ?.copyWith(color: context.c.onSurfaceVariant),
              ),
            ),
            Expanded(
              flex: 2,
              child: AmountText(
                after,
                hidden: hidden,
                compact: true,
                withCode: false,
                textAlign: TextAlign.end,
                style: context.text.labelLarge,
              ),
            ),
          ],
        ),
      );
}

class _WalletDistribution extends ConsumerWidget {
  const _WalletDistribution();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final wallets = ref.watch(walletsProvider).value ?? const <WalletView>[];
    final currency = ref.watch(primaryCurrencyProvider);

    final inCurrency = wallets
        .where((w) => w.row.currencyCode == currency && w.balance.isPositive)
        .toList()
      ..sort((a, b) => b.balance.minor.compareTo(a.balance.minor));

    if (inCurrency.isEmpty) {
      return const _NoData(message: 'Aucun solde positif à répartir.');
    }

    final total =
        inCurrency.map((w) => w.balance).reduce((a, b) => a + b);

    return FinCard(
      child: Column(
        children: [
          for (var i = 0; i < inCurrency.length; i++) ...[
            if (i > 0) Divider(color: context.c.outlineVariant),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Gap.sm),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      gradient: inCurrency[i].palette.gradient,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(inCurrency[i].icon,
                        size: 14, color: Colors.white),
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(inCurrency[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall),
                        const SizedBox(height: Gap.xs),
                        ProgressTrack(
                          value: inCurrency[i].balance.ratioTo(total),
                          color: inCurrency[i].palette.end,
                          height: 5,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Gap.md),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      AmountText(
                        inCurrency[i].balance,
                        hidden: hidden,
                        compact: true,
                        withCode: false,
                        style: context.text.labelLarge,
                      ),
                      Text(
                        MoneyFormat.percent(
                            inCurrency[i].balance.ratioTo(total)),
                        style: context.text.labelSmall,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NoData extends StatelessWidget {
  const _NoData({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => FinCard(
        padding: const EdgeInsets.all(Gap.xl),
        child: Row(
          children: [
            Icon(Icons.insights_rounded,
                size: 20, color: context.c.onSurfaceVariant),
            const SizedBox(width: Gap.md),
            Expanded(child: Text(message, style: context.text.bodyMedium)),
          ],
        ),
      );
}
