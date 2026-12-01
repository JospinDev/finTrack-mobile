import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ledger/views.dart';
import '../../core/money/money.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/amount_text.dart';
import '../../shared/widgets/pickers.dart';
import '../../shared/widgets/surfaces.dart';

/// The fourth tab: a hub rather than a settings dump.
///
/// It leads with who the user is and what they hold, then groups the places
/// they actually go — people, goals, backup, security — and keeps genuine
/// preferences one level down.
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = !ref.watch(balanceVisibleProvider);
    final currency = ref.watch(primaryCurrencyProvider);
    final people = ref.watch(personViewsProvider).value ?? const <PersonView>[];
    final wallets = ref.watch(walletsProvider).value ?? const <WalletView>[];
    final goals = ref.watch(goalsProvider).value ?? const <GoalView>[];
    final myTotals = ref.watch(myTotalsProvider).value ?? MoneyBag();
    final settings = ref.watch(settingsValueProvider);

    final me = people.where((p) => p.row.isSelf).firstOrNull;
    final others = people.where((p) => !p.row.isSelf).length;

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.only(bottom: Gap.xxxl),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xxl, Gap.xl, 0),
            child: GradientPanel(
              gradient: const LinearGradient(
                colors: [Color(0xFF312E81), Color(0xFF4F46E5)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.3)),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          me == null ? '?' : initialsOf(me.row.fullName),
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
                              me?.row.fullName ?? 'Moi-même',
                              style: context.text.titleMedium
                                  ?.copyWith(color: Colors.white),
                            ),
                            Text(
                              '${wallets.length} portefeuille${wallets.length > 1 ? 's' : ''}'
                              '${others > 0 ? ' · $others autre${others > 1 ? 's' : ''} personne${others > 1 ? 's' : ''}' : ''}',
                              style: context.text.bodySmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
                      ),
                      VisibilityToggle(
                        visible: !hidden,
                        onToggle: () => ref
                            .read(balanceVisibleProvider.notifier)
                            .toggle(),
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.xl),
                  MicroLabel('Mon patrimoine personnel',
                      color: Colors.white.withValues(alpha: 0.66)),
                  const SizedBox(height: Gap.xs),
                  MoneyBagText(
                    myTotals,
                    primaryCurrency: currency,
                    hidden: hidden,
                    color: Colors.white,
                    primaryStyle: context.text.headlineLarge,
                    secondaryColor: Colors.white.withValues(alpha: 0.78),
                  ),
                ],
              ),
            ),
          ),

          const SectionHeader('Organisation'),
          _group(context, [
            _Entry(
              icon: Icons.groups_rounded,
              color: FinColors.brand,
              title: 'Propriétaires',
              subtitle: '${people.length} personne${people.length > 1 ? 's' : ''} enregistrée${people.length > 1 ? 's' : ''}',
              onTap: () => context.push('/persons'),
            ),
            _Entry(
              icon: Icons.flag_rounded,
              color: FinColors.income,
              title: 'Objectifs d’épargne',
              subtitle: goals.isEmpty
                  ? 'Aucun objectif'
                  : '${goals.length} objectif${goals.length > 1 ? 's' : ''}',
              onTap: () => context.push('/goals'),
            ),
            _Entry(
              icon: Icons.receipt_long_rounded,
              color: FinColors.accent,
              title: 'Historique complet',
              subtitle: 'Toutes les opérations, avec filtres',
              onTap: () => context.push('/history'),
            ),
          ]),

          const SectionHeader('Planification'),
          _group(context, [
            _Entry(
              icon: Icons.donut_large_rounded,
              color: FinColors.accent,
              title: 'Budgets',
              subtitle: 'Limites et alertes à 70, 90 et 100 %',
              onTap: () => context.push('/budgets'),
            ),
            _Entry(
              icon: Icons.handshake_rounded,
              color: FinColors.transfer,
              title: 'Dettes et prêts',
              subtitle: 'Argent prêté, emprunté, remboursements',
              onTap: () => context.push('/debts'),
            ),
            _Entry(
              icon: Icons.event_repeat_rounded,
              color: FinColors.fee,
              title: 'Opérations récurrentes',
              subtitle: 'Loyer, abonnements, frais bancaires mensuels',
              onTap: () => context.push('/recurring'),
            ),
          ]),

          const SectionHeader('Intelligence'),
          _group(context, [
            _Entry(
              icon: Icons.auto_awesome_rounded,
              color: FinColors.accent,
              title: 'Assistant financier',
              subtitle: 'Habitudes, frais excessifs, possibilités d’épargne',
              onTap: () => context.push('/assistant'),
            ),
            _Entry(
              icon: Icons.query_stats_rounded,
              color: FinColors.brand,
              title: 'Analyses avancées',
              subtitle: 'Patrimoine sur 12 mois, coût réel des frais',
              onTap: () => context.push('/analytics'),
            ),
          ]),

          const SectionHeader('Données et sécurité'),
          _group(context, [
            _Entry(
              icon: Icons.cloud_upload_rounded,
              color: FinColors.transfer,
              title: 'Sauvegarde Google Drive',
              subtitle: 'Sauvegarder et restaurer vos données',
              onTap: () => context.push('/backup'),
            ),
            _Entry(
              icon: Icons.lock_rounded,
              color: FinColors.fee,
              title: 'Sécurité',
              subtitle: settings.pinEnabled
                  ? 'Code PIN actif${settings.biometricsEnabled ? ' · biométrie' : ''}'
                  : 'Aucune protection configurée',
              badge: settings.pinEnabled ? null : 'À configurer',
              onTap: () => context.push('/security'),
            ),
            _Entry(
              icon: Icons.history_rounded,
              color: FinColors.expense,
              title: 'Journal des modifications',
              subtitle: 'Traçabilité de chaque changement',
              onTap: () => context.push('/audit'),
            ),
          ]),

          const SectionHeader('Préférences'),
          _group(context, [
            _Entry(
              icon: Icons.tune_rounded,
              color: FinColors.brandBright,
              title: 'Paramètres',
              subtitle: 'Devise de référence, thème, affichage',
              onTap: () => context.push('/settings'),
            ),
          ]),

          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xxl, Gap.xl, 0),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.offline_bolt_rounded,
                        size: 15, color: context.incomeColor),
                    const SizedBox(width: Gap.sm),
                    Text(
                      'Fonctionne entièrement hors ligne',
                      style: context.text.labelSmall
                          ?.copyWith(color: context.incomeColor),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                Text('FinTrack 1.0.0', style: context.text.labelSmall),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _group(BuildContext context, List<_Entry> entries) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
        child: FinCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 68),
                    child: Divider(color: context.c.outlineVariant, height: 1),
                  ),
                entries[i],
              ],
            ],
          ),
        ),
      );
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: Gap.lg, vertical: Gap.md),
          child: Row(
            children: [
              IconChip(icon, color: color, size: 40, iconSize: 19),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.titleSmall),
                    const SizedBox(height: 1),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall),
                  ],
                ),
              ),
              if (badge != null) ...[
                FinBadge(badge!, color: context.feeColor),
                const SizedBox(width: Gap.sm),
              ],
              Icon(Icons.chevron_right_rounded,
                  color: context.c.onSurfaceVariant),
            ],
          ),
        ),
      );
}
