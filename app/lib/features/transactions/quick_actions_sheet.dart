import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/enums.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/surfaces.dart';

/// The centre-button sheet (§2.4).
///
/// A 3 × 2 grid rather than a list: six actions fit in less than half the
/// screen, so the sheet never needs to scroll on a small phone — and it is
/// still scroll-controlled, so a large system font cannot make it overflow.
Future<void> showQuickActionsSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => const _QuickActions(),
    );

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final actions = <_ActionSpec>[
      _ActionSpec(Icons.arrow_outward_rounded, context.expenseColor,
          'Dépense', '/tx/new?type=${TxType.expense.name}'),
      _ActionSpec(Icons.south_west_rounded, context.incomeColor, 'Revenu',
          '/tx/new?type=${TxType.income.name}'),
      _ActionSpec(Icons.swap_horiz_rounded, context.transferColor,
          'Transfert', '/tx/new?type=${TxType.transfer.name}'),
      _ActionSpec(Icons.upload_rounded, context.feeColor, 'Retrait',
          '/tx/new?type=${TxType.withdrawal.name}'),
      _ActionSpec(Icons.handshake_rounded, context.c.secondary,
          'Dette / prêt', '/debts?new=1'),
      _ActionSpec(Icons.event_repeat_rounded, context.c.primary,
          'Récurrente', '/recurring?new=1'),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Enregistrer', style: context.text.titleLarge),
          const SizedBox(height: 2),
          Row(
            children: [
              Icon(Icons.offline_bolt_rounded,
                  size: 14, color: context.incomeColor),
              const SizedBox(width: Gap.xs),
              Expanded(
                child: Text(
                  'Tout fonctionne sans Internet.',
                  style: context.text.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.lg),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: Gap.md,
            crossAxisSpacing: Gap.md,
            childAspectRatio: 1.02,
            children: [
              for (var i = 0; i < actions.length; i++)
                StaggeredFadeIn(
                  index: i,
                  step: const Duration(milliseconds: 35),
                  child: _Tile(spec: actions[i]),
                ),
            ],
          ),
          const SizedBox(height: Gap.md),
          StaggeredFadeIn(
            index: actions.length,
            step: const Duration(milliseconds: 35),
            child: FinCard(
              onTap: () => _go(context, '/wallets/new'),
              padding: const EdgeInsets.symmetric(
                  horizontal: Gap.lg, vertical: Gap.md),
              child: Row(
                children: [
                  IconChip(Icons.add_card_rounded, size: 38, iconSize: 18),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text('Nouveau portefeuille',
                        style: context.text.titleSmall),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      color: context.c.onSurfaceVariant),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionSpec {
  const _ActionSpec(this.icon, this.color, this.label, this.route);
  final IconData icon;
  final Color color;
  final String label;
  final String route;
}

class _Tile extends StatelessWidget {
  const _Tile({required this.spec});
  final _ActionSpec spec;

  @override
  Widget build(BuildContext context) => PressableScale(
        onTap: () => _go(context, spec.route),
        child: Container(
          decoration: BoxDecoration(
            color: spec.color.withValues(alpha: context.isDark ? 0.14 : 0.08),
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(
                color: spec.color.withValues(alpha: context.isDark ? 0.3 : 0.18)),
          ),
          padding: const EdgeInsets.all(Gap.sm),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: spec.color,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: spec.color.withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(spec.icon, color: Colors.white, size: 21),
              ),
              const SizedBox(height: Gap.sm),
              Text(
                spec.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelLarge,
              ),
            ],
          ),
        ),
      );
}

void _go(BuildContext context, String location) {
  Navigator.of(context).pop();
  context.push(location);
}
