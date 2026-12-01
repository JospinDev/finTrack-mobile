import 'package:flutter/material.dart';

import '../../core/database/enums.dart';
import '../../core/ledger/views.dart';
import '../../core/theme/app_theme.dart';
import 'amount_text.dart';
import 'motion.dart';
import 'surfaces.dart';

/// The virtual card that stands for a real pot of money.
///
/// It is deliberately *not* a bank-card mock: the spec insists these are
/// representations of accounts (EcoCash, Lumicash, a bank, cash in a drawer),
/// so the layout leads with balance and ownership, and treats the account
/// number as supporting detail — masked until asked for (§3.3).
///
/// Motion: the card tilts toward the finger while held, a single glint
/// sweeps across it when it first appears, the balance rolls to its new
/// value, and with a [heroTag] it flies into the detail screen.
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
    this.height,
    this.showOwner = true,
    this.heroTag,
    this.shine = true,
    this.tilt = true,
  });

  final WalletView wallet;
  final bool hidden;
  final VoidCallback? onTap;
  final bool revealIdentifier;
  final VoidCallback? onToggleIdentifier;
  final bool compact;
  final double? width;

  /// When set, the card fills exactly this height (carousel pages) and drops
  /// the optional purpose line instead of overflowing.
  final double? height;
  final bool showOwner;
  final String? heroTag;
  final bool shine;
  final bool tilt;

  static String heroTagFor(String source, String walletId) =>
      'wallet-$source-$walletId';

  @override
  Widget build(BuildContext context) {
    Widget card = SizedBox(
      width: width,
      height: height,
      child: GradientPanel(
        gradient: wallet.palette.gradient,
        padding: EdgeInsets.all(compact ? Gap.lg : Gap.xl),
        radius: Radii.xl,
        child: Stack(
          children: [
            // Oversized, faint type icon as a watermark: gives each card a
            // recognisable silhouette without adding information to read.
            Positioned(
              right: -18,
              bottom: -26,
              child: Transform.rotate(
                angle: -0.25,
                child: Icon(
                  wallet.icon,
                  size: 118,
                  color: Colors.white.withValues(alpha: 0.07),
                ),
              ),
            ),
            _Content(
              wallet: wallet,
              hidden: hidden,
              compact: compact,
              fill: height != null,
              showOwner: showOwner,
              revealIdentifier: revealIdentifier,
              onToggleIdentifier: onToggleIdentifier,
            ),
          ],
        ),
      ),
    );

    if (shine) card = ShineSweep(child: card);
    if (tilt) card = TiltCard(child: card);
    if (heroTag != null) {
      card = Hero(
        tag: heroTag!,
        // Text inside a hero flies through an overlay with no Material
        // ancestor; without this it is drawn with debug underlines mid-flight.
        child: Material(type: MaterialType.transparency, child: card),
      );
    }

    return PressableScale(onTap: onTap, child: card);
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.wallet,
    required this.hidden,
    required this.compact,
    required this.fill,
    required this.showOwner,
    required this.revealIdentifier,
    required this.onToggleIdentifier,
  });

  final WalletView wallet;
  final bool hidden;
  final bool compact;
  final bool fill;
  final bool showOwner;
  final bool revealIdentifier;
  final VoidCallback? onToggleIdentifier;

  @override
  Widget build(BuildContext context) {
    final id = wallet.primaryIdentifier;

    final header = Row(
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
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: Icon(wallet.icon, color: Colors.white, size: 20),
        ),
      ],
    );

    final balance = AnimatedAmount(
      wallet.balance,
      hidden: hidden,
      color: Colors.white,
      style: compact ? context.text.headlineSmall : context.text.headlineMedium,
    );

    final fields = Row(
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
                        padding: const EdgeInsets.only(left: Gap.sm),
                        child: Icon(
                          revealIdentifier
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          size: 16,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                    ),
            ),
          ),
        if (!showOwner && id == null)
          Expanded(
            child: _CardField(
              label: 'Devise',
              value: wallet.balance.currency.name,
            ),
          ),
      ],
    );

    if (fill) {
      // Carousel page: fixed height, content spread top / middle / bottom.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const Spacer(),
          balance,
          if (wallet.row.isArchived) _archivedBadge(),
          const Spacer(),
          Divider(color: Colors.white.withValues(alpha: 0.22), height: 1),
          const SizedBox(height: Gap.md),
          fields,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        SizedBox(height: compact ? Gap.lg : Gap.xl),
        balance,
        if (wallet.row.isArchived) _archivedBadge(),
        if (!compact) ...[
          const SizedBox(height: Gap.lg),
          Divider(color: Colors.white.withValues(alpha: 0.22), height: 1),
          const SizedBox(height: Gap.md),
          fields,
          if (wallet.row.purpose?.isNotEmpty == true) ...[
            const SizedBox(height: Gap.md),
            _CardField(label: 'Objectif', value: wallet.row.purpose!),
          ],
        ],
      ],
    );
  }

  Widget _archivedBadge() => const Padding(
        padding: EdgeInsets.only(top: Gap.sm),
        child: FinBadge(
          'Archivé',
          icon: Icons.inventory_2_rounded,
          onSurface: true,
        ),
      );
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
