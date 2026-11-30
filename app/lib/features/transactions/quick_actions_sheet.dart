import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/enums.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/surfaces.dart';

/// The centre-button sheet (§2.4). Five destinations, each one tap away.
Future<void> showQuickActionsSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Enregistrer', style: ctx.text.titleLarge),
              const SizedBox(height: 2),
              Text(
                'Toutes les opérations fonctionnent sans Internet.',
                style: ctx.text.bodySmall,
              ),
              const SizedBox(height: Gap.xl),
              _Action(
                icon: Icons.arrow_outward_rounded,
                color: ctx.expenseColor,
                title: 'Une dépense',
                subtitle: 'Argent utilisé, avec ou sans frais',
                onTap: () => _go(ctx, '/tx/new?type=${TxType.expense.name}'),
              ),
              _Action(
                icon: Icons.south_west_rounded,
                color: ctx.incomeColor,
                title: 'Un revenu',
                subtitle: 'Salaire, vente, cadeau, remboursement',
                onTap: () => _go(ctx, '/tx/new?type=${TxType.income.name}'),
              ),
              _Action(
                icon: Icons.swap_horiz_rounded,
                color: ctx.transferColor,
                title: 'Un transfert',
                subtitle: 'Entre deux de mes portefeuilles',
                onTap: () => _go(ctx, '/tx/new?type=${TxType.transfer.name}'),
              ),
              _Action(
                icon: Icons.upload_rounded,
                color: ctx.feeColor,
                title: 'Un retrait',
                subtitle: 'Avec les frais prélevés par l’opérateur',
                onTap: () =>
                    _go(ctx, '/tx/new?type=${TxType.withdrawal.name}'),
              ),
              Divider(color: ctx.c.outlineVariant, height: Gap.xxl),
              _Action(
                icon: Icons.add_card_rounded,
                color: ctx.c.primary,
                title: 'Un nouveau portefeuille',
                subtitle: 'Mobile money, banque, cash, autre',
                onTap: () => _go(ctx, '/wallets/new'),
              ),
            ],
          ),
        ),
      ),
    );

void _go(BuildContext context, String location) {
  Navigator.of(context).pop();
  context.push(location);
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Gap.sm),
        child: FinCard(
          onTap: onTap,
          padding: const EdgeInsets.all(Gap.md),
          child: Row(
            children: [
              IconChip(icon, color: color, size: 46, iconSize: 21),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.titleSmall),
                    const SizedBox(height: 1),
                    Text(subtitle, style: context.text.bodySmall),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: context.c.onSurfaceVariant),
            ],
          ),
        ),
      );
}
