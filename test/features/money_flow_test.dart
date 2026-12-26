import 'package:flutter_finance_tracker/core/constants/categories.dart';
import 'package:flutter_finance_tracker/core/utils/cpi_calculator.dart';
import 'package:flutter_finance_tracker/data/providers/repository_providers.dart';
import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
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
}
