import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/enums.dart';
import '../../core/ledger/views.dart';
import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/surfaces.dart';
import '../../shared/widgets/transaction_tile.dart';
import '../../shared/widgets/wallet_card.dart';

/// The home screen (§2).
///
/// Reading order is deliberate: how much do I have → how is it moving this
/// month → where is it kept → what did I just do. The net-worth figure is
/// masked on every launch and the eye toggle governs every amount on the
/// screen at once, so revealing is a single conscious act (§2.2).
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final currency = ref.watch(primaryCurrencyProvider);
    final totals = ref.watch(totalsProvider).value ?? MoneyBag();
    final wallets = ref.watch(walletsProvider).value ?? const <WalletView>[];
    final stats = ref.watch(thisMonthStatsProvider).value;
    final previous = ref.watch(lastMonthStatsProvider).value;
    final goals = ref.watch(goalsProvider).value ?? const <GoalView>[];
    final recent = ref.watch(recentTransactionsProvider).value ?? const <TxView>[];

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(walletsProvider);
          ref.invalidate(totalsProvider);
        },
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              toolbarHeight: 64,
              title: const _Greeting(),
              actions: [
                VisibilityToggle(
                  visible: !hidden,
                  onToggle: () =>
                      ref.read(balanceVisibleProvider.notifier).toggle(),
                ),
                IconButton(
                  tooltip: 'Paramètres',
                  onPressed: () => context.push('/settings'),
                  icon: const Icon(Icons.settings_outlined),
                ),
                const SizedBox(width: Gap.sm),
              ],
            ),

            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 0),
              sliver: SliverToBoxAdapter(
                child: _NetWorthCard(
                  totals: totals,
                  primaryCurrency: currency,
                  walletCount: wallets.length,
                  hidden: hidden,
                  stats: stats,
                  onToggle: () =>
                      ref.read(balanceVisibleProvider.notifier).toggle(),
                ),
              ),
            ),

            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, 0),
              sliver: SliverToBoxAdapter(
                child: _MonthTiles(
                  stats: stats,
                  previous: previous,
                  hidden: hidden,
                  currency: currency,
                ),
              ),
            ),

            // ── Wallets ────────────────────────────────────────────────
            SliverToBoxAdapter(
              child: SectionHeader(
                'Mes portefeuilles',
                subtitle: wallets.isEmpty
                    ? null
                    : '${wallets.length} source${wallets.length > 1 ? 's' : ''} d’argent',
                actionLabel: wallets.isEmpty ? null : 'Tout voir',
                onAction: () => context.go('/wallets'),
              ),
            ),
            SliverToBoxAdapter(
              child: wallets.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
                      child: _FirstWalletPrompt(
                        onTap: () => context.push('/wallets/new'),
                      ),
                    )
                  : _WalletCarousel(wallets: wallets, hidden: hidden),
            ),

            // ── Goals ──────────────────────────────────────────────────
            if (goals.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: SectionHeader(
                  'Objectifs',
                  actionLabel: 'Tout voir',
                  onAction: () => context.push('/goals'),
                ),
              ),
              SliverToBoxAdapter(
                child: _GoalStrip(goals: goals.take(3).toList(), hidden: hidden),
              ),
            ],

            // ── Recent activity ────────────────────────────────────────
            SliverToBoxAdapter(
              child: SectionHeader(
                'Activité récente',
                actionLabel: recent.isEmpty ? null : 'Historique',
                onAction: () => context.push('/history'),
              ),
            ),
            if (recent.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
                  child: FinCard(
                    padding: const EdgeInsets.all(Gap.xl),
                    child: Row(
                      children: [
                        IconChip(Icons.receipt_long_rounded, size: 44),
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: Text(
                            wallets.isEmpty
                                ? 'Vos opérations apparaîtront ici dès votre premier portefeuille.'
                                : 'Aucune opération enregistrée pour le moment.',
                            style: context.text.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
                sliver: SliverList.separated(
                  itemCount: recent.length,
                  separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
                  itemBuilder: (_, i) => StaggeredFadeIn(
                    index: i,
                    child: TransactionTile(
                      tx: recent[i],
                      hidden: hidden,
                      onTap: () => context.push('/tx/${recent[i].id}'),
                    ),
                  ),
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: Gap.xxxl)),
          ],
        ),
      ),
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Bonjour'
        : hour < 18
            ? 'Bon après-midi'
            : 'Bonsoir';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(greeting, style: context.text.bodySmall),
        Text('FinTrack', style: context.text.titleLarge),
      ],
    );
  }
}

