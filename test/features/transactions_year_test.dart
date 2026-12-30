import 'package:flutter_finance_tracker/app.dart';
import 'package:flutter_finance_tracker/core/router/app_router.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/domain/models/account.dart';
import 'package:flutter_finance_tracker/domain/models/cpi_index.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/transfer.dart';
import 'package:flutter_finance_tracker/features/accounts/transfers_providers.dart';
import 'package:flutter_finance_tracker/features/incomes/incomes_providers.dart';
import 'package:flutter_finance_tracker/features/transactions/transactions_providers.dart';
import 'package:flutter_finance_tracker/features/transactions/widgets/expense_form_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/in_memory_repositories.dart';
import '../helpers/test_overrides.dart';

final _now = DateTime(2026, 12, 15, 12);

Expense _expense(
  String name,
  DateTime date,
  double amount, {
  String category = 'Market',
  String? accountId,
}) => Expense(
  id: '$name-$date',
  date: date,
  description: name,
  amount: amount,
  category: category,
  accountId: accountId,
  createdAt: date,
  updatedAt: date,
);

Income _income(
  String name,
  DateTime date,
  double amount, {
  String category = 'Maaş',
  String? accountId,
}) => Income(
  id: '$name-$date',
  date: date,
  description: name,
  amount: amount,
  category: category,
  accountId: accountId,
  createdAt: date,
  updatedAt: date,
);

Transfer _transfer(DateTime date, double amount, {String? from}) => Transfer(
  id: 'transfer-$date',
  date: date,
  amount: amount,
  fromAccountId: from,
  createdAt: date,
  updatedAt: date,
);

final _expenses = [
  _expense('Eski Market', DateTime(2024, 7, 1), 7),
  _expense('Yılbaşı Market', DateTime(2025, 12, 31), 1000),
  _expense('Ocak Market', DateTime(2026, 1, 1), 100, accountId: 'enpara'),
  _expense('Köşe Kafe', DateTime(2026, 6, 10), 300, category: 'Yeme-İçme'),
  _expense('Aralık Market', DateTime(2026, 12, 31), 50),
  _expense('Gelecek Market', DateTime(2027, 1, 1), 5000),
];

final _incomes = [
  _income('Eski maaş', DateTime(2025, 12, 1), 10000),
  _income('Ocak maaşı', DateTime(2026, 1, 1), 20000, accountId: 'enpara'),
  _income('Aralık maaşı', DateTime(2026, 12, 1), 30000),
  // Comes back in another month than that of the purchase.
  _income('Köşe Kafe', DateTime(2026, 8, 5), 120, category: 'İade'),
];

final _transfers = [
  _transfer(DateTime(2025, 12, 31), 1),
  _transfer(DateTime(2026, 1, 1), 2, from: 'enpara'),
  _transfer(DateTime(2026, 12, 31), 3),
];

