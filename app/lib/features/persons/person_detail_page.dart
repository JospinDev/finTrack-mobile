import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/database.dart';
import '../../core/ledger/views.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/pickers.dart';
import '../../shared/widgets/surfaces.dart';
import '../../shared/widgets/transaction_tile.dart';
import '../../shared/widgets/wallet_card.dart';
import 'person_form_sheet.dart';

/// One person's financial situation (§5): their wallets, their money split by
/// currency, and their operations.
class PersonDetailPage extends ConsumerWidget {
  const PersonDetailPage({super.key, required this.personId});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final currency = ref.watch(primaryCurrencyProvider);
    final people = ref.watch(personViewsProvider).value ?? const <PersonView>[];
    final person = people.where((p) => p.id == personId).firstOrNull;
    final txs =
        ref.watch(personTransactionsProvider(personId)).value ?? const <TxView>[];

    if (person == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.person_off_rounded,
          title: 'Personne introuvable',
          message: 'Cette fiche n’existe plus.',
        ),
      );
    }

    final palette = FinColors.paletteById(person.row.colorId);
    final active = person.wallets.where((w) => !w.row.isArchived).toList();
    final archived = person.wallets.where((w) => w.row.isArchived).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(person.row.fullName),
        actions: [
          VisibilityToggle(
            visible: !hidden,
            onToggle: () => ref.read(balanceVisibleProvider.notifier).toggle(),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'edit') {
                await showPersonFormSheet(context, ref,
                    existing: person.row);
              } else if (v == 'archive') {
                await _archive(context, ref, person);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'edit',
                child: Row(children: [
                  Icon(Icons.edit_outlined, size: 18),
                  SizedBox(width: Gap.md),
                  Text('Modifier'),
                ]),
              ),
              if (!person.row.isSelf)
                PopupMenuItem(
                  value: 'archive',
                  enabled: active.isEmpty,
                  child: Row(children: [
                    const Icon(Icons.archive_outlined, size: 18),
                    const SizedBox(width: Gap.md),
                    Text(active.isEmpty
                        ? 'Archiver'
                        : 'Archiver (portefeuilles actifs)'),
                  ]),
                ),
            ],
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Gap.xxxl),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
            child: GradientPanel(
              gradient: palette.gradient,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.3)),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          initialsOf(person.row.fullName),
                          style: context.text.titleMedium
                              ?.copyWith(color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: Gap.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              person.row.fullName,
                              style: context.text.titleMedium
                                  ?.copyWith(color: Colors.white),
                            ),
                            if (person.row.relation?.isNotEmpty == true)
                              Text(
                                person.row.relation!,
                                style: context.text.bodySmall?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.78),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (person.row.isSelf)
                        const FinBadge('Moi', onSurface: true),
                    ],
                  ),
                  const SizedBox(height: Gap.xl),
                  MicroLabel('Total détenu',
                      color: Colors.white.withValues(alpha: 0.66)),
                  const SizedBox(height: Gap.xs),
                  MoneyBagText(
                    person.totals,
                    primaryCurrency: currency,
                    hidden: hidden,
                    color: Colors.white,
                    primaryStyle: context.text.headlineLarge,
                    secondaryColor: Colors.white.withValues(alpha: 0.78),
                  ),
                  if (person.row.phone?.isNotEmpty == true) ...[
                    const SizedBox(height: Gap.lg),
                    Divider(color: Colors.white.withValues(alpha: 0.22)),
                    const SizedBox(height: Gap.sm),
                    Row(
                      children: [
                        Icon(Icons.phone_rounded,
                            size: 14,
                            color: Colors.white.withValues(alpha: 0.7)),
                        const SizedBox(width: Gap.sm),
                        Text(
                          person.row.phone!,
                          style: context.text.labelLarge
                              ?.copyWith(color: Colors.white),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Per-currency breakdown, because a total across currencies would
          // be meaningless (decision 6).
          if (person.totals.currencyCount > 1) ...[
            const SectionHeader('Répartition par devise'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: FinCard(
                child: Column(
                  children: [
                    for (final m in person.totals.entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 50,
                              child: Text(m.currencyCode,
                                  style: context.text.labelLarge
                                      ?.copyWith(color: context.c.primary)),
                            ),
                            Expanded(
                              child: Text(m.currency.name,
                                  style: context.text.bodyMedium),
                            ),
                            AmountText(m,
                                hidden: hidden,
                                withCode: false,
                                style: context.text.labelLarge),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],

          SectionHeader(
            'Portefeuilles',
            subtitle: active.isEmpty
                ? 'Aucun portefeuille actif'
                : '${active.length} actif${active.length > 1 ? 's' : ''}'
                    '${archived.isEmpty ? '' : ' · ${archived.length} archivé'}',
            actionLabel: 'Ajouter',
            onAction: () => context.push('/wallets/new'),
          ),
          if (active.isEmpty && archived.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: FinCard(
                onTap: () => context.push('/wallets/new'),
                child: Row(
                  children: [
                    IconChip(Icons.add_card_rounded, size: 44),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Text(
                        'Créer un portefeuille pour ${person.row.fullName}',
                        style: context.text.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            for (var i = 0; i < [...active, ...archived].length; i++)
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
                child: WalletTile(
                  wallet: [...active, ...archived][i],
                  hidden: hidden,
                  onTap: () => context
                      .push('/wallets/${[...active, ...archived][i].id}'),
                ),
              ),

          SectionHeader(
            'Opérations',
            subtitle: txs.isEmpty ? null : '${txs.length} enregistrée${txs.length > 1 ? 's' : ''}',
          ),
          if (txs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: FinCard(
                child: Text('Aucune opération pour cette personne.',
                    style: context.text.bodyMedium),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: Column(
                children: buildGroupedTransactions(
                  items: txs.take(30).toList(),
                  hidden: hidden,
                  onTap: (tx) => context.push('/tx/${tx.id}'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _archive(
    BuildContext context,
    WidgetRef ref,
    PersonView person,
  ) async {
    final db = ref.read(databaseProvider);
    await (db.update(db.persons)..where((p) => p.id.equals(person.id))).write(
      PersonsCompanion(
        isArchived: const Value(true),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await db.logAudit(
      entity: 'person',
      entityId: person.id,
      action: 'archive',
    );
    if (context.mounted) Navigator.of(context).pop();
  }
}