/// The hero card (§2.1). Tapping it anywhere toggles visibility, which is the
/// gesture people reach for first.
class _NetWorthCard extends StatelessWidget {
  const _NetWorthCard({
    required this.totals,
    required this.primaryCurrency,
    required this.walletCount,
    required this.hidden,
    required this.stats,
    required this.onToggle,
  });

  final MoneyBag totals;
  final String primaryCurrency;
  final int walletCount;
  final bool hidden;
  final PeriodStats? stats;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final multi = totals.currencyCount > 1;

    return GradientPanel(
      onTap: onToggle,
      gradient: const LinearGradient(
        colors: [Color(0xFF0B3C49), Color(0xFF0F766E), Color(0xFF115E59)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: [0, 0.55, 1],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Mon patrimoine',
                  style: context.text.titleSmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.86),
                  ),
                ),
              ),
              FinBadge(
                hidden ? 'Protégé' : 'Visible',
                icon: hidden ? Icons.lock_rounded : Icons.lock_open_rounded,
                onSurface: true,
              ),
            ],
          ),
          const SizedBox(height: Gap.md),
          MoneyBagText(
            totals,
            primaryCurrency: primaryCurrency,
            hidden: hidden,
            color: Colors.white,
            primaryStyle: context.text.displaySmall,
            secondaryColor: Colors.white.withValues(alpha: 0.78),
          ),
          const SizedBox(height: Gap.sm),
          Row(
            children: [
              Icon(Icons.wallet_rounded,
                  size: 14, color: Colors.white.withValues(alpha: 0.7)),
              const SizedBox(width: Gap.xs),
              Text(
                '$walletCount portefeuille${walletCount > 1 ? 's' : ''}'
                '${multi ? ' · ${totals.currencyCount} devises' : ''}',
                style: context.text.bodySmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
              const Spacer(),
              Icon(
                hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                size: 16,
                color: Colors.white.withValues(alpha: 0.7),
              ),
              const SizedBox(width: Gap.xs),
              Text(
                hidden ? 'Appuyer pour afficher' : 'Appuyer pour masquer',
                style: context.text.labelSmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
          if (multi) ...[
            const SizedBox(height: Gap.md),
            Container(
              padding: const EdgeInsets.all(Gap.sm),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(Radii.sm),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 14, color: Colors.white.withValues(alpha: 0.8)),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Text(
                      'Les devises sont affichées séparément, jamais additionnées.',
                      style: context.text.labelSmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: Gap.lg),
          Divider(color: Colors.white.withValues(alpha: 0.2)),
          const SizedBox(height: Gap.md),
          Row(
            children: [
              Expanded(
                child: _HeroStat(
                  label: 'Revenus du mois',
                  value: stats?.income ?? Money.zero(primaryCurrency),
                  hidden: hidden,
                  positive: true,
                ),
              ),
              Container(
                width: 1,
                height: 34,
                color: Colors.white.withValues(alpha: 0.18),
              ),
              Expanded(
                child: _HeroStat(
                  label: 'Dépenses du mois',
                  value: stats?.totalOutflow ?? Money.zero(primaryCurrency),
                  hidden: hidden,
                  positive: false,
                  alignEnd: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.label,
    required this.value,
    required this.hidden,
    required this.positive,
    this.alignEnd = false,
  });

  final String label;
  final Money value;
  final bool hidden;
  final bool positive;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment:
            alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: context.text.labelSmall?.copyWith(
              color: Colors.white.withValues(alpha: 0.66),
            ),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                positive
                    ? Icons.south_west_rounded
                    : Icons.north_east_rounded,
                size: 13,
                color: positive
                    ? FinColors.brandSoft
                    : const Color(0xFFFECDD3),
              ),
              const SizedBox(width: 3),
              AmountText(
                value,
                hidden: hidden,
                compact: true,
                withCode: true,
                style: context.text.titleSmall,
                color: Colors.white,
              ),
            ],
          ),
        ],
      );
}

/// Month-over-month tiles. A delta against last month is far more useful than
/// a bare figure, and fees get their own tile because the spec is adamant that
/// they must not disappear inside "expenses" (decision 4).
class _MonthTiles extends StatelessWidget {
  const _MonthTiles({
    required this.stats,
    required this.previous,
    required this.hidden,
    required this.currency,
  });

  final PeriodStats? stats;
  final PeriodStats? previous;
  final bool hidden;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final s = stats ?? PeriodStats.empty(currency);
    final p = previous;

    return Row(
      children: [
        Expanded(
          child: _StatTile(
            label: 'Revenus',
            value: s.income,
            previous: p?.income,
            color: context.incomeColor,
            icon: Icons.south_west_rounded,
            hidden: hidden,
            goodWhenUp: true,
          ),
        ),
        const SizedBox(width: Gap.md),
        Expanded(
          child: _StatTile(
            label: 'Dépenses',
            value: s.expense,
            previous: p?.expense,
            color: context.expenseColor,
            icon: Icons.north_east_rounded,
            hidden: hidden,
            goodWhenUp: false,
          ),
        ),
        const SizedBox(width: Gap.md),
        Expanded(
          child: _StatTile(
            label: 'Frais',
            value: s.fees,
            previous: p?.fees,
            color: context.feeColor,
            icon: Icons.bolt_rounded,
            hidden: hidden,
            goodWhenUp: false,
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.previous,
    required this.color,
    required this.icon,
    required this.hidden,
    required this.goodWhenUp,
  });

  final String label;
  final Money value;
  final Money? previous;
  final Color color;
  final IconData icon;
  final bool hidden;
  final bool goodWhenUp;

  @override
  Widget build(BuildContext context) {
    final delta = previous == null || previous!.isZero
        ? null
        : (value.minor - previous!.minor) / previous!.minor;

    return FinCard(
      padding: const EdgeInsets.all(Gap.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: Gap.xs),
              Expanded(
                child: Text(
                  label,
                  style: context.text.labelSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.sm),
          AmountText(
            value,
            hidden: hidden,
            compact: true,
            withCode: false,
            style: context.text.titleMedium,
          ),
          const SizedBox(height: 2),
          if (delta == null)
            Text('ce mois', style: context.text.labelSmall)
          else
            Row(
              children: [
                Icon(
                  delta >= 0
                      ? Icons.trending_up_rounded
                      : Icons.trending_down_rounded,
                  size: 12,
                  color: (delta >= 0) == goodWhenUp
                      ? context.incomeColor
                      : context.expenseColor,
                ),
                const SizedBox(width: 2),
                Flexible(
                  child: Text(
                    MoneyFormat.percent(delta.abs()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelSmall?.copyWith(
                      color: (delta >= 0) == goodWhenUp
                          ? context.incomeColor
                          : context.expenseColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _WalletCarousel extends StatelessWidget {
  const _WalletCarousel({required this.wallets, required this.hidden});

  final List<WalletView> wallets;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cardWidth = (width * 0.78).clamp(240.0, 340.0);

    return SizedBox(
      height: 232,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
        itemCount: wallets.length,
        separatorBuilder: (_, _) => const SizedBox(width: Gap.md),
        itemBuilder: (_, i) => StaggeredFadeIn(
          index: i,
          child: WalletCard(
            wallet: wallets[i],
            hidden: hidden,
            width: cardWidth,
            onTap: () => context.push('/wallets/${wallets[i].id}'),
          ),
        ),
      ),
    );
  }
}

class _FirstWalletPrompt extends StatelessWidget {
  const _FirstWalletPrompt({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FinCard(
        onTap: onTap,
        padding: const EdgeInsets.all(Gap.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconChip(Icons.add_card_rounded, size: 46, iconSize: 22),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Créer mon premier portefeuille',
                          style: context.text.titleSmall),
                      Text(
                        'EcoCash, Lumicash, banque, argent liquide…',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
            const SizedBox(height: Gap.lg),
            Text(
              'Un portefeuille représente un endroit réel où votre argent '
              'est conservé, avec son propriétaire et son numéro associé.',
              style: context.text.bodySmall,
            ),
          ],
        ),
      );
}

class _GoalStrip extends StatelessWidget {
  const _GoalStrip({required this.goals, required this.hidden});

  final List<GoalView> goals;
  final bool hidden;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 148,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
          itemCount: goals.length,
          separatorBuilder: (_, _) => const SizedBox(width: Gap.md),
          itemBuilder: (_, i) {
            final g = goals[i];
            return SizedBox(
              width: 248,
              child: FinCard(
                onTap: () => context.push('/goals'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            g.row.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall,
                          ),
                        ),
                        FinBadge(
                          g.status.label,
                          color: g.status == GoalStatus.reached
                              ? context.incomeColor
                              : g.palette.end,
                        ),
                      ],
                    ),
                    const Spacer(),
                    AmountText(
                      g.saved,
                      hidden: hidden,
                      compact: true,
                      style: context.text.titleLarge,
                      color: g.palette.end,
                    ),
                    Text(
                      'sur ${MoneyFormat.compact(g.target, withCode: true)}',
                      style: context.text.bodySmall,
                    ),
                    const SizedBox(height: Gap.sm),
                    ProgressTrack(value: g.progress, color: g.palette.end,
                        height: 8),
                    const SizedBox(height: Gap.xs),
                    Text(
                      '${MoneyFormat.percent(g.progress)} atteint',
                      style: context.text.labelSmall?.copyWith(
                        color: g.palette.end,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
}
