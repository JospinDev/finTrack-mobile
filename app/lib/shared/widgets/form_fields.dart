import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/money/currency.dart';
import '../../core/money/money.dart';
import '../../core/money/money_format.dart';
import '../../core/theme/app_theme.dart';
import 'surfaces.dart';

/// Large amount input.
///
/// The figure is the subject of the screen, so it gets display-size tabular
/// type and the currency sits beside it as a quiet unit. Input is restricted
/// to what the currency can actually represent: no decimal separator at all
/// for BIF, which has no minor unit.
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.currencyCode,
    this.label = 'Montant',
    this.autofocus = false,
    this.onChanged,
    this.errorText,
    this.accent,
    this.onCurrencyTap,
  });

  final TextEditingController controller;
  final String currencyCode;
  final String label;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final String? errorText;
  final Color? accent;
  final VoidCallback? onCurrencyTap;

  @override
  Widget build(BuildContext context) {
    final info = Currencies.of(currencyCode);
    final color = accent ?? context.c.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MicroLabel(label),
        const SizedBox(height: Gap.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                autofocus: autofocus,
                onChanged: onChanged,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textAlign: TextAlign.start,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    info.decimalDigits == 0
                        ? RegExp(r'[0-9]')
                        : RegExp(r'[0-9.,]'),
                  ),
                  _GroupingFormatter(info),
                ],
                style: context.text.displaySmall?.copyWith(
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                decoration: InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  isDense: true,
                  hintText: MoneyFormat.inputHint(currencyCode),
                  hintStyle: context.text.displaySmall?.copyWith(
                    color: context.c.onSurfaceVariant.withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),
            const SizedBox(width: Gap.md),
            InkWell(
              onTap: onCurrencyTap,
              borderRadius: BorderRadius.circular(Radii.sm),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: Gap.sm, vertical: Gap.xs),
                child: Row(
                  children: [
                    Text(
                      info.symbol,
                      style: context.text.titleMedium
                          ?.copyWith(color: context.c.onSurfaceVariant),
                    ),
                    if (onCurrencyTap != null)
                      Icon(Icons.expand_more_rounded,
                          size: 18, color: context.c.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ],
        ),
        Divider(color: errorText != null ? context.c.error : color
            .withValues(alpha: 0.35)),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: Gap.xs),
            child: Text(
              errorText!,
              style: context.text.bodySmall?.copyWith(color: context.c.error),
            ),
          ),
      ],
    );
  }
}

/// Inserts group separators while typing so long BIF figures stay readable.
class _GroupingFormatter extends TextInputFormatter {
  _GroupingFormatter(this.info);
  final CurrencyInfo info;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    if (raw.isEmpty) return newValue;

    // Keep the decimal tail untouched; only group the integer part.
    final sepIndex = raw.lastIndexOf(RegExp(r'[.,]'));
    final intPart = sepIndex == -1 ? raw : raw.substring(0, sepIndex);
    final tail = sepIndex == -1 ? '' : raw.substring(sepIndex);

    final digits = intPart.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return newValue;

    final grouped = _group(digits);
    final formatted = '$grouped$tail';
    if (formatted == raw) return newValue;

    // Keep the caret at the end: this field is almost always typed
    // left-to-right into an empty box.
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  static String _group(String digits) {
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write(' ');
      buf.write(digits[i]);
    }
    return buf.toString();
  }
}

/// Parses what an [AmountField] holds.
Money? parseAmount(String text, String currencyCode) =>
    Money.tryParse(text, currencyCode);

/// Labelled text field used by every form in the app.
class FinTextField extends StatelessWidget {
  const FinTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.icon,
    this.maxLines = 1,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.sentences,
    this.errorText,
    this.onChanged,
    this.suffix,
    this.autofocus = false,
    this.inputFormatters,
    this.obscure = false,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData? icon;
  final int maxLines;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final Widget? suffix;
  final bool autofocus;
  final List<TextInputFormatter>? inputFormatters;

  /// Password entry: hides the text and disables suggestions.
  final bool obscure;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        obscureText: obscure,
        enableSuggestions: !obscure,
        autocorrect: !obscure,
        maxLines: obscure ? 1 : maxLines,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        onChanged: onChanged,
        autofocus: autofocus,
        inputFormatters: inputFormatters,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          errorText: errorText,
          prefixIcon: icon == null ? null : Icon(icon, size: 20),
          suffixIcon: suffix,
          alignLabelWithHint: maxLines > 1,
        ),
      );
}

