import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ledger/views.dart';
import '../../core/money/money.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/surfaces.dart';
import '../../shared/widgets/wallet_card.dart';

/// Wallet list with a search that covers every way the user might remember an
/// account: its name, its owner, the phone number behind it, the bank number,
/// or the kind of account it is (§3.3).
class WalletsPage extends ConsumerStatefulWidget {
  const WalletsPage({super.key});

  @override
  ConsumerState<WalletsPage> createState() => _WalletsPageState();
}

class _WalletsPageState extends ConsumerState<WalletsPage> {
  final _search = TextEditingController();
  String _query = '';
  bool _grouped = true;
  bool _showArchived = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final currency = ref.watch(primaryCurrencyProvider);
    final all = ref.watch(allWalletsProvider).value ?? const <WalletView>[];

    final wallets = all
        .where((w) => _showArchived || !w.row.isArchived)
        .where((w) => _matches(w, _query))
        .toList();

    final totals = MoneyBag();
    for (final w in wallets.where((w) => !w.row.isArchived)) {
      totals.add(w.balance);
    }

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            toolbarHeight: 64,
            title: const Text('Mes cartes'),
            actions: [
              VisibilityToggle(
                visible: !hidden,
                onToggle: () =>
                    ref.read(balanceVisibleProvider.notifier).toggle(),
              ),
              IconButton(
                tooltip: _grouped
                    ? 'Afficher en liste'
                    : 'Grouper par propriétaire',
                onPressed: () => setState(() => _grouped = !_grouped),
                icon: Icon(_grouped
                    ? Icons.view_agenda_outlined
                    : Icons.groups_outlined),
              ),
              PopupMenuButton<String>(
                tooltip: 'Options',
                onSelected: (v) {
                  if (v == 'archived') {
                    setState(() => _showArchived = !_showArchived);
                  } else if (v == 'persons') {
                    context.push('/persons');
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'archived',
                    child: Row(
                      children: [
                        Icon(
                          _showArchived
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                          size: 18,
                        ),
                        const SizedBox(width: Gap.md),
                        const Text('Afficher les archivés'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'persons',
                    child: Row(
                      children: [
                        Icon(Icons.groups_rounded, size: 18),
                        SizedBox(width: Gap.md),
                        Text('Gérer les propriétaires'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(width: Gap.xs),
            ],
          ),

          if (all.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.lg),
              sliver: SliverToBoxAdapter(
                child: Column(
                  children: [
                    FinCard(
                      padding: const EdgeInsets.all(Gap.lg),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                MicroLabel('Total disponible'),
                                const SizedBox(height: Gap.xs),
                                MoneyBagText(
                                  totals,
                                  primaryCurrency: currency,
                                  hidden: hidden,
                                  primaryStyle: context.text.headlineSmall,
                                ),
                              ],
                            ),
                          ),
                          IconChip(Icons.account_balance_wallet_rounded,
                              size: 46, iconSize: 22),
                        ],
                      ),
                    ),
                    const SizedBox(height: Gap.md),
                    TextField(
                      controller: _search,
                      onChanged: (v) => setState(() => _query = v),
                      decoration: InputDecoration(
                        hintText: 'Nom, propriétaire, numéro, type…',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _search.clear();
                                  setState(() => _query = '');
                                },
                              ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: Gap.lg, vertical: Gap.md),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (all.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.add_card_rounded,
                title: 'Aucun portefeuille',
                message:
                    'Chaque carte représente un endroit réel où votre argent est '
                    'conservé : Lumicash, EcoCash, une banque, de l’argent liquide '
                    'ou le compte d’une autre personne.',
                actionLabel: 'Créer un portefeuille',
                onAction: () => context.push('/wallets/new'),
              ),
            )
          else if (wallets.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.search_off_rounded,
                title: 'Aucun résultat',
                message: 'Aucun portefeuille ne correspond à « $_query ».',
              ),
            )
          else if (_grouped)
            ..._groupedSlivers(wallets, hidden)
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, 120),
              sliver: SliverList.separated(
                itemCount: wallets.length,
                separatorBuilder: (_, _) => const SizedBox(height: Gap.lg),
                itemBuilder: (_, i) => StaggeredFadeIn(
                  index: i,
                  child: WalletCard(
                    wallet: wallets[i],
                    hidden: hidden,
                    heroTag: WalletCard.heroTagFor('list', wallets[i].id),
                  onTap: () => context.push('/wallets/${wallets[i].id}',
                      extra: WalletCard.heroTagFor('list', wallets[i].id)),
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: all.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.push('/wallets/new'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Portefeuille'),
            ),
    );
  }

  /// Grouping by owner is the view that answers "whose money is this?" —
  /// the question the spec treats as central (§5).
  List<Widget> _groupedSlivers(List<WalletView> wallets, bool hidden) {
    final byOwner = <String, List<WalletView>>{};
    for (final w in wallets) {
      (byOwner[w.row.personId] ??= []).add(w);
    }

    final slivers = <Widget>[];
    var index = 0;

    for (final entry in byOwner.entries) {
      final owner = entry.value.first.owner;
      final bag = MoneyBag();
      for (final w in entry.value.where((w) => !w.row.isArchived)) {
        bag.add(w.balance);
      }

      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.md),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          owner.isSelf ? 'Mon argent' : owner.fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleMedium,
                        ),
                      ),
                      const SizedBox(width: Gap.sm),
                      Text(
                        '${entry.value.length}',
                        style: context.text.labelSmall,
                      ),
                    ],
                  ),
                ),
                MoneyBagText(
                  bag,
                  primaryCurrency: ref.watch(primaryCurrencyProvider),
                  hidden: hidden,
                  primaryStyle: context.text.titleSmall,
                  secondaryStyle: context.text.labelSmall,
                  crossAxisAlignment: CrossAxisAlignment.end,
                ),
              ],
            ),
          ),
        ),
      );

      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
          sliver: SliverList.separated(
            itemCount: entry.value.length,
            separatorBuilder: (_, _) => const SizedBox(height: Gap.lg),
            itemBuilder: (_, i) => StaggeredFadeIn(
              index: index++,
              child: WalletCard(
                wallet: entry.value[i],
                hidden: hidden,
                showOwner: false,
                heroTag: WalletCard.heroTagFor('list', entry.value[i].id),
              onTap: () => context.push('/wallets/${entry.value[i].id}',
                  extra: WalletCard.heroTagFor('list', entry.value[i].id)),
              ),
            ),
          ),
        ),
      );
    }

    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 120)));
    return slivers;
  }

  static bool _matches(WalletView w, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final hay = [
      w.name,
      w.owner.fullName,
      w.type.label,
      w.row.providerName,
      w.row.purpose,
      w.row.currencyCode,
      for (final i in w.identifiers) ...[
        i.identifierValue,
        i.accountHolderName,
        i.label,
      ],
    ].whereType<String>().join(' ').toLowerCase();
    return hay.contains(q);
  }
}