void main() {
  group('the view data', () {
    late ProviderContainer container;
    late TransactionsFilterNotifier filter;

    setUp(() async {
      container = ProviderContainer(
        overrides: [
          expensesStreamProvider.overrideWith((_) => Stream.value(_expenses)),
          incomesStreamProvider.overrideWith((_) => Stream.value(_incomes)),
          transfersStreamProvider.overrideWith((_) => Stream.value(_transfers)),
          accountsStreamProvider.overrideWith((_) => Stream.value([])),
          cpiIndicesStreamProvider.overrideWith(
            (_) => Stream.value(const [
              CpiIndex(period: '2026-01', indexValue: 100),
              CpiIndex(period: '2026-06', indexValue: 150),
              CpiIndex(period: '2026-12', indexValue: 300),
            ]),
          ),
          nowProvider.overrideWithValue(_now),
        ],
      );
      addTearDown(container.dispose);
      container
        ..listen(transactionsViewDataProvider, (_, _) {})
        ..listen(incomesViewDataProvider, (_, _) {})
        ..listen(transfersViewDataProvider, (_, _) {});
      await container.read(expensesStreamProvider.future);
      await container.read(incomesStreamProvider.future);
      await container.read(transfersStreamProvider.future);
      await container.read(cpiIndicesStreamProvider.future);
      filter = container.read(transactionsFilterProvider.notifier);
    });

    TransactionsViewData view() =>
        container.read(transactionsViewDataProvider).requireValue;
    List<String> names() => [
      for (final item in view().items) item.expense.description,
    ];
    IncomesViewData incomes() =>
        container.read(incomesViewDataProvider).requireValue;
    List<double> transfers() => [
      for (final item in container.read(transfersViewDataProvider).requireValue)
        item.transfer.amount,
    ];

    test('starts with the month', () {
      expect(
        container.read(transactionsFilterProvider).period,
        TransactionsPeriod.month,
      );
      expect(names(), ['Aralık Market']);
      expect(incomes().total, 30000);
      expect(transfers(), [3]);
    });

    test('a year holds all of its records and no others', () {
      filter.setPeriod(TransactionsPeriod.year);
      expect(names(), ['Aralık Market', 'Köşe Kafe', 'Ocak Market']);
      expect((view().totalAmount, view().refundTotal), (330, 120));
      expect((view().topCategory, view().topCategoryAmount), (
        'Yeme-İçme',
        180,
      ));
      expect(
        [for (final c in view().categories) (c.category.key, c.amount)],
        [('Yeme-İçme', 180), ('Market', 150)],
      );
      expect((incomes().total, incomes().refundTotal), (50000, 120));
      expect(transfers(), unorderedEquals([2, 3]));
    });

    test('the year can be changed without losing the month', () {
      filter.selectMonth(DateTime(2026, 6));
      filter.setPeriod(TransactionsPeriod.year);
      filter.selectYear(2025);
      expect(names(), ['Yılbaşı Market']);
      expect(view().totalAmount, 1000);
      expect(incomes().total, 10000);
      expect(transfers(), [1]);

      filter.selectYear(2023);
      expect((view().count, view().periodHasAnyExpenses), (0, false));

      filter.setPeriod(TransactionsPeriod.month);
      expect(names(), ['Köşe Kafe']);
    });

    test('a year starts as that of the month', () {
      filter.selectMonth(DateTime(2025, 12));
      filter.setPeriod(TransactionsPeriod.year);
      expect(container.read(transactionsFilterProvider).selectedYear, 2025);
    });

    test('showing a record goes back to its month', () {
      filter.setPeriod(TransactionsPeriod.year);
      filter.showMonth(TransactionsTab.incomes, DateTime(2026, 1, 20));
      expect(incomes().items.single.description, 'Ocak maaşı');
    });

    test('filters and sorting work within the year', () {
      filter.setPeriod(TransactionsPeriod.year);
      filter.setCategory('Market');
      expect(names(), ['Aralık Market', 'Ocak Market']);
      expect(view().totalAmount, 150);
      filter.setCategory(null);

      filter.setAccount('enpara');
      expect(names(), ['Ocak Market']);
      expect(incomes().total, 20000);
      expect(transfers(), [2]);
      filter.setAccount(null);

      filter.setSort(ExpenseSort.amountDesc);
      expect(names(), ['Köşe Kafe', 'Ocak Market', 'Aralık Market']);
      filter.setSort(ExpenseSort.dateAsc);
      expect(names(), ['Ocak Market', 'Köşe Kafe', 'Aralık Market']);
    });

    test('a search looks through all years or only the selected one', () {
      filter.setPeriod(TransactionsPeriod.year);
      filter.setSearchQuery('market');
      expect(view().count, 5);
      filter.setSearchAllMonths(false);
      expect(names(), ['Aralık Market', 'Ocak Market']);
    });

    test('real amounts are converted from the month of each expense', () {
      filter.setPeriod(TransactionsPeriod.year);
      filter.toggleRealCpi();
      // 100 × 3 in January, 300 × 2 in June, 50 in December. The refund counts
      // at the prices of its purchase: 120 × 2.
      expect(view().totalAmount, closeTo(300 + 600 + 50 - 240, 0.001));
      expect(view().basePeriod, '2026-12');
    });

    test('years with records can be chosen, in any tab', () {
      expect(container.read(transactionYearsProvider), (
        first: 2024,
        last: 2027,
      ));
    });

    test('a new record starts in the empty period on screen', () {
      DateTime initial() =>
          container.read(transactionsFilterProvider).initialDateFor(_now);
      expect(initial(), DateTime(2026, 12));
      filter.setPeriod(TransactionsPeriod.year);
      expect(initial(), _now);
      filter.selectYear(2025);
      expect(initial(), DateTime(2025));
    });
  });

  group('the screen', () {
    Future<ProviderContainer> pump(
      WidgetTester tester, {
      List<Expense>? expenses,
      List<Income>? incomes,
      List<Transfer>? transfers,
    }) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final container = ProviderContainer(
        overrides: buildMockAppOverrides(
          _now,
          expenseRepository: InMemoryExpenseRepository(
            initialExpenses: expenses ?? _expenses,
          ),
          incomes: incomes ?? _incomes,
          transfers: transfers ?? _transfers,
          accounts: [
            Account(
              id: 'enpara',
              name: 'Enpara',
              balance: 0,
              balanceDate: _now,
              balanceSetAt: _now,
              createdAt: _now,
              updatedAt: _now,
            ),
          ],
        ),
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const FinanceTrackerApp(),
        ),
      );
      await tester.pumpAndSettle();
      container.read(goRouterProvider).go(AppRoutes.transactions);
      await tester.pumpAndSettle();
      return container;
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    testWidgets('switches between months and years at 360 wide', (
      tester,
    ) async {
      await pump(tester);
      expect(find.byTooltip('Önceki yıl'), findsNothing);
      expect(find.text('₺50,00'), findsWidgets);

      await tap(tester, find.text('Yıllık'));
      expect(find.text('2026'), findsOneWidget);
      expect(find.text('Kasım'), findsNothing);
      expect(find.text('₺330,00'), findsOneWidget);

      await tap(tester, find.byTooltip('Önceki yıl'));
      expect(find.text('2025'), findsOneWidget);
      expect(find.text('₺1.000,00'), findsWidgets);
      await tap(tester, find.byTooltip('Önceki yıl'));
      expect(find.text('2024'), findsOneWidget);
      // Nothing was recorded before.
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byIcon(Icons.chevron_left_rounded),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      await tap(tester, find.text('Gelirler'));
      expect(find.text('2024 için gelir yok.'), findsOneWidget);
      await tap(tester, find.text('Aktarmalar'));
      expect(find.text('2024 için aktarma yok.'), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        await tap(tester, find.byTooltip('Sonraki yıl'));
      }
      expect(find.text('2026'), findsOneWidget);
      expect(find.textContaining('1 Ocak 2026'), findsOneWidget);

      await tap(tester, find.text('Aylık'));
      expect(find.byTooltip('Önceki yıl'), findsNothing);
      // The month tabs are back at the selected month.
      expect(find.text('Aralık').hitTestable(), findsOneWidget);
    });

    testWidgets('names the year in the search and category texts', (
      tester,
    ) async {
      final container = await pump(tester);
      await tap(tester, find.text('Yıllık'));
      await tap(tester, find.text('En Çok Harcanan'));
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('2026'),
        ),
        findsOneWidget,
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'market');
      await tester.pumpAndSettle();
      expect(find.text('Tüm yıllar'), findsOneWidget);
      await tap(tester, find.text('Yalnızca 2026'));
      expect(
        container.read(transactionsViewDataProvider).requireValue.count,
        2,
      );
    });

    testWidgets('adds an expense to an empty year', (tester) async {
      await pump(tester, expenses: const []);
      await tap(tester, find.text('Yıllık'));
      await tap(tester, find.byTooltip('Önceki yıl'));
      expect(find.text('2025 için işlem yok.'), findsOneWidget);
      await tap(tester, find.text('Harcama Ekle'));
      expect(
        tester.widget<ExpenseFormSheet>(find.byType(ExpenseFormSheet)),
        isA<ExpenseFormSheet>().having(
          (sheet) => sheet.initialDate,
          'initialDate',
          DateTime(2025),
        ),
      );
    });

    testWidgets('fits large text at 360 wide', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, expenses: const []);
      // The home screen is not what is tested here.
      tester.takeException();
      await tester.tap(find.text('Yıllık'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Önceki yıl'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('only builds the rows of a long year that are on screen', (
      tester,
    ) async {
      DateTime day(int i) => DateTime(2026, 1, 1 + i % 120);
      final container = await pump(
        tester,
        expenses: [
          for (var i = 0; i < 300; i++) _expense('Harcama $i', day(i), 1),
        ],
        incomes: [
          for (var i = 0; i < 120; i++) _income('Gelir $i', day(i), 1),
        ],
        transfers: [
          for (var i = 0; i < 120; i++) _transfer(day(i), 1),
        ],
      );
      await tap(tester, find.text('Yıllık'));
      expect(
        container.read(transactionsViewDataProvider).requireValue.count,
        300,
      );
      for (final (tab, last) in [
        (TransactionsTab.expenses, 'Harcama 0'),
        (TransactionsTab.incomes, 'Gelir'),
        (TransactionsTab.transfers, '1 Ocak 2026'),
      ]) {
        container.read(transactionsFilterProvider.notifier).setTab(tab);
        await tester.pumpAndSettle();
        expect(
          find.byType(ListTile, skipOffstage: false).evaluate().length,
          lessThan(30),
        );
        final list = tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              ).first,
            )
            .position;
        // The length is estimated until the end is reached.
        for (var i = 0; i < 20 && list.extentAfter > 0; i++) {
          list.jumpTo(list.maxScrollExtent);
          await tester.pump();
        }
        expect(find.textContaining(last), findsWidgets);
        expect(tester.takeException(), isNull);
        list.jumpTo(0);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('a category lists its expenses in parts', (tester) async {
      await pump(
        tester,
        expenses: [
          for (var i = 0; i < 120; i++)
            _expense('Harcama $i', DateTime(2026, 1, 1 + i), 1000.0 - i),
        ],
      );
      await tap(tester, find.text('Yıllık'));
      await tap(tester, find.text('En Çok Harcanan'));
      Finder inSheet(String text) => find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(text),
      );
      await tap(tester, inSheet('Pazar / Market'));
      expect(inSheet('Harcama 99'), findsOneWidget);
      expect(inSheet('Harcama 100'), findsNothing);
      await tap(tester, inSheet('Daha fazla göster (20)'));
      expect(inSheet('Harcama 119'), findsOneWidget);
      expect(find.textContaining('Daha fazla göster'), findsNothing);
    });
  });
}
