import 'dart:async';

import 'package:flutter_finance_tracker/core/theme/app_theme.dart';
import 'package:flutter_finance_tracker/domain/models/account.dart';
import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_finance_tracker/features/accounts/account_balances.dart';
import 'package:flutter_finance_tracker/features/accounts/widgets/account_form_sheet.dart';
import 'package:flutter_finance_tracker/features/budgets/widgets/budget_form_sheet.dart';
import 'package:flutter_finance_tracker/features/subscriptions/subscription_link_providers.dart';
import 'package:flutter_finance_tracker/features/subscriptions/widgets/subscription_form_sheet.dart';
import 'package:flutter_finance_tracker/features/subscriptions/widgets/subscription_link_sheet.dart';
import 'package:flutter_finance_tracker/features/transactions/widgets/expense_form_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/in_memory_repositories.dart';
import '../helpers/test_fixtures.dart';
import '../helpers/test_overrides.dart';

class _SlowLinker implements SubscriptionLinker {
  final done = Completer<void>();

  @override
  Future<void> link(Iterable<SubscriptionLinkSuggestion> links) => done.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Fails the first time something is written.
mixin _FailsOnce {
  bool _hasFailed = false;

  void failOnce() {
    if (_hasFailed) return;
    _hasFailed = true;
    throw Exception('disk full');
  }
}

class _FailingExpenses extends InMemoryExpenseRepository with _FailsOnce {
  _FailingExpenses([List<Expense> items = const []])
    : super(initialExpenses: items);

  @override
  Future<void> addExpense(Expense expense) async {
    await super.addExpense(expense);
    // The record is in, but what follows did not work.
    failOnce();
  }

  @override
  Future<void> updateExpense(Expense expense) async {
    failOnce();
    await super.updateExpense(expense);
  }

  @override
  Future<void> softDeleteExpense(String id) async {
    failOnce();
    await super.softDeleteExpense(id);
  }
}

class _FailingSubscriptions extends InMemorySubscriptionRepository
    with _FailsOnce {
  _FailingSubscriptions() : super(initialSubscriptions: const []);

  @override
  Future<void> addSubscription(Subscription subscription) async {
    failOnce();
    await super.addSubscription(subscription);
  }
}

class _FailingBudgets extends InMemoryBudgetRepository with _FailsOnce {
  _FailingBudgets() : super(initialBudgets: const []);

  @override
  Future<void> addBudget(Budget budget) async {
    failOnce();
    await super.addBudget(budget);
  }
}

class _FailingAccounts extends InMemoryAccountRepository with _FailsOnce {
  _FailingAccounts([List<Account> items = const []])
    : super(initialAccounts: items);

  @override
  Future<void> saveAccounts(List<Account> accounts) async {
    failOnce();
    await super.saveAccounts(accounts);
  }

