import 'package:flutter/material.dart';

import '../analytics/analytics_service.dart';
import '../budgets/budget_service.dart';
import '../database/database.dart';
import '../database/enums.dart';
import '../debts/debt_service.dart';
import '../ledger/ledger_queries.dart';
import '../ledger/views.dart';
import '../money/money.dart';
import '../money/money_format.dart';
import '../recurring/recurring_engine.dart';

enum InsightTone { critical, warning, positive, info }

/// One observation about the user's money, phrased as something they can act
/// on rather than a statistic.
class Insight {
  const Insight({
    required this.id,
    required this.tone,
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.route,
  });

  final String id;
  final InsightTone tone;
  final IconData icon;
  final String title;
  final String body;
  final String? actionLabel;
  final String? route;
}

/// The financial assistant (V3 of §19, §11.7).
///
/// Everything is computed on the device from the local ledger — no data
/// leaves the phone. Each rule stays silent unless it has something worth
/// saying, so an empty list genuinely means "nothing needs your attention".
class InsightsEngine {
  InsightsEngine(this.db)
      : queries = LedgerQueries(db),
        analytics = AnalyticsService(db),
        budgets = BudgetService(db),
        debts = DebtService(db),
        recurring = RecurringEngine(db);

  final AppDatabase db;
  final LedgerQueries queries;
  final AnalyticsService analytics;
  final BudgetService budgets;
  final DebtService debts;
  final RecurringEngine recurring;

  /// Recomputes whenever an operation, budget, goal or debt changes.
  Stream<List<Insight>> watch({required String currencyCode}) => db
      .customSelect(
        'SELECT 1',
        readsFrom: {
          db.transactions,
          db.transactionEntries,
          db.budgets,
          db.savingsGoals,
          db.debts,
          db.debtPayments,
          db.recurringTransactions,
        },
      )
      .watch()
      .asyncMap((_) => compute(currencyCode: currencyCode));

