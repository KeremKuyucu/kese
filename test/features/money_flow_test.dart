import 'package:flutter_finance_tracker/core/constants/categories.dart';
import 'package:flutter_finance_tracker/core/utils/cpi_calculator.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/domain/models/cpi_index.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_finance_tracker/features/analysis/analysis_providers.dart';
import 'package:flutter_finance_tracker/features/budgets/budgets_providers.dart';
import 'package:flutter_finance_tracker/features/home/home_providers.dart';
import 'package:flutter_finance_tracker/features/incomes/incomes_providers.dart';
import 'package:flutter_finance_tracker/features/transactions/money_flow.dart';
import 'package:flutter_finance_tracker/features/transactions/transactions_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 15, 12);

  Expense expense(String name, double amount, String category, [String? group]) {
    return Expense(
      id: '$name-$amount',
      date: DateTime(2026, 12, 3),
      description: name,
      amount: amount,
      category: category,
      subcategory: group,
      createdAt: now,
      updatedAt: now,
    );
  }

  Income income(String name, double amount, [String category = 'İade']) {
    return Income(
      id: '$name-$amount',
      date: DateTime(2026, 12, 5),
      description: name,
      amount: amount,
      category: category,
      createdAt: now,
      updatedAt: now,
    );
  }

  final expenses = [
    expense('Köşe Dükkan', 200, 'Yeme-İçme', 'Kafe'),
    expense('YouTube', 100, 'Eğlence'),
  ];
  final incomes = [
    income('Maaş', 20000, 'Maaş'),
    // Known only because the user put this shop into a category before.
    income('Köşe Dükkan', 50),
    income('10. Yıl Cashback', 30),
  ];

  test('a refund goes to the category of its shop, if that is known', () {
    final flow = MoneyFlow.from(expenses, incomes);
    expect(flow.earnings.single.category, 'Maaş');
    expect(flow.refunds.map((r) => (r.amount, r.category, r.subcategory)), [
      (-50, 'Yeme-İçme', 'Kafe'),
      (-30, IncomeCategories.refund, null),
    ]);
  });

  test('the words of a cashback can name its category', () {
    final refund = MoneyFlow.from(const [], [
      income('Yapay Zeka Cashback', 195),
    ]).refunds.single;
    expect((refund.category, refund.subcategory), ('Teknoloji', 'Yapay Zeka'));
  });

  test('every screen counts refunds as less spending, not as income', () async {
    final container = ProviderContainer(
      overrides: [
        expensesStreamProvider.overrideWith((ref) => Stream.value(expenses)),
        incomesStreamProvider.overrideWith((ref) => Stream.value(incomes)),
        subscriptionsStreamProvider.overrideWith((ref) => Stream.value([])),
        cpiIndicesStreamProvider.overrideWith((ref) => Stream.value([])),
        nowProvider.overrideWithValue(now),
      ],
    );
    addTearDown(container.dispose);
    container.listen(homeDashboardStatsProvider, (_, _) {});
    await container.read(expensesStreamProvider.future);
    await container.read(incomesStreamProvider.future);

    final home = container.read(homeDashboardStatsProvider).requireValue;
    expect(home.monthlyExpenseTotal, 220);
    expect(home.monthlyExpenseCount, 2);
    expect(home.monthlyIncomeTotal, 20000);
    expect(home.monthlyBalance, 19780);
    expect((home.topCategory, home.topCategoryAmount), ('Yeme-İçme', 150));
    expect(home.last30DaysPoints.last.total, 220);
    expect(home.recentExpenses.length, 2);

    final view = container.read(transactionsViewDataProvider).requireValue;
    expect((view.totalAmount, view.refundTotal, view.count), (220, 80, 2));
    final list = container.read(incomesViewDataProvider).requireValue;
    expect((list.total, list.refundTotal, list.items.length), (20000, 80, 3));

    // Only the refund of the chosen category counts while filtering.
    container
        .read(transactionsFilterProvider.notifier)
        .setCategory('Yeme-İçme');
    final food = container.read(transactionsViewDataProvider).requireValue;
    expect((food.totalAmount, food.refundTotal), (150, 50));

    // The list of categories stays whole and adds up to the month.
    expect(food.categories.map((c) => (c.category.key, c.amount)), [
      ('Yeme-İçme', 150),
      ('Eğlence', 100),
    ]);
    expect(
      food.categories.first.items.map((i) => (i.displayAmount, i.netAmount)),
      [(200, 150)],
    );
    expect(food.otherRefunds, 30);
  });

  group('subscriptions waiting to be paid this month', () {
    Future<double> pendingOn(
      DateTime today, {
      required BillingCycle cycle,
      required DateTime renewal,
      double price = 100,
      List<DateTime> charges = const [],
    }) async {
      final container = ProviderContainer(
        overrides: [
          expensesStreamProvider.overrideWith(
            (ref) => Stream.value([
              for (final (i, date) in charges.indexed)
                expense(
                  'Ödeme $i',
                  price,
                  'Eğlence',
                ).copyWith(date: date, subscriptionId: 's'),
            ]),
          ),
          incomesStreamProvider.overrideWith((ref) => Stream.value([])),
          subscriptionsStreamProvider.overrideWith(
            (ref) => Stream.value([
              Subscription(
                id: 's',
                name: 'S',
                price: price,
                billingCycle: cycle,
                renewalDate: renewal,
                createdAt: now,
                updatedAt: now,
              ),
            ]),
          ),
          nowProvider.overrideWithValue(today),
        ],
      );
      addTearDown(container.dispose);
      container.listen(homeDashboardStatsProvider, (_, _) {});
      await container.read(expensesStreamProvider.future);
      await container.read(incomesStreamProvider.future);
      await container.read(subscriptionsStreamProvider.future);
      return container
          .read(homeDashboardStatsProvider)
          .requireValue
          .pendingSubscriptions;
    }

    test('a yearly one counts in full, only in its month', () async {
      Future<double> on(DateTime today, {List<DateTime> charges = const []}) =>
          pendingOn(
            today,
            cycle: BillingCycle.yearly,
            renewal: DateTime(2027, 3, 15),
            price: 1200,
            charges: charges,
          );
      expect(await on(DateTime(2026, 12, 21)), 0);
      expect(await on(DateTime(2027, 2, 28)), 0);
      expect(await on(DateTime(2027, 3, 1)), 1200);
      // Its day has passed and no expense shows it.
      expect(await on(DateTime(2027, 3, 31)), 1200);
      expect(
        await on(DateTime(2027, 3, 20), charges: [DateTime(2027, 3, 14)]),
        0,
      );
      // What was left unpaid does not follow into the next months.
      expect(await on(DateTime(2027, 4)), 0);
    });

    test('a weekly one counts each week that is left', () async {
      Future<double> on(DateTime renewal, [List<DateTime> charges = const []]) =>
          pendingOn(
            DateTime(2026, 12, 9),
            cycle: BillingCycle.weekly,
            renewal: renewal,
            charges: charges,
          );
      expect(await on(DateTime(2026, 12, 14), [DateTime(2026, 12, 7)]), 300);
      // The renewal date did not follow the payment.
      expect(await on(DateTime(2026, 12, 7), [DateTime(2026, 12, 8)]), 300);
      expect(await on(DateTime(2026, 12, 7)), 400);
      expect(await on(DateTime(2027, 1, 4)), 0);
    });

    test('a monthly one counts until its payment shows', () async {
      Future<double> on(DateTime renewal, [List<DateTime> charges = const []]) =>
          pendingOn(
            now,
            cycle: BillingCycle.monthly,
            renewal: renewal,
            charges: charges,
          );
      expect(await on(DateTime(2026, 12, 25)), 100);
      expect(await on(DateTime(2026, 12, 5)), 100);
      expect(await on(DateTime(2027, 1, 5)), 0);
      // Unpaid for months: this month's renewal is the one that counts.
      expect(await on(DateTime(2026, 9, 5)), 100);
      // Paid some days before the date that was entered.
      expect(await on(DateTime(2026, 12, 25), [DateTime(2026, 12, 15)]), 0);
      // The one of November came late, so December's is still to come.
      expect(await on(DateTime(2026, 12, 30), [DateTime(2026, 12, 1)]), 100);
    });
  });

  test('a category lists the refunds it cannot put on a purchase last', () async {
    final container = ProviderContainer(
      overrides: [
        expensesStreamProvider.overrideWith(
          (ref) => Stream.value([
            ...expenses,
            // Bought in the month before its refund.
            expense('Eski Dükkan', 80, 'Eğlence').copyWith(
              date: DateTime(2026, 11, 28),
            ),
          ]),
        ),
        incomesStreamProvider.overrideWith(
          (ref) => Stream.value([
            income('YouTube', 25),
            income('Eski Dükkan', 60),
          ]),
        ),
        cpiIndicesStreamProvider.overrideWith((ref) => Stream.value([])),
        nowProvider.overrideWithValue(now),
      ],
    );
    addTearDown(container.dispose);
    container.listen(transactionsViewDataProvider, (_, _) {});
    await container.read(expensesStreamProvider.future);
    await container.read(incomesStreamProvider.future);
    CategorySpending fun() => container
        .read(transactionsViewDataProvider)
        .requireValue
        .categories
        .singleWhere((c) => c.category.key == 'Eğlence');
    List<(String, double, double?)> rows() => [
      for (final item in fun().items)
        (item.expense.description, item.displayAmount, item.netAmount),
    ];

    expect(rows(), [('YouTube', 100, 75), ('Eski Dükkan', -60, null)]);
    expect(fun().amount, 15);

    // November did not get the money back yet.
    container
        .read(transactionsFilterProvider.notifier)
        .selectMonth(DateTime(2026, 11));
    expect(rows(), [('Eski Dükkan', 80, null)]);
    expect(fun().amount, 80);
  });

  test('budgets only get back what belongs to their categories', () {
    double spentFor(List<String> categories) => computeBudgetsWithProgress(
      budgets: [
        Budget(
          id: 'b',
          name: 'b',
          budgetType: BudgetType.expense,
          amountLimit: 1000,
          startDate: DateTime(2026, 12),
          categoryFilterMode: categories.isEmpty
              ? CategoryFilterMode.all
              : CategoryFilterMode.include,
          categories: categories,
          createdAt: now,
          updatedAt: now,
        ),
      ],
      expenses: MoneyFlow.from(expenses, incomes).spending,
      incomes: const [],
      referenceDate: now,
    ).single.currentAmount;

    expect(spentFor([]), 220);
    expect(spentFor(['Yeme-İçme']), 150);
    expect(spentFor(['Eğlence']), 100);
  });

  test('the analysis lists refunds that no category can absorb', () {
    final flow = MoneyFlow.from(expenses, [
      ...incomes,
      // More came back than was bought this month.
      income('YouTube', 140),
    ]);
    final data = computeAnalysis(
      expenses: flow.spending,
      incomes: flow.earnings,
      cpi: CpiCalculator(const []),
      now: now,
      selectedMonth: now,
      monthCount: 6,
      base: ComparisonBase.previousMonth,
    );
    expect(data.selected.expense, 80);
    expect(data.selected.income, 20000);
    expect(data.categories.single.amount, 150);
    expect(data.otherRefunds, 70);
    expect(data.comparison.current, 80);
  });

  test('a refund of another month cancels its purchase in real prices', () async {
    final container = ProviderContainer(
      overrides: [
        expensesStreamProvider.overrideWith(
          (ref) => Stream.value([
            expense('Dükkan', 100, 'Eğlence').copyWith(
              date: DateTime(2026, 11, 28),
            ),
          ]),
        ),
        incomesStreamProvider.overrideWith(
          (ref) => Stream.value([income('Dükkan', 100)]),
        ),
        cpiIndicesStreamProvider.overrideWith(
          (ref) => Stream.value(const [
            CpiIndex(period: '2026-11', indexValue: 100),
            CpiIndex(period: '2026-12', indexValue: 125),
          ]),
        ),
        nowProvider.overrideWithValue(now),
      ],
    );
    addTearDown(container.dispose);
    container.listen(transactionsViewDataProvider, (_, _) {});
    await container.read(expensesStreamProvider.future);
    await container.read(incomesStreamProvider.future);
    await container.read(cpiIndicesStreamProvider.future);
    final filter = container.read(transactionsFilterProvider.notifier);
    TransactionsViewData view() =>
        container.read(transactionsViewDataProvider).requireValue;

    filter.setRealCpi(true);
    filter.setSearchQuery('dükkan');
    final listed = view().items.single;
    final inCategory = view().categories.single;
    expect(listed.displayAmount, 125);
    expect(listed.netLabel, 'iade edildi');
    expect(inCategory.items.single.netLabel, 'iade edildi');
    expect(inCategory.amount, closeTo(0, 0.001));
    expect(view().totalAmount, closeTo(0, 0.001));

    // On its own, it is what came back in December.
    filter.setSearchQuery('');
    expect(view().totalAmount, -100);
  });

  test('the chart has every day when the clocks change', () async {
    // Turkey still changed its clocks then, on 8 November. Where they did not,
    // this cannot fail.
    final today = DateTime(2015, 11, 15, 12);
    final container = ProviderContainer(
      overrides: [
        expensesStreamProvider.overrideWith(
          (ref) => Stream.value([
            expense('Önce', 100, 'Eğlence').copyWith(
              date: DateTime(2015, 11, 6),
            ),
            expense('Sonra', 40, 'Eğlence').copyWith(
              date: DateTime(2015, 11, 12),
            ),
          ]),
        ),
        incomesStreamProvider.overrideWith((ref) => Stream.value([])),
        subscriptionsStreamProvider.overrideWith((ref) => Stream.value([])),
        nowProvider.overrideWithValue(today),
      ],
    );
    addTearDown(container.dispose);
    container.listen(homeDashboardStatsProvider, (_, _) {});
    await container.read(expensesStreamProvider.future);
    await container.read(incomesStreamProvider.future);
    final points = container
        .read(homeDashboardStatsProvider)
        .requireValue
        .last30DaysPoints;
    expect(points, hasLength(30));
    expect(points.first.date, DateTime(2015, 10, 17));
    expect(points.last.total, 140);
    expect(
      points.singleWhere((p) => p.date == DateTime(2015, 11, 6)).total,
      100,
    );
  });
}