  @override
  Future<void> softDeleteAccount(String id) async {
    failOnce();
    await super.softDeleteAccount(id);
  }
}

void main() {
  final refDate = DateTime(2026, 12, 21);

  setUpAll(() => initializeDateFormatting('tr_TR'));

  /// Opens [sheet] over a page named "Alt sayfa", which has a page below it.
  Future<void> pumpSheet(
    WidgetTester tester,
    Widget sheet, {
    InMemoryExpenseRepository? expenses,
    InMemorySubscriptionRepository? subscriptions,
    InMemoryBudgetRepository? budgets,
    InMemoryAccountRepository? accounts,
    List<Override> extra = const [],
  }) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...buildMockAppOverrides(
            refDate,
            expenseRepository: expenses,
            subscriptionRepository: subscriptions,
            budgetRepository: budgets,
            accountRepository: accounts,
          ),
          ...extra,
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          theme: AppTheme.dark(),
          locale: const Locale('tr', 'TR'),
          supportedLocales: const [Locale('tr', 'TR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(body: Text('İlk sayfa')),
        ),
      ),
    );
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Alt sayfa')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    unawaited(
      showModalBottomSheet<void>(
        context: tester.element(find.text('Alt sayfa')),
        isScrollControlled: true,
        builder: (_) => sheet,
      ),
    );
    await tester.pumpAndSettle();
  }

  group('closing the link sheet while it saves leaves the page open', () {
    for (final isStillClosing in [false, true]) {
      testWidgets(isStillClosing ? 'as it slides away' : 'once it is gone', (
        tester,
      ) async {
        final linker = _SlowLinker();
        await pumpSheet(
          tester,
          const SubscriptionLinkSheet(),
          extra: [
            subscriptionLinkerProvider.overrideWithValue(linker),
            subscriptionLinkSuggestionsProvider.overrideWithValue([
              SubscriptionLinkSuggestion(
                expense: TestFixtures.expenses(refDate).first,
                subscription: TestFixtures.subscriptions(refDate).first,
              ),
            ]),
          ],
        );
        await tester.tap(find.text('1 harcamayı eşleştir'));
        await tester.pump();
        await tester.tap(find.byTooltip('Kapat'));
        await tester.pump();
        if (isStillClosing) {
          await tester.pump(const Duration(milliseconds: 50));
          expect(find.byType(SubscriptionLinkSheet), findsOneWidget);
        } else {
          await tester.pumpAndSettle();
          expect(find.byType(SubscriptionLinkSheet), findsNothing);
        }
        linker.done.complete();
        await tester.pumpAndSettle();
        expect(find.byType(SubscriptionLinkSheet), findsNothing);
        expect(find.text('Alt sayfa'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('a form that could not save says so and can be used again', () {
    /// Taps [button] twice: the first time fails, the second closes [form].
    Future<void> failThenWork(
      WidgetTester tester, {
      required Type form,
      required String button,
      required String error,
    }) async {
      await tester.ensureVisible(find.text(button));
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(form), findsOneWidget);
      expect(find.text(error), findsOneWidget);

      await tester.ensureVisible(find.text(button));
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(find.byType(form), findsNothing);
      expect(find.text('Alt sayfa'), findsOneWidget);
    }

    testWidgets('new expense, without adding it twice', (tester) async {
      final repo = _FailingExpenses();
      await pumpSheet(tester, const ExpenseFormSheet(), expenses: repo);
      await tester.enterText(find.byType(TextFormField).at(0), 'Kasap');
      await tester.enterText(find.byType(TextFormField).at(1), '100');
      await failThenWork(
        tester,
        form: ExpenseFormSheet,
        button: 'Harcamayı Kaydet',
        error: 'Harcama kaydedilemedi. Tekrar dene.',
      );
      expect(await repo.getExpenses(), hasLength(1));
    });

    testWidgets('changed expense', (tester) async {
      final expense = TestFixtures.expenses(refDate).first;
      final repo = _FailingExpenses([expense]);
      await pumpSheet(
        tester,
        ExpenseFormSheet(initialExpense: expense),
        expenses: repo,
      );
      await tester.enterText(find.byType(TextFormField).at(1), '321');
      await failThenWork(
        tester,
        form: ExpenseFormSheet,
        button: 'Değişiklikleri Kaydet',
        error: 'Harcama kaydedilemedi. Tekrar dene.',
      );
      expect((await repo.getExpenses()).single.amount, 321);
    });

    testWidgets('deleted expense', (tester) async {
      final expense = TestFixtures.expenses(refDate).first;
      final repo = _FailingExpenses([expense]);
      await pumpSheet(
        tester,
        ExpenseFormSheet(initialExpense: expense),
        expenses: repo,
      );
      await failThenWork(
        tester,
        form: ExpenseFormSheet,
        button: 'Harcamayı Sil',
        error: 'Harcama silinemedi. Tekrar dene.',
      );
      expect(await repo.getExpenses(), isEmpty);
    });

    testWidgets('subscription', (tester) async {
      final repo = _FailingSubscriptions();
      await pumpSheet(
        tester,
        const SubscriptionFormSheet(),
        subscriptions: repo,
      );
      await tester.enterText(find.byType(TextFormField).at(0), 'Dergi');
      await tester.enterText(find.byType(TextFormField).at(1), '100');
      await failThenWork(
        tester,
        form: SubscriptionFormSheet,
        button: 'Aboneliği Kaydet',
        error: 'Abonelik kaydedilemedi. Tekrar dene.',
      );
      expect(await repo.getSubscriptions(), hasLength(1));
    });

    testWidgets('budget', (tester) async {
      final repo = _FailingBudgets();
      await pumpSheet(tester, const BudgetFormSheet(), budgets: repo);
      for (final field in find.byType(TextFormField).evaluate().toList()) {
        await tester.enterText(find.byWidget(field.widget), '100');
      }
      await failThenWork(
        tester,
        form: BudgetFormSheet,
        button: 'Bütçeyi Kaydet',
        error: 'Bütçe kaydedilemedi. Tekrar dene.',
      );
      expect(await repo.getBudgets(), hasLength(1));
    });

    testWidgets('new account', (tester) async {
      final repo = _FailingAccounts();
      await pumpSheet(tester, const AccountFormSheet(), accounts: repo);
      await tester.enterText(find.byType(TextFormField).at(0), '100');
      await failThenWork(
        tester,
        form: AccountFormSheet,
        button: 'Kaydet',
        error: 'Hesap kaydedilemedi. Tekrar dene.',
      );
      expect(await repo.getAccounts(), hasLength(1));
    });

    testWidgets('deleted account', (tester) async {
      final account = Account(
        id: 'a',
        name: 'Cüzdan',
        kind: AccountKind.bank,
        balance: 100,
        balanceDate: refDate,
        balanceSetAt: refDate,
        createdAt: refDate,
        updatedAt: refDate,
      );
      final repo = _FailingAccounts([account]);
      await pumpSheet(
        tester,
        AccountFormSheet(
          initial: AccountBalance(
            account: account,
            current: 100,
            laterRecords: 0,
          ),
        ),
        accounts: repo,
      );
      await failThenWork(
        tester,
        form: AccountFormSheet,
        button: 'Hesabı Sil',
        error: 'Hesap silinemedi. Tekrar dene.',
      );
      expect(await repo.getAccounts(), isEmpty);
    });

    testWidgets('links', (tester) async {
      final expense = TestFixtures.expenses(refDate).first;
      final repo = _FailingExpenses([expense]);
      await pumpSheet(
        tester,
        const SubscriptionLinkSheet(),
        expenses: repo,
        extra: [
          subscriptionLinkSuggestionsProvider.overrideWithValue([
            SubscriptionLinkSuggestion(
              expense: expense,
              subscription: TestFixtures.subscriptions(refDate).first,
            ),
          ]),
        ],
      );
      await failThenWork(
        tester,
        form: SubscriptionLinkSheet,
        button: '1 harcamayı eşleştir',
        error: 'Harcamalar eşleştirilemedi. Tekrar dene.',
      );
      expect((await repo.getExpenses()).single.subscriptionId, isNotNull);
    });
  });
}
