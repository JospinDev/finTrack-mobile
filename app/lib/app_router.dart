import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/database/enums.dart';
import 'features/dashboard/dashboard_page.dart';
import 'features/goals/goals_page.dart';
import 'features/persons/person_detail_page.dart';
import 'features/persons/persons_page.dart';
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
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/dashboard',
              builder: (_, _) => const DashboardPage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/wallets',
              builder: (_, _) => const WalletsPage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/reports',
              builder: (_, _) => const ReportsPage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/profile',
              builder: (_, _) => const ProfilePage(),
            ),
          ],
        ),
      ],
    ),

    // ── Wallets ──────────────────────────────────────────────────────────
    GoRoute(
      path: '/wallets/new',
      builder: (_, _) => const WalletFormPage(),
    ),
    GoRoute(
      path: '/wallets/:id',
      builder: (_, state) =>
          WalletDetailPage(walletId: state.pathParameters['id']!),
      routes: [
        GoRoute(
          path: 'edit',
          builder: (_, state) =>
              WalletFormPage(walletId: state.pathParameters['id']),
        ),
      ],
    ),

    // ── People ───────────────────────────────────────────────────────────
    GoRoute(
      path: '/persons',
      builder: (_, _) => const PersonsPage(),
    ),
    GoRoute(
      path: '/persons/:id',
      builder: (_, state) =>
          PersonDetailPage(personId: state.pathParameters['id']!),
    ),

    // ── Transactions ─────────────────────────────────────────────────────
    GoRoute(
      path: '/tx/new',
      builder: (_, state) => TransactionFormPage(
        initialType: TxType.parse(
          state.uri.queryParameters['type'] ?? TxType.expense.name,
        ),
        presetWalletId: state.uri.queryParameters['wallet'],
      ),
    ),
    GoRoute(
      path: '/tx/:id',
      builder: (_, state) =>
          TransactionDetailPage(transactionId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/history',
      builder: (_, _) => const HistoryPage(),
    ),

    // ── Goals ────────────────────────────────────────────────────────────
    GoRoute(
      path: '/goals',
      builder: (_, _) => const GoalsPage(),
    ),

    // ── Settings ─────────────────────────────────────────────────────────
    GoRoute(
      path: '/settings',
      builder: (_, _) => const SettingsPage(),
    ),
    GoRoute(
      path: '/security',
      builder: (_, _) => const SecurityPage(),
    ),
    GoRoute(
      path: '/backup',
      builder: (_, _) => const BackupPage(),
    ),
    GoRoute(
      path: '/audit',
      builder: (_, _) => const AuditPage(),
    ),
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
