import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ledger/views.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/pickers.dart';
import '../../shared/widgets/surfaces.dart';
import 'person_form_sheet.dart';

/// Who owns what (§5).
///
/// The screen's one job is to keep separate pots separate: my money is shown
/// apart from money that happens to sit in accounts I manage for others, and
/// each person's total is broken down per currency.
class PersonsPage extends ConsumerWidget {
  const PersonsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final currency = ref.watch(primaryCurrencyProvider);
    final people = ref.watch(personViewsProvider).value ?? const <PersonView>[];

    final me = people.where((p) => p.row.isSelf).toList();
    final others = people.where((p) => !p.row.isSelf).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Propriétaires'),
        actions: [
          VisibilityToggle(
            visible: !hidden,
            onToggle: () => ref.read(balanceVisibleProvider.notifier).toggle(),
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 110),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 0),
            child: FinCard(
              color: context.c.surfaceContainerHighest,
              border: false,
              child: Row(
                children: [
                  Icon(Icons.shield_outlined,
                      size: 18, color: context.c.onSurfaceVariant),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text(
                      'Les sommes de chaque personne restent identifiables. '
                      'Votre patrimoine n’est jamais confondu avec les fonds '
                      'que vous gardez pour d’autres.',
                      style: context.text.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (me.isNotEmpty) ...[
            const SectionHeader('Mon patrimoine'),
            for (final p in me)
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.md),
                child: _PersonCard(
                  person: p,
                  hidden: hidden,
                  currency: currency,
                ),
              ),
          ],

          SectionHeader(
            'Autres personnes',
            subtitle: others.isEmpty
                ? 'Enregistrez les personnes dont vous gérez l’argent.'
                : '${others.length} personne${others.length > 1 ? 's' : ''}',
          ),
          if (others.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              child: FinCard(
                onTap: () => showPersonFormSheet(context, ref),
                child: Row(
                  children: [
                    IconChip(Icons.person_add_rounded, size: 44),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Text(
                        'Ajouter une personne (frère, sœur, parent, associé…)',
                        style: context.text.bodyMedium,
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
              ),
            )
          else
            for (var i = 0; i < others.length; i++)
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.md),
                child: StaggeredFadeIn(
                  index: i,
                  child: _PersonCard(
                    person: others[i],
                    hidden: hidden,
                    currency: currency,
                  ),
                ),
              ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showPersonFormSheet(context, ref),
        icon: const Icon(Icons.person_add_rounded),
        label: const Text('Personne'),
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.person,
    required this.hidden,
    required this.currency,
  });

  final PersonView person;
  final bool hidden;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final palette = FinColors.paletteById(person.row.colorId);
    final active = person.wallets.where((w) => !w.row.isArchived).toList();

    return FinCard(
      onTap: () => context.push('/persons/${person.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: palette.gradient,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  initialsOf(person.row.fullName),
                  style: context.text.titleSmall
                      ?.copyWith(color: Colors.white, fontSize: 15),
                ),
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            person.row.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall,
                          ),
                        ),
                        if (person.row.isSelf) ...[
                          const SizedBox(width: Gap.sm),
                          const FinBadge('Moi'),
                        ],
                      ],
                    ),
                    Text(
                      [
                        if (person.row.relation?.isNotEmpty == true)
                          person.row.relation!,
                        '${active.length} portefeuille${active.length > 1 ? 's' : ''}',
                      ].join(' · '),
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: context.c.onSurfaceVariant),
            ],
          ),
          const SizedBox(height: Gap.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MicroLabel('Total détenu'),
                    const SizedBox(height: 2),
                    MoneyBagText(
                      person.totals,
                      primaryCurrency: currency,
                      hidden: hidden,
                      primaryStyle: context.text.titleLarge,
                      secondaryStyle: context.text.labelMedium,
                    ),
                  ],
                ),
              ),
              if (active.isNotEmpty)
                SizedBox(
                  height: 28,
                  width: (active.length.clamp(1, 4) * 18) + 10,
                  child: Stack(
                    children: [
                      for (var i = active.length.clamp(0, 4) - 1; i >= 0; i--)
                        Positioned(
                          left: i * 18,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              gradient: active[i].palette.gradient,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                  color: context.c.surface, width: 2),
                            ),
                            child: Icon(active[i].icon,
                                size: 12, color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
