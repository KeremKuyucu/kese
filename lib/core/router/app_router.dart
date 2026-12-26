import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/app_haptics.dart';
import '../../features/accounts/widgets/transfer_form_sheet.dart';
import '../../features/analysis/analysis_screen.dart';
import '../../features/auth/auth_providers.dart';
import '../../features/auth/login_screen.dart';
import '../../features/budgets/budgets_screen.dart';
import '../../features/budgets/widgets/budget_form_sheet.dart';
import '../../features/home/home_edit_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/incomes/widgets/income_form_sheet.dart';
import '../../features/shared/quick_add_sheet.dart';
import '../../features/subscriptions/subscriptions_screen.dart';
import '../../features/subscriptions/widgets/subscription_form_sheet.dart';
import '../../features/transactions/statement_import_screen.dart';
import '../../features/transactions/transactions_screen.dart';
import '../../features/transactions/widgets/expense_form_sheet.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
final _homeNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'homeBranch');
final _transactionsNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'transactionsBranch',
);
final _subscriptionsNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'subscriptionsBranch',
);
final _budgetsNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'budgetsBranch',
);

/// Route path constants.
abstract final class AppRoutes {
  static const String login = '/login';
  static const String loginCallback = '/login-callback';
  static const String home = '/home';
  static const String homeEdit = '/home/edit';
  static const String analysis = '/home/analysis';
  static const String transactions = '/transactions';
  static const String statementImport = '/transactions/import';
  static const String subscriptions = '/subscriptions';
  static const String budgets = '/budgets';
}

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(this.currentUser);

  Object? currentUser;

  void update(Object? nextUser) {
    if (currentUser == nextUser) {
      return;
    }
    currentUser = nextUser;
    notifyListeners();
  }
}

final goRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(
    ref.read(authServiceProvider).currentUser,
  );
  ref.listen(authUserStreamProvider, (_, next) {
    if (next.hasValue) {
      refreshNotifier.update(next.value);
    }
  });
  ref.onDispose(refreshNotifier.dispose);

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.home,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final user = refreshNotifier.currentUser;
      final location = state.matchedLocation;
      final isLoggingIn = location == AppRoutes.login;
      final isCallback = location == AppRoutes.loginCallback;
      if (user == null) {
        return isLoggingIn ? null : AppRoutes.login;
      }
      if (isLoggingIn || isCallback || location == '/') {
        return AppRoutes.home;
      }
      return null;
    },
    errorBuilder: (context, state) {
      final isAuthed = refreshNotifier.currentUser != null;
      if (!isAuthed) {
        return const LoginScreen();
      }
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.explore_off_rounded,
                    size: 48,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Sayfa bulunamadı',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => context.go(AppRoutes.home),
                    icon: const Icon(Icons.home_rounded),
                    label: const Text('Ana Sayfaya Dön'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.loginCallback,
        builder: (context, state) => const LoginScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShellScaffold(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            navigatorKey: _homeNavigatorKey,
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
                routes: [
                  GoRoute(
                    path: 'edit',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, state) => const HomeEditScreen(),
                  ),
                  GoRoute(
                    path: 'analysis',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, state) => const AnalysisScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _transactionsNavigatorKey,
            routes: [
              GoRoute(
                path: AppRoutes.transactions,
                builder: (context, state) => const TransactionsScreen(),
                routes: [
                  GoRoute(
                    path: 'import',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, state) => const StatementImportScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _subscriptionsNavigatorKey,
            routes: [
              GoRoute(
                path: AppRoutes.subscriptions,
                builder: (context, state) => const SubscriptionsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _budgetsNavigatorKey,
            routes: [
              GoRoute(
                path: AppRoutes.budgets,
                builder: (context, state) => const BudgetsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Persistent 4-tab Material 3 navigation shell with global Quick Add FAB.
class AppShellScaffold extends StatelessWidget {
  const AppShellScaffold({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _onDestinationSelected(int index) {
    if (index != navigationShell.currentIndex) {
      AppHaptics.selection();
    }
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          AppHaptics.light();
          showQuickAddSheet(
            context,
            onAddExpense: () => showExpenseFormSheet(context),
            onAddIncome: () => showIncomeFormSheet(context),
            onAddTransfer: () => showTransferFormSheet(context),
            onImportStatement: () => context.push(AppRoutes.statementImport),
            onAddSubscription: () => showSubscriptionFormSheet(context),
            onAddBudget: () => showBudgetFormSheet(context),
          );
        },
        tooltip: 'Hızlı Ekle',
        child: const Icon(Icons.add_rounded, size: 28),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: _onDestinationSelected,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Ana Sayfa',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'İşlemler',
          ),
          NavigationDestination(
            icon: Icon(Icons.autorenew_outlined),
            selectedIcon: Icon(Icons.autorenew_rounded),
            label: 'Abonelikler',
          ),
          NavigationDestination(
            icon: Icon(Icons.pie_chart_outline_rounded),
            selectedIcon: Icon(Icons.pie_chart_rounded),
            label: 'Bütçeler',
          ),
        ],
      ),
    );
  }
}