/// Row of mutually exclusive choices. Used for transaction type, period,
/// priority and identifier type.
class SegmentedChoice<T> extends StatelessWidget {
  const SegmentedChoice({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    this.iconOf,
    this.colorOf,
    this.scrollable = false,
  });

  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final IconData? Function(T)? iconOf;
  final Color? Function(T)? colorOf;
  final ValueChanged<T> onChanged;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final children = [
      for (final v in values) _chip(context, v),
    ];

    if (scrollable) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
        child: Row(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: Gap.sm),
              children[i],
            ],
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.c.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Row(
        children: [for (final child in children) Expanded(child: child)],
      ),
    );
  }

  Widget _chip(BuildContext context, T value) {
    final isSelected = value == selected;
    final accent = colorOf?.call(value) ?? context.c.primary;
    final icon = iconOf?.call(value);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: isSelected
            ? (scrollable ? accent.withValues(alpha: 0.14) : context.c.surface)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(
            scrollable ? Radii.pill : Radii.sm),
        border: scrollable
            ? Border.all(
                color: isSelected ? accent : context.c.outlineVariant,
                width: isSelected ? 1.4 : 1,
              )
            : null,
        boxShadow: isSelected && !scrollable && !context.isDark
            ? [
                BoxShadow(
                  color: const Color(0xFF0B1220).withValues(alpha: 0.07),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => onChanged(value),
          borderRadius:
              BorderRadius.circular(scrollable ? Radii.pill : Radii.sm),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: scrollable ? Gap.lg : Gap.md,
              vertical: Gap.md,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 17,
                    color: isSelected ? accent : context.c.onSurfaceVariant,
                  ),
                  const SizedBox(width: Gap.sm),
                ],
                Flexible(
                  child: Text(
                    labelOf(value),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: context.text.labelLarge?.copyWith(
                      color: isSelected ? accent : context.c.onSurfaceVariant,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A tappable row that opens a picker and shows the current choice.
class PickerRow extends StatelessWidget {
  const PickerRow({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.icon,
    this.leading,
    this.placeholder = 'Choisir',
    this.errorText,
  });

  final String label;
  final String? value;
  final VoidCallback onTap;
  final IconData? icon;
  final Widget? leading;
  final String placeholder;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final empty = value == null || value!.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FinCard(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(
              horizontal: Gap.lg, vertical: Gap.md),
          color: context.c.surfaceContainerHighest,
          border: errorText != null,
          child: Row(
            children: [
              if (leading != null)
                Padding(
                  padding: const EdgeInsets.only(right: Gap.md),
                  child: leading!,
                )
              else if (icon != null)
                Padding(
                  padding: const EdgeInsets.only(right: Gap.md),
                  child: Icon(icon, size: 20,
                      color: context.c.onSurfaceVariant),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: context.text.bodySmall),
                    const SizedBox(height: 1),
                    Text(
                      empty ? placeholder : value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        color: empty ? context.c.onSurfaceVariant : null,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.unfold_more_rounded,
                  size: 18, color: context.c.onSurfaceVariant),
            ],
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(left: Gap.lg, top: Gap.xs),
            child: Text(
              errorText!,
              style: context.text.bodySmall?.copyWith(color: context.c.error),
            ),
          ),
      ],
    );
  }
}

/// Colour-and-icon picker used when customising a wallet or a goal (§3.4).
class PaletteSelector extends StatelessWidget {
  const PaletteSelector({
    super.key,
    required this.selectedId,
    required this.onSelect,
    required this.palettes,
  });

  final String selectedId;
  final ValueChanged<String> onSelect;
  final List<({String id, Gradient gradient, String label})> palettes;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
        child: Row(
          children: [
            for (final p in palettes)
              Padding(
                padding: const EdgeInsets.only(right: Gap.md),
                child: GestureDetector(
                  onTap: () => onSelect(p.id),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: p.gradient,
                      borderRadius: BorderRadius.circular(Radii.md),
                      border: Border.all(
                        color: p.id == selectedId
                            ? context.c.onSurface
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: p.id == selectedId
                        ? const Icon(Icons.check_rounded,
                            color: Colors.white, size: 20)
                        : null,
                  ),
                ),
              ),
          ],
        ),
      );
}