  Future<List<Insight>> compute({
    required String currencyCode,
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    final out = <Insight>[];

    final monthStart = DateTime(at.year, at.month, 1);
    final monthEnd = DateTime(at.year, at.month + 1, 1);
    final dayOfMonth = at.day;
    final daysInMonth = monthEnd.difference(monthStart).inDays;

    // Last month over the same number of days, for a fair comparison.
    final prevStart = DateTime(at.year, at.month - 1, 1);
    final prevSameDay = DateTime(at.year, at.month - 1, dayOfMonth + 1);
    final prevCutoff =
        prevSameDay.isAfter(monthStart) ? monthStart : prevSameDay;

    final month = await queries
        .watchPeriodStats(
            currencyCode: currencyCode, from: monthStart, to: monthEnd)
        .first;

    // ── 1. Savings rate ────────────────────────────────────────────────
    if (month.income.isPositive) {
      final rate = month.net.minor / month.income.minor;
      if (rate >= 0.2) {
        out.add(Insight(
          id: 'savings-good',
          tone: InsightTone.positive,
          icon: Icons.savings_rounded,
          title: 'Vous épargnez ${MoneyFormat.percent(rate)} de vos revenus',
          body: 'Ce mois-ci, ${MoneyFormat.amount(month.net)} restent après '
              'dépenses et frais. Au-delà de 20 %, c’est un rythme solide.',
          actionLabel: 'Placer vers un objectif',
          route: '/goals',
        ));
      } else if (month.net.isNegative) {
        out.add(Insight(
          id: 'savings-negative',
          tone: InsightTone.warning,
          icon: Icons.trending_down_rounded,
          title: 'Vos sorties dépassent vos revenus',
          body: 'Ce mois-ci, vous avez puisé ${MoneyFormat.amount(month.net.abs)} '
              'dans vos réserves. Regardez les catégories qui ont le plus pesé.',
          actionLabel: 'Voir les rapports',
          route: '/reports',
        ));
      }
    }

    // ── 2. Fees ────────────────────────────────────────────────────────
    if (month.fees.isPositive) {
      final share = month.expense.isZero
          ? 1.0
          : month.fees.minor / month.expense.minor;
      final byWallet = await analytics.feesByWallet(
          currencyCode: currencyCode, from: monthStart, to: monthEnd);
      final worst = byWallet.isEmpty ? null : byWallet.first;

      if (share >= 0.03 || month.fees.minor >= 10000) {
        out.add(Insight(
          id: 'fees-heavy',
          tone: InsightTone.warning,
          icon: Icons.bolt_rounded,
          title: 'Les frais vous ont coûté ${MoneyFormat.amount(month.fees)}',
          body: [
            'Soit ${MoneyFormat.percent(share, digits: 1)} de vos dépenses ce mois-ci.',
            if (worst != null && worst.operations > 1)
              '${worst.walletName} concentre ${MoneyFormat.amount(worst.fees)} '
                  'sur ${worst.operations} opérations : regrouper vos retraits '
                  'réduirait ce coût.',
          ].join(' '),
          actionLabel: 'Analyser les frais',
          route: '/analytics',
        ));
      }
    }

    // ── 3. Category spike vs the same point last month ────────────────
    final nowCats = await queries
        .watchCategoryBreakdown(
            currencyCode: currencyCode, from: monthStart, to: at)
        .first;
    final prevCats = await queries
        .watchCategoryBreakdown(
            currencyCode: currencyCode, from: prevStart, to: prevCutoff)
        .first;
    final prevById = {for (final c in prevCats) c.categoryId: c.amount};
    CategorySlice? spike;
    double spikeRatio = 0;
    for (final c in nowCats) {
      final before = prevById[c.categoryId];
      if (before == null || before.isZero) continue;
      final ratio = c.amount.minor / before.minor;
      final weight = month.expense.isZero
          ? 0
          : c.amount.minor / month.expense.minor;
      if (ratio >= 1.3 && weight >= 0.1 && ratio > spikeRatio) {
        spike = c;
        spikeRatio = ratio;
      }
    }
    if (spike != null) {
      out.add(Insight(
        id: 'category-spike',
        tone: InsightTone.info,
        icon: Icons.trending_up_rounded,
        title: '${spike.name} : +${MoneyFormat.percent(spikeRatio - 1)}',
        body: 'Vous avez déjà dépensé ${MoneyFormat.amount(spike.amount)} '
            'en ${spike.name.toLowerCase()}, contre '
            '${MoneyFormat.amount(prevById[spike.categoryId]!)} à la même '
            'date le mois dernier.',
        actionLabel: 'Créer un budget',
        route: '/budgets',
      ));
    }

    // ── 4. Unusual expense ─────────────────────────────────────────────
    final history = await analytics.expenseAmounts(
      currencyCode: currencyCode,
      from: at.subtract(const Duration(days: 90)),
      to: at,
    );
    if (history.length >= 6) {
      final sorted = history.map((e) => e.amount.minor).toList()..sort();
      final median = sorted[sorted.length ~/ 2];
      final thisMonth =
          history.where((e) => !e.date.isBefore(monthStart)).toList()
            ..sort((a, b) => b.amount.minor.compareTo(a.amount.minor));
      if (thisMonth.isNotEmpty &&
          median > 0 &&
          thisMonth.first.amount.minor >= median * 4) {
        final big = thisMonth.first;
        out.add(Insight(
          id: 'unusual-${big.id}',
          tone: InsightTone.info,
          icon: Icons.priority_high_rounded,
          title: 'Dépense inhabituelle : ${big.title}',
          body: '${MoneyFormat.amount(big.amount)}, soit '
              '${(big.amount.minor / median).toStringAsFixed(0)} fois votre '
              'dépense habituelle. Vérifiez qu’elle est correcte.',
          actionLabel: 'Voir l’opération',
          route: '/tx/${big.id}',
        ));
      }
    }

    // ── 5. Budgets ─────────────────────────────────────────────────────
    for (final b in await budgets.computeAll(now: at)) {
      if (b.row.currencyCode != currencyCode) continue;
      if (b.ratio >= 1) {
        out.add(Insight(
          id: 'budget-over-${b.row.id}',
          tone: InsightTone.critical,
          icon: Icons.report_rounded,
          title: 'Budget « ${b.row.name} » dépassé',
          body: '${MoneyFormat.amount(b.spent)} dépensés pour une limite de '
              '${MoneyFormat.amount(b.limit)}.',
          actionLabel: 'Voir le budget',
          route: '/budgets',
        ));
      } else if (b.projected > b.limit && b.elapsedShare > 0.2) {
        out.add(Insight(
          id: 'budget-pace-${b.row.id}',
          tone: InsightTone.warning,
          icon: Icons.speed_rounded,
          title: '« ${b.row.name} » : rythme trop rapide',
          body: 'À ce rythme, vous atteindrez ${MoneyFormat.amount(b.projected)} '
              'pour ${MoneyFormat.amount(b.limit)} prévus. '
              '${b.dailyAllowance == null ? '' : 'Limitez-vous à ${MoneyFormat.amount(b.dailyAllowance!)} par jour.'}',
          actionLabel: 'Voir le budget',
          route: '/budgets',
        ));
      }
    }

    // ── 6. Goals ───────────────────────────────────────────────────────
    final goals = await queries.watchGoals().first;
    final last3 = await Future.wait([
      for (var i = 1; i <= 3; i++)
        queries
            .watchPeriodStats(
              currencyCode: currencyCode,
              from: DateTime(at.year, at.month - i, 1),
              to: DateTime(at.year, at.month - i + 1, 1),
            )
            .first,
    ]);
    final avgNet = last3.fold(0, (s, p) => s + p.net.minor) ~/ 3;
    for (final g in goals) {
      if (g.row.currencyCode != currencyCode) continue;
      if (g.status == GoalStatus.reached) {
        out.add(Insight(
          id: 'goal-reached-${g.row.id}',
          tone: InsightTone.positive,
          icon: Icons.emoji_events_rounded,
          title: 'Objectif atteint : ${g.row.name}',
          body: 'Vous avez réuni ${MoneyFormat.amount(g.saved)}. Bravo.',
          actionLabel: 'Voir',
          route: '/goals',
        ));
        continue;
      }
      final effort = g.monthlyEffort;
      if (effort != null && avgNet > 0 && effort.minor > avgNet) {
        out.add(Insight(
          id: 'goal-pace-${g.row.id}',
          tone: InsightTone.warning,
          icon: Icons.flag_rounded,
          title: '${g.row.name} : échéance difficile',
          body: 'Il faudrait ${MoneyFormat.amount(effort)} par mois ; vous '
              'épargnez en moyenne ${MoneyFormat.amount(Money(avgNet, currencyCode))}. '
              'Repoussez l’échéance ou augmentez l’effort.',
          actionLabel: 'Ajuster',
          route: '/goals',
        ));
      }
    }

    // ── 7. Debts ───────────────────────────────────────────────────────
    for (final d in await debts.watchDebts().first) {
      if (d.isSettled || d.daysLeft == null) continue;
      if (d.isOverdue) {
        out.add(Insight(
          id: 'debt-overdue-${d.row.id}',
          tone: InsightTone.critical,
          icon: Icons.event_busy_rounded,
          title: d.direction == DebtDirection.iOwe
              ? 'Vous devez ${MoneyFormat.amount(d.remaining)} à ${d.person.fullName}'
              : '${d.person.fullName} vous doit ${MoneyFormat.amount(d.remaining)}',
          body: 'Échéance dépassée de ${-d.daysLeft!} jour${-d.daysLeft! > 1 ? 's' : ''}.',
          actionLabel: 'Voir',
          route: '/debts',
        ));
      } else if (d.daysLeft! <= 7) {
        out.add(Insight(
          id: 'debt-soon-${d.row.id}',
          tone: InsightTone.info,
          icon: Icons.event_rounded,
          title: 'Échéance proche : ${d.person.fullName}',
          body: '${MoneyFormat.amount(d.remaining)} '
              '${d.direction == DebtDirection.iOwe ? 'à rembourser' : 'à recevoir'} '
              '${d.daysLeft == 0 ? 'aujourd’hui' : 'dans ${d.daysLeft} jour${d.daysLeft! > 1 ? 's' : ''}'}.',
          actionLabel: 'Voir',
          route: '/debts',
        ));
      }
    }

    // ── 8. Recurring operations awaiting confirmation ──────────────────
    final due = await recurring.dueForConfirmation(now: at);
    if (due.isNotEmpty) {
      out.add(Insight(
        id: 'recurring-due',
        tone: InsightTone.info,
        icon: Icons.event_repeat_rounded,
        title: '${due.length} opération${due.length > 1 ? 's' : ''} récurrente${due.length > 1 ? 's' : ''} à confirmer',
        body: due.take(3).map((r) => r.name).join(', '),
        actionLabel: 'Confirmer',
        route: '/recurring',
      ));
    }

    // ── 9. Idle money ──────────────────────────────────────────────────
    final idle = await analytics.idleWallets(now: at);
    if (idle.isNotEmpty) {
      final w = idle.first.wallet;
      out.add(Insight(
        id: 'idle-${w.id}',
        tone: InsightTone.info,
        icon: Icons.hourglass_bottom_rounded,
        title: 'Argent dormant sur ${w.name}',
        body: '${MoneyFormat.amount(Money(w.cachedBalanceMinor, w.currencyCode))} '
            'n’a pas bougé depuis plus de deux mois. Un objectif '
            'd’épargne pourrait lui donner un rôle.',
        actionLabel: 'Créer un objectif',
        route: '/goals',
      ));
    }

    // ── 10. End-of-month projection ────────────────────────────────────
    if (dayOfMonth >= 7 && month.totalOutflow.isPositive) {
      final projected = Money(
        (month.totalOutflow.minor / dayOfMonth * daysInMonth).round(),
        currencyCode,
      );
      final last = last3.first.totalOutflow;
      if (last.isPositive && projected.minor > last.minor * 1.15) {
        out.add(Insight(
          id: 'projection',
          tone: InsightTone.warning,
          icon: Icons.insights_rounded,
          title: 'Fin de mois estimée : ${MoneyFormat.compact(projected, withCode: true)} de sorties',
          body: 'C’est ${MoneyFormat.percent(projected.minor / last.minor - 1)} '
              'de plus que le mois dernier (${MoneyFormat.compact(last, withCode: true)}).',
          actionLabel: 'Voir les rapports',
          route: '/reports',
        ));
      }
    }

    // ── 11. Weekday habit ──────────────────────────────────────────────
    final week = await analytics.spendingByWeekday(
      currencyCode: currencyCode,
      from: at.subtract(const Duration(days: 90)),
      to: at,
    );
    final weekTotal = week.fold(0, (s, m) => s + m.minor);
    if (weekTotal > 0) {
      var maxIdx = 0;
      for (var i = 1; i < 7; i++) {
        if (week[i].minor > week[maxIdx].minor) maxIdx = i;
      }
      final share = week[maxIdx].minor / weekTotal;
      if (share >= 0.3) {
        const days = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
        out.add(Insight(
          id: 'weekday',
          tone: InsightTone.info,
          icon: Icons.calendar_view_week_rounded,
          title: 'Le ${days[maxIdx]} pèse lourd',
          body: '${MoneyFormat.percent(share)} de vos dépenses des trois '
              'derniers mois tombent un ${days[maxIdx]}.',
          actionLabel: 'Analyses',
          route: '/analytics',
        ));
      }
    }

    out.sort((a, b) => a.tone.index.compareTo(b.tone.index));
    return out;
  }
}
