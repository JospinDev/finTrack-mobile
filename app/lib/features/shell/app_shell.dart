import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../transactions/quick_actions_sheet.dart';

/// Five-section bottom navigation with a raised central action, as laid out in
/// section 15 of the spec.
///
/// The centre item is not a tab: it opens the "what do you want to record"
/// sheet, because adding money movements is the app's most frequent job and
/// should never cost two taps of navigation.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _items = <_NavItem>[
    _NavItem('Accueil', Icons.home_rounded, Icons.home_outlined),
    _NavItem('Cartes', Icons.wallet_rounded, Icons.wallet_outlined),
    _NavItem('Rapports', Icons.bar_chart_rounded, Icons.bar_chart_outlined),
    _NavItem('Profil', Icons.person_rounded, Icons.person_outline_rounded),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: _BottomBar(
        currentIndex: navigationShell.currentIndex,
        onSelect: (i) => navigationShell.goBranch(
          i,
          initialLocation: i == navigationShell.currentIndex,
        ),
        onAdd: () => showQuickActionsSheet(context),
        items: _items,
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.label, this.active, this.inactive);
  final String label;
  final IconData active;
  final IconData inactive;
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.currentIndex,
    required this.onSelect,
    required this.onAdd,
    required this.items,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;
  final List<_NavItem> items;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: context.c.surface,
        border: Border(top: BorderSide(color: context.c.outlineVariant)),
        boxShadow: context.isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF0B1220).withValues(alpha: 0.05),
                  blurRadius: 20,
                  offset: const Offset(0, -4),
                ),
              ],
      ),
      padding: EdgeInsets.only(bottom: bottomInset, top: Gap.sm),
      child: Row(
        children: [
          _tab(context, 0),
          _tab(context, 1),
          Expanded(child: _AddButton(onTap: onAdd)),
          _tab(context, 2),
          _tab(context, 3),
        ],
      ),
    );
  }

  Widget _tab(BuildContext context, int index) {
    final item = items[index];
    final selected = currentIndex == index;
    final color = selected ? context.c.primary : context.c.onSurfaceVariant;

    return Expanded(
      child: InkWell(
        onTap: () => onSelect(index),
        borderRadius: BorderRadius.circular(Radii.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Gap.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The small pill above the icon marks the active tab without
              // the heavy Material 3 indicator capsule.
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                height: 3,
                width: selected ? 22 : 0,
                decoration: BoxDecoration(
                  color: context.c.primary,
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
              ),
              const SizedBox(height: Gap.sm),
              Icon(selected ? item.active : item.inactive,
                  size: 23, color: color),
              const SizedBox(height: 3),
              Text(
                item.label,
                style: context.text.labelSmall?.copyWith(
                  color: color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Gap.sm),
        // heightFactor: 1 makes Center shrink-wrap vertically. Without it,
        // Center fills the loose height the Scaffold gives its bottom bar —
        // the whole screen — and the nav bar swallows the page body.
        child: Center(
          heightFactor: 1,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [context.c.primary, context.c.secondary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: context.c.primary.withValues(alpha: 0.36),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(Icons.add_rounded,
                  color: Colors.white, size: 28),
            ),
          ),
        ),
      );
}
