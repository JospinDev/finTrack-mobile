import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/ledger/views.dart';
import '../../core/money/currency.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'surfaces.dart';
import 'wallet_card.dart';

/// A sheet with a title, a scrollable body and a consistent height budget.
/// Every picker in the app goes through it so they all feel like one thing.
Future<T?> showFinSheet<T>({
  required BuildContext context,
  required String title,
  required Widget Function(BuildContext) builder,
  String? subtitle,
  List<Widget> actions = const [],
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.4,
        maxChildSize: 0.94,
        expand: false,
        builder: (ctx, controller) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.md, Gap.md),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: ctx.text.titleLarge),
                        if (subtitle != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child:
                                Text(subtitle, style: ctx.text.bodySmall),
                          ),
                      ],
                    ),
                  ),
                  ...actions,
                ],
              ),
            ),
            Divider(color: ctx.c.outlineVariant),
            Expanded(
              child: PrimaryScrollController(
                controller: controller,
                child: builder(ctx),
              ),
            ),
          ],
        ),
      ),
    );

/// Wallet picker. Shows balance and owner so the user can tell apart three
/// EcoCash accounts belonging to three different people (§3.3).
Future<WalletView?> pickWallet(
  BuildContext context,
  WidgetRef ref, {
  String title = 'Choisir un portefeuille',
  String? excludeId,
  String? onlyCurrency,
  String? selectedId,
}) async {
  final wallets = ref.read(walletsProvider).value ?? const <WalletView>[];
  final visible = wallets
      .where((w) => w.id != excludeId)
      .where((w) => onlyCurrency == null || w.row.currencyCode == onlyCurrency)
      .toList();

  if (visible.isEmpty) {
    return showFinSheet<WalletView>(
      context: context,
      title: title,
      builder: (ctx) => EmptyState(
        icon: Icons.wallet_rounded,
        title: 'Aucun portefeuille disponible',
        message: onlyCurrency == null
            ? 'Créez d’abord un portefeuille pour enregistrer une opération.'
            : 'Aucun portefeuille en $onlyCurrency.',
      ),
    );
  }

  return showFinSheet<WalletView>(
    context: context,
    title: title,
    subtitle: '${visible.length} portefeuille${visible.length > 1 ? 's' : ''}',
    builder: (ctx) => ListView.separated(
      padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xxxl),
      itemCount: visible.length,
      separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
      itemBuilder: (_, i) => WalletTile(
        wallet: visible[i],
        selected: visible[i].id == selectedId,
        onTap: () => Navigator.of(ctx).pop(visible[i]),
      ),
    ),
  );
}

/// Category picker — a grid, because categories are recognised by icon and
/// colour far faster than by reading a list of names.
Future<CategoryRow?> pickCategory(
  BuildContext context,
  WidgetRef ref,
  CategoryKind kind, {
  String? selectedId,
}) async {
  final cats = (kind == CategoryKind.expense
          ? ref.read(expenseCategoriesProvider).value
          : ref.read(incomeCategoriesProvider).value) ??
      const <CategoryRow>[];

  return showFinSheet<CategoryRow>(
    context: context,
    title: kind == CategoryKind.expense
        ? 'Catégorie de dépense'
        : 'Catégorie de revenu',
    builder: (ctx) => GridView.builder(
      padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xxxl),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: Gap.md,
        crossAxisSpacing: Gap.md,
        childAspectRatio: 0.95,
      ),
      itemCount: cats.length,
      itemBuilder: (_, i) {
        final c = cats[i];
        final color = colorFromHex(c.colorHex) ??
            FinColors.categorical[i % FinColors.categorical.length];
        final selected = c.id == selectedId;
        return FinCard(
          onTap: () => Navigator.of(ctx).pop(c),
          padding: const EdgeInsets.all(Gap.md),
          color: selected
              ? color.withValues(alpha: ctx.isDark ? 0.18 : 0.1)
              : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconChip(iconByName(c.iconName, fallback: Icons.label_rounded),
                  color: color, size: 42),
              const SizedBox(height: Gap.sm),
              Text(
                c.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: ctx.text.labelLarge,
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Person picker. Also offers creating one inline, since a wallet cannot
/// exist without an owner (BR-001).
Future<PersonRow?> pickPerson(
  BuildContext context,
  WidgetRef ref, {
  String? selectedId,
  VoidCallback? onCreate,
}) async {
  final people = ref.read(personsProvider).value ?? const <PersonRow>[];

  return showFinSheet<PersonRow>(
    context: context,
    title: 'Propriétaire',
    subtitle: 'À qui appartient cet argent ?',
    actions: [
      if (onCreate != null)
        TextButton.icon(
          onPressed: () {
            Navigator.of(context).pop();
            onCreate();
          },
          icon: const Icon(Icons.person_add_rounded, size: 18),
          label: const Text('Nouvelle'),
        ),
    ],
    builder: (ctx) => ListView.separated(
      padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xxxl),
      itemCount: people.length,
      separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
      itemBuilder: (_, i) {
        final p = people[i];
        final palette = FinColors.paletteById(p.colorId);
        return FinCard(
          onTap: () => Navigator.of(ctx).pop(p),
          padding: const EdgeInsets.all(Gap.md),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: palette.gradient,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  _initials(p.fullName),
                  style: ctx.text.titleSmall
                      ?.copyWith(color: Colors.white, fontSize: 14),
                ),
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.fullName, style: ctx.text.titleSmall),
                    if (p.relation?.isNotEmpty == true)
                      Text(p.relation!, style: ctx.text.bodySmall),
                  ],
                ),
              ),
              if (p.isSelf) const FinBadge('Moi'),
              if (p.id == selectedId)
                Padding(
                  padding: const EdgeInsets.only(left: Gap.sm),
                  child: Icon(Icons.check_circle_rounded,
                      size: 20, color: ctx.c.primary),
                ),
            ],
          ),
        );
      },
    ),
  );
}

