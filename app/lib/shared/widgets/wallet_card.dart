import 'package:flutter/material.dart';

import '../../core/database/enums.dart';
import '../../core/ledger/views.dart';
import '../../core/theme/app_theme.dart';
import 'amount_text.dart';
import 'surfaces.dart';

/// The virtual card that stands for a real pot of money.
///
/// It is deliberately *not* a bank-card mock: the spec insists these are
/// representations of accounts (EcoCash, Lumicash, a bank, cash in a drawer),
/// so the layout leads with balance and ownership, and treats the account
/// number as supporting detail — masked until asked for (§3.3).
class WalletCard extends StatelessWidget {
  const WalletCard({
    super.key,
    required this.wallet,
    this.hidden = false,
    this.onTap,
    this.revealIdentifier = false,
    this.onToggleIdentifier,
    this.compact = false,
    this.width,
    this.showOwner = true,
  });

  final WalletView wallet;
  final bool hidden;
  final VoidCallback? onTap;
  final bool revealIdentifier;
  final VoidCallback? onToggleIdentifier;
  final bool compact;
  final double? width;
  final bool showOwner;

  @override
  Widget build(BuildContext context) {
    final id = wallet.primaryIdentifier;
    final palette = wallet.palette;

    return PressableScale(
      onTap: onTap,
      child: SizedBox(
        width: width,
        child: GradientPanel(
          gradient: palette.gradient,
          padding: EdgeInsets.all(compact ? Gap.lg : Gap.xl),
          radius: Radii.xl,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          wallet.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          wallet.row.providerName?.isNotEmpty == true
                              ? '${wallet.type.label} · ${wallet.row.providerName}'
                              : wallet.type.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Container(
                    padding: const EdgeInsets.all(Gap.sm),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(Radii.md),
                    ),
                    child: Icon(wallet.icon, color: Colors.white, size: 20),
                  ),
                ],
              ),
              SizedBox(height: compact ? Gap.lg : Gap.xl),
              AmountText(
                wallet.balance,
                hidden: hidden,
                style: (compact
                        ? context.text.headlineSmall
                        : context.text.headlineMedium)
                    ?.copyWith(color: Colors.white),
              ),
              if (wallet.row.isArchived)
                Padding(
                  padding: const EdgeInsets.only(top: Gap.sm),
                  child: FinBadge(
                    'Archivé',
                    icon: Icons.inventory_2_rounded,
                    onSurface: true,
                  ),
                ),
              if (!compact) ...[
                const SizedBox(height: Gap.lg),
                Divider(color: Colors.white.withValues(alpha: 0.22)),
                const SizedBox(height: Gap.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (showOwner)
                      Expanded(
                        child: _CardField(
                          label: 'Titulaire',
                          value: wallet.holderName ?? wallet.owner.fullName,
                        ),
                      ),
                    if (id != null)
                      Expanded(
                        child: _CardField(
                          label: id.identifierType == IdentifierType.phone.name
                              ? 'Numéro'
                              : IdentifierType.parse(id.identifierType).label,
                          value: revealIdentifier
                              ? id.identifierValue
                              : WalletView.maskIdentifier(id.identifierValue),
                          trailing: onToggleIdentifier == null
                              ? null
                              : GestureDetector(
                                  onTap: onToggleIdentifier,
                                  behavior: HitTestBehavior.opaque,
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.only(left: Gap.sm),
                                    child: Icon(
                                      revealIdentifier
                                          ? Icons.visibility_off_rounded
                                          : Icons.visibility_rounded,
                                      size: 16,
                                      color: Colors.white
                                          .withValues(alpha: 0.8),
                                    ),
                                  ),
                                ),
                        ),
                      ),
                  ],
                ),
                if (wallet.row.purpose?.isNotEmpty == true) ...[
                  const SizedBox(height: Gap.md),
                  _CardField(
                    label: 'Objectif',
                    value: wallet.row.purpose!,
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CardField extends StatelessWidget {
  const _CardField({
    required this.label,
    required this.value,
    this.trailing,
  });

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          MicroLabel(label, color: Colors.white.withValues(alpha: 0.66)),
          const SizedBox(height: 3),
          Row(
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ],
      );
}

/// Dense wallet row for pickers and compact lists.
class WalletTile extends StatelessWidget {
  const WalletTile({
    super.key,
    required this.wallet,
    this.hidden = false,
    this.onTap,
    this.selected = false,
    this.trailing,
    this.subtitleOverride,
  });

  final WalletView wallet;
  final bool hidden;
  final VoidCallback? onTap;
  final bool selected;
  final Widget? trailing;
  final String? subtitleOverride;

  @override
  Widget build(BuildContext context) {
    final palette = wallet.palette;
    return FinCard(
      onTap: onTap,
      padding: const EdgeInsets.all(Gap.md),
      color: selected
          ? palette.end.withValues(alpha: context.isDark ? 0.16 : 0.08)
          : null,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: palette.gradient,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(wallet.icon, color: Colors.white, size: 21),
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  wallet.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
                const SizedBox(height: 1),
                Text(
                  subtitleOverride ??
                      [
                        wallet.owner.fullName,
                        if (wallet.primaryIdentifier != null)
                          WalletView.maskIdentifier(
                              wallet.primaryIdentifier!.identifierValue),
                      ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: Gap.sm),
          trailing ??
              AmountText(
                wallet.balance,
                hidden: hidden,
                style: context.text.titleSmall,
              ),
          if (selected)
            Padding(
              padding: const EdgeInsets.only(left: Gap.sm),
              child: Icon(Icons.check_circle_rounded,
                  size: 20, color: context.c.primary),
            ),
        ],
      ),
    );
  }
}
