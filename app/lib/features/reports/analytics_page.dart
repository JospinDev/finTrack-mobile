import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_service.dart';
import '../../core/database/enums.dart';
import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/feature_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/form_fields.dart';
import '../../shared/widgets/surfaces.dart';

/// Advanced analytics (V3): how wealth moves over a year, when the money goes
/// out, and what transacting really costs per wallet.
class AnalyticsPage extends ConsumerWidget {
  const AnalyticsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final currency = ref.watch(primaryCurrencyProvider);
    final netWorth = ref.watch(netWorthSeriesProvider).value;
    final weekday = ref.watch(weekdaySpendingProvider).value;
    final fees = ref.watch(feeCostsProvider).value ?? const <WalletFeeCost>[];
    final top = ref.watch(topCounterpartiesProvider).value ?? const [];
    final range = ref.watch(reportRangeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Analyses avancées'),
        actions: [
          VisibilityToggle(
            visible: !hidden,
            onToggle: () => ref.read(balanceVisibleProvider.notifier).toggle(),
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.xxxl),
        children: [
          // ── Net worth ────────────────────────────────────────────────
          const SectionHeader(
            'Évolution du patrimoine',
            subtitle: 'Solde total en fin de mois, sur 12 mois',
            padding: EdgeInsets.only(bottom: Gap.md),
          ),
          if (netWorth == null)
            const _Loading()
          else
            _NetWorthChart(points: netWorth, hidden: hidden, currency: currency),

          // ── Weekday ──────────────────────────────────────────────────
          const SectionHeader(
            'Quand dépensez-vous ?',
            subtitle: 'Répartition par jour, 90 derniers jours',
            padding: EdgeInsets.only(top: Gap.xxl, bottom: Gap.md),
          ),
          if (weekday == null)
            const _Loading()
          else
            _WeekdayBars(values: weekday, hidden: hidden),

          // ── Fees per wallet ──────────────────────────────────────────
          SectionHeader(
            'Le vrai coût des frais',
            subtitle: 'Par portefeuille · ${range.label.toLowerCase()}',
            padding: const EdgeInsets.only(top: Gap.xxl, bottom: Gap.md),
          ),
          SegmentedChoice<ReportRange>(
            values: const [ReportRange.month, ReportRange.year, ReportRange.all],
            selected: range == ReportRange.week || range == ReportRange.day
                ? ReportRange.month
                : range,
            labelOf: (r) => r.label,
            onChanged: (r) => ref.read(reportRangeProvider.notifier).set(r),
          ),
          const SizedBox(height: Gap.md),
          if (fees.isEmpty)
            FinCard(
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded,
                      color: context.incomeColor, size: 20),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text('Aucun frais sur cette période.',
                        style: context.text.bodyMedium),
                  ),
                ],
              ),
            )
          else
            FinCard(
              child: Column(
                children: [
                  for (var i = 0; i < fees.length; i++) ...[
                    if (i > 0) Divider(color: context.c.outlineVariant),
                    _FeeRow(cost: fees[i], hidden: hidden),
                  ],
                ],
              ),
            ),

          // ── Counterparties ───────────────────────────────────────────
          if (top.isNotEmpty) ...[
            const SectionHeader(
              'Où va votre argent',
              subtitle: 'Commerçants et personnes les plus payés',
              padding: EdgeInsets.only(top: Gap.xxl, bottom: Gap.md),
            ),
            FinCard(
              child: Column(
                children: [
                  for (var i = 0; i < top.length; i++) ...[
                    if (i > 0) Divider(color: context.c.outlineVariant),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 15,
                            backgroundColor: FinColors
                                .categorical[i % FinColors.categorical.length]
                                .withValues(alpha: 0.16),
                            child: Text(
                              '${i + 1}',
                              style: context.text.labelMedium?.copyWith(
                                color: FinColors.categorical[
                                    i % FinColors.categorical.length],
                              ),
                            ),
                          ),
                          const SizedBox(width: Gap.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(top[i].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.titleSmall),
                                Text(
                                    '${top[i].count} paiement${top[i].count > 1 ? 's' : ''}',
                                    style: context.text.bodySmall),
                              ],
                            ),
                          ),
                          AmountText(top[i].total,
                              hidden: hidden, style: context.text.labelLarge),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const FinCard(
        child: SizedBox(
          height: 120,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
        ),
      );
}

class _NetWorthChart extends StatelessWidget {
  const _NetWorthChart({
    required this.points,
    required this.hidden,
    required this.currency,
  });

  final List<NetWorthPoint> points;
  final bool hidden;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final values = points.map((p) => p.value.minor.toDouble()).toList();
    final maxV = values.reduce((a, b) => a > b ? a : b);
    final minV = values.reduce((a, b) => a < b ? a : b);
    final span = (maxV - minV).abs() < 1 ? (maxV.abs() + 1) : (maxV - minV);
    final first = points.first.value;
    final last = points.last.value;
    final change = last - first;
    final color =
        change.isNegative ? context.expenseColor : context.c.primary;

    return FinCard(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.lg, Gap.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AmountText(last,
                    hidden: hidden, style: context.text.headlineSmall),
              ),
              FinBadge(
                '${change.isNegative ? '' : '+'}${hidden ? MoneyFormat.masked : MoneyFormat.compact(change, withCode: true)}',
                color: color,
                icon: change.isNegative
                    ? Icons.trending_down_rounded
                    : Icons.trending_up_rounded,
              ),
            ],
          ),
          Text('sur 12 mois', style: context.text.bodySmall),
          const SizedBox(height: Gap.lg),
          SizedBox(
            height: 170,
            child: LineChart(
              LineChartData(
                minY: minV - span * 0.15,
                maxY: maxV + span * 0.15,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 2,
                      reservedSize: 24,
                      getTitlesWidget: (v, _) {
                        final i = v.round();
                        if (i < 0 || i >= points.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: Gap.xs),
                          child: Text(points[i].label,
                              style: context.text.labelSmall),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => context.c.inverseSurface,
                    getTooltipItems: (spots) => [
                      for (final s in spots)
                        LineTooltipItem(
                          '${points[s.x.round()].label}\n'
                          '${hidden ? MoneyFormat.masked : MoneyFormat.compact(points[s.x.round()].value, withCode: true)}',
                          TextStyle(
                            color: context.c.onInverseSurface,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < values.length; i++)
                        FlSpot(i.toDouble(), values[i]),
                    ],
                    isCurved: true,
                    preventCurveOverShooting: true,
                    color: color,
                    barWidth: 3,
                    dotData: FlDotData(
                      show: true,
                      checkToShowDot: (s, _) => s.x == values.length - 1,
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          color.withValues(alpha: 0.28),
                          color.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekdayBars extends StatelessWidget {
  const _WeekdayBars({required this.values, required this.hidden});

  final List<Money> values;
  final bool hidden;

  static const _days = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];

  @override
  Widget build(BuildContext context) {
    final total = values.fold(0, (s, m) => s + m.minor);
    final maxV = values.fold(0, (m, v) => v.minor > m ? v.minor : m);

    if (total == 0) {
      return FinCard(
        child: Text('Pas encore de dépenses sur cette période.',
            style: context.text.bodyMedium),
      );
    }

    return FinCard(
      child: SizedBox(
        height: 150,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        MoneyFormat.percent(values[i].minor / total),
                        style: context.text.labelSmall?.copyWith(
                          fontWeight: values[i].minor == maxV
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: values[i].minor == maxV
                              ? context.c.primary
                              : null,
                        ),
                      ),
                      const SizedBox(height: Gap.xs),
                      Flexible(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(
                              begin: 0,
                              end: maxV == 0 ? 0 : values[i].minor / maxV),
                          duration: Duration(milliseconds: 500 + i * 60),
                          curve: Curves.easeOutBack,
                          builder: (_, v, _) => FractionallySizedBox(
                            heightFactor: v.clamp(0.04, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: values[i].minor == maxV
                                      ? [context.c.primary, context.c.secondary]
                                      : [
                                          context.c.primary.withValues(alpha: 0.25),
                                          context.c.primary.withValues(alpha: 0.4),
                                        ],
                                ),
                                borderRadius: BorderRadius.circular(Radii.sm),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: Gap.sm),
                      Text(_days[i], style: context.text.labelSmall),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FeeRow extends StatelessWidget {
  const _FeeRow({required this.cost, required this.hidden});

  final WalletFeeCost cost;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final palette = FinColors.paletteById(cost.paletteId);
    final heavy = cost.rate >= 0.02;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.sm),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: palette.gradient,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 17),
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cost.walletName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall),
                Text(
                  '${cost.operations} opération${cost.operations > 1 ? 's' : ''} '
                  '· ${hidden ? MoneyFormat.masked : MoneyFormat.amount(cost.averagePerOperation)} en moyenne',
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
              AmountText(cost.fees,
                  hidden: hidden,
                  semantic: AmountSemantic.fee,
                  style: context.text.labelLarge),
              if (!cost.moved.isZero)
                Text(
                  '${MoneyFormat.percent(cost.rate, digits: 1)} du montant',
                  style: context.text.labelSmall?.copyWith(
                    color: heavy ? context.feeColor : null,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