Future<CurrencyInfo?> pickCurrency(
  BuildContext context, {
  String? selectedCode,
}) =>
    showFinSheet<CurrencyInfo>(
      context: context,
      title: 'Devise',
      subtitle: 'Un portefeuille garde une seule devise de référence.',
      builder: (ctx) => ListView.separated(
        padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xxxl),
        itemCount: Currencies.all.length,
        separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
        itemBuilder: (_, i) {
          final c = Currencies.all[i];
          final selected = c.code == selectedCode;
          return FinCard(
            onTap: () => Navigator.of(ctx).pop(c),
            padding: const EdgeInsets.symmetric(
                horizontal: Gap.lg, vertical: Gap.md),
            child: Row(
              children: [
                SizedBox(
                  width: 46,
                  child: Text(
                    c.code,
                    style: ctx.text.titleSmall
                        ?.copyWith(color: ctx.c.primary),
                  ),
                ),
                Expanded(child: Text(c.name, style: ctx.text.bodyMedium)),
                Text(
                  c.decimalDigits == 0
                      ? 'sans décimale'
                      : '${c.decimalDigits} décimales',
                  style: ctx.text.bodySmall,
                ),
                if (selected)
                  Padding(
                    padding: const EdgeInsets.only(left: Gap.sm),
                    child: Icon(Icons.check_circle_rounded,
                        size: 20, color: ctx.c.primary),
                  ),
              ],
            ),
          );
        },
      ),
    );

Future<WalletType?> pickWalletType(
  BuildContext context, {
  WalletType? selected,
}) =>
    showFinSheet<WalletType>(
      context: context,
      title: 'Type de portefeuille',
      builder: (ctx) => ListView.separated(
        padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xxxl),
        itemCount: WalletType.values.length,
        separatorBuilder: (_, _) => const SizedBox(height: Gap.sm),
        itemBuilder: (_, i) {
          final t = WalletType.values[i];
          return FinCard(
            onTap: () => Navigator.of(ctx).pop(t),
            padding: const EdgeInsets.all(Gap.md),
            child: Row(
              children: [
                IconChip(t.icon),
                const SizedBox(width: Gap.md),
                Expanded(child: Text(t.label, style: ctx.text.titleSmall)),
                if (t == selected)
                  Icon(Icons.check_circle_rounded,
                      size: 20, color: ctx.c.primary),
              ],
            ),
          );
        },
      ),
    );

Future<IconData?> pickIcon(BuildContext context, {String? selectedName}) =>
    showFinSheet<IconData>(
      context: context,
      title: 'Icône',
      builder: (ctx) {
        final entries = iconRegistry.entries.toList();
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xxxl),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 5,
            mainAxisSpacing: Gap.md,
            crossAxisSpacing: Gap.md,
          ),
          itemCount: entries.length,
          itemBuilder: (_, i) => GestureDetector(
            onTap: () => Navigator.of(ctx).pop(entries[i].value),
            child: Container(
              decoration: BoxDecoration(
                color: entries[i].key == selectedName
                    ? ctx.c.primary.withValues(alpha: 0.14)
                    : ctx.c.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(entries[i].value, size: 24),
            ),
          ),
        );
      },
    );

/// Date picker constrained to the past and the near future: a financial
/// operation cannot be recorded years ahead by accident.
Future<DateTime?> pickDateTime(
  BuildContext context, {
  required DateTime initial,
}) async {
  final date = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2015),
    lastDate: DateTime.now().add(const Duration(days: 366)),
    helpText: 'Date de l’opération',
  );
  if (date == null) return null;
  if (!context.mounted) return date;

  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
    helpText: 'Heure',
  );
  return DateTime(
    date.year,
    date.month,
    date.day,
    time?.hour ?? initial.hour,
    time?.minute ?? initial.minute,
  );
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    return parts.first.substring(0, 1).toUpperCase();
  }
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
      .toUpperCase();
}

String initialsOf(String name) => _initials(name);
