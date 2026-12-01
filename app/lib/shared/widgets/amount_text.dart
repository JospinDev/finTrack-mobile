import 'package:flutter/material.dart';

import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/theme/app_theme.dart';
import 'motion.dart';

enum AmountSemantic {
  neutral,
  income,
  expense,
  fee,
  transfer,

  /// Colours by the value's own sign.
  auto;

  Color? resolve(BuildContext context, Money money) => switch (this) {
        AmountSemantic.neutral => null,
        AmountSemantic.income => context.incomeColor,
        AmountSemantic.expense => context.expenseColor,
        AmountSemantic.fee => context.feeColor,
        AmountSemantic.transfer => context.transferColor,
        AmountSemantic.auto => money.isZero
            ? null
            : money.isNegative
                ? context.expenseColor
                : context.incomeColor,
      };
}

/// Renders an amount.
///
/// Three rules live here rather than at each call site:
///  * digits are always tabular, so figures line up in columns and the hero
///    balance does not jitter as it changes;
///  * hiding a balance keeps the currency visible, and the width animates
///    instead of snapping when the user reveals it (§2.2);
///  * the colour comes from semantics (income / expense / fee), never from a
///    caller picking an arbitrary red.
class AmountText extends StatelessWidget {
  const AmountText(
    this.money, {
    super.key,
    this.style,
    this.hidden = false,
    this.signed = false,
    this.withCode = true,
    this.color,
    this.compact = false,
    this.semantic = AmountSemantic.neutral,
    this.textAlign,
    this.maxLines = 1,
  });

  final Money money;
  final TextStyle? style;
  final bool hidden;
  final bool signed;
  final bool withCode;
  final Color? color;
  final bool compact;
  final AmountSemantic semantic;
  final TextAlign? textAlign;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final base = style ?? context.text.titleMedium!;
    final resolved = color ?? semantic.resolve(context, money) ?? base.color;

    final label = hidden
        ? MoneyFormat.hidden(money.currencyCode)
        : compact
            ? MoneyFormat.compact(money, withCode: withCode)
            : MoneyFormat.amount(money, withCode: withCode, signed: signed);

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: base.copyWith(
          color: resolved,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// A multi-currency total. When wallets hold more than one currency the app
/// shows each currency on its own line instead of inventing a single number
/// (BR-016, decision 6 of the spec).
class MoneyBagText extends StatelessWidget {
  const MoneyBagText(
    this.bag, {
    super.key,
    required this.primaryCurrency,
    this.hidden = false,
    this.primaryStyle,
    this.secondaryStyle,
    this.color,
    this.secondaryColor,
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });

  final MoneyBag bag;
  final String primaryCurrency;
  final bool hidden;
  final TextStyle? primaryStyle;
  final TextStyle? secondaryStyle;
  final Color? color;
  final Color? secondaryColor;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    final entries = bag.entries;
    final primary = entries.firstWhere(
      (m) => m.currencyCode == primaryCurrency,
      orElse: () =>
          entries.isEmpty ? Money.zero(primaryCurrency) : entries.first,
    );
    final others =
        entries.where((m) => m.currencyCode != primary.currencyCode).toList();

    return Column(
      crossAxisAlignment: crossAxisAlignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The headline figure rolls to its new value; the secondary
        // currencies stay static so the eye lands on the main one.
        AnimatedAmount(
          primary,
          hidden: hidden,
          style: primaryStyle ?? context.text.displaySmall,
          color: color,
        ),
        if (others.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Gap.xs),
            child: Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.xs,
              children: [
                for (final m in others)
                  AmountText(
                    m,
                    hidden: hidden,
                    style: secondaryStyle ?? context.text.labelLarge,
                    color: secondaryColor ??
                        (color ?? context.c.onSurfaceVariant)
                            .withValues(alpha: 0.78),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Eye toggle for balance visibility.
class VisibilityToggle extends StatelessWidget {
  const VisibilityToggle({
    super.key,
    required this.visible,
    required this.onToggle,
    this.color,
  });

  final bool visible;
  final VoidCallback onToggle;
  final Color? color;

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onToggle,
        tooltip: visible ? 'Masquer les montants' : 'Afficher les montants',
        icon: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          transitionBuilder: (child, anim) => ScaleTransition(
            scale: anim,
            child: FadeTransition(opacity: anim, child: child),
          ),
          child: Icon(
            visible ? Icons.visibility_rounded : Icons.visibility_off_rounded,
            key: ValueKey(visible),
            color: color ?? context.c.onSurfaceVariant,
          ),
        ),
      );
}
