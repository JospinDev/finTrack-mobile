import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/database/enums.dart';
import 'features/budgets/budgets_page.dart';
import 'features/dashboard/dashboard_page.dart';
import 'features/debts/debts_page.dart';
import 'features/goals/goals_page.dart';
import 'features/insights/assistant_page.dart';
import 'features/persons/person_detail_page.dart';
import 'features/persons/persons_page.dart';
import 'features/recurring/recurring_page.dart';
import 'features/reports/analytics_page.dart';
import 'features/reports/reports_page.dart';
import 'features/settings/audit_page.dart';
import 'features/settings/backup_page.dart';
import 'features/settings/profile_page.dart';
import 'features/settings/settings_page.dart';
import 'features/shell/app_shell.dart';
import 'features/transactions/history_page.dart';
import 'features/transactions/transaction_detail_page.dart';
import 'features/transactions/transaction_form_page.dart';
import 'features/wallets/wallet_detail_page.dart';
import 'features/wallets/wallet_form_page.dart';
import 'features/wallets/wallets_page.dart';

/// Pushed screens arrive with a fade and a short upward glide, and the screen
/// underneath recedes slightly — depth without the heavy zoom of the
/// platform default. Hero flights (wallet cards, receipts) ride on top.
CustomTransitionPage<void> _page(GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      transitionsBuilder: (context, animation, secondary, child) {
        final inCurve =
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        final outCurve =
            CurvedAnimation(parent: secondary, curve: Curves.easeInCubic);
        return FadeTransition(
          opacity: Tween<double>(begin: 1, end: 0.92).animate(outCurve),
          child: ScaleTransition(
            scale: Tween<double>(begin: 1, end: 0.97).animate(outCurve),
            child: FadeTransition(
              opacity: inCurve,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.04),
                  end: Offset.zero,
                ).animate(inCurve),
                child: child,
              ),
            ),
          ),
        );
      },
    );

GoRoute _route(String path, Widget Function(GoRouterState) build,
        {List<RouteBase> routes = const []}) =>
    GoRoute(
      path: path,
      pageBuilder: (_, state) => _page(state, build(state)),
      routes: routes,
    );

/// Routes.
///
/// The four tabs keep independent navigation stacks (a wallet opened from the
/// Cartes tab stays there when the user hops to Rapports and back), while
/// forms and detail screens push over the whole shell so they get the full
/// height and a clear back affordance.
final appRouter = GoRouter(
  initialLocation: '/dashboard',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(navigationShell: shell),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/dashboard', builder: (_, _) => const DashboardPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/wallets', builder: (_, _) => const WalletsPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/reports', builder: (_, _) => const ReportsPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/profile', builder: (_, _) => const ProfilePage()),
        ]),
      ],
    ),

    // ── Wallets ──────────────────────────────────────────────────────────
    _route('/wallets/new', (_) => const WalletFormPage()),
    _route(
      '/wallets/:id',
      (s) => WalletDetailPage(
        walletId: s.pathParameters['id']!,
        heroTag: s.extra is String ? s.extra! as String : null,
      ),
      routes: [
        _route('edit', (s) => WalletFormPage(walletId: s.pathParameters['id'])),
      ],
    ),

    // ── People ───────────────────────────────────────────────────────────
    _route('/persons', (_) => const PersonsPage()),
    _route('/persons/:id',
        (s) => PersonDetailPage(personId: s.pathParameters['id']!)),

    // ── Transactions ─────────────────────────────────────────────────────
    _route(
      '/tx/new',
      (s) => TransactionFormPage(
        initialType: TxType.parse(
            s.uri.queryParameters['type'] ?? TxType.expense.name),
        presetWalletId: s.uri.queryParameters['wallet'],
      ),
    ),
    _route('/tx/:id',
        (s) => TransactionDetailPage(transactionId: s.pathParameters['id']!)),
    _route('/history', (_) => const HistoryPage()),

    // ── V2: planning ─────────────────────────────────────────────────────
    _route('/goals', (_) => const GoalsPage()),
    _route('/budgets', (_) => const BudgetsPage()),
    _route('/debts',
        (s) => DebtsPage(openNew: s.uri.queryParameters['new'] == '1')),
    _route('/recurring',
        (s) => RecurringPage(openNew: s.uri.queryParameters['new'] == '1')),

    // ── V3: intelligence ─────────────────────────────────────────────────
    _route('/assistant', (_) => const AssistantPage()),
    _route('/analytics', (_) => const AnalyticsPage()),

    // ── Settings ─────────────────────────────────────────────────────────
    _route('/settings', (_) => const SettingsPage()),
    _route('/security', (_) => const SecurityPage()),
    _route('/backup', (_) => const BackupPage()),
    _route('/audit', (_) => const AuditPage()),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.explore_off_rounded, size: 40),
            const SizedBox(height: 16),
            Text('Écran introuvable : ${state.uri}'),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => context.go('/dashboard'),
              child: const Text('Retour à l’accueil'),
            ),
          ],
        ),
      ),
    ),
  ),
);
