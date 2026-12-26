import 'package:flutter_finance_tracker/core/utils/cpi_calculator.dart';
import 'package:flutter_finance_tracker/domain/models/budget.dart';
import 'package:flutter_finance_tracker/domain/models/cpi_index.dart';
import 'package:flutter_finance_tracker/domain/models/expense.dart';
import 'package:flutter_finance_tracker/domain/models/income.dart';
import 'package:flutter_finance_tracker/domain/models/subscription.dart';
import 'package:flutter_finance_tracker/features/analysis/analysis_providers.dart';
import 'package:flutter_finance_tracker/features/budgets/budgets_providers.dart';
import 'package:flutter_finance_tracker/features/notifications/notification_planner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  final now = DateTime(2026, 12, 15, 12);

  setUpAll(() => initializeDateFormatting('tr_TR'));

  Expense expense(DateTime date, double amount, [String category = 'Diğer']) {
    return Expense(
      id: '$date-$amount-$category',
      date: date,
      description: 'x',
      amount: amount,
      category: category,
      createdAt: now,
      updatedAt: now,
    );
  }

  Income income(DateTime date, double amount) => Income(
    id: '$date-$amount',
    date: date,
    description: 'Maaş',
    amount: amount,
    category: 'Maaş',
    createdAt: now,
    updatedAt: now,
  );

  Budget budget(BudgetType type, double limit, [List<String>? categories]) {
    return Budget(
      id: type.name,
      name: 'Hedef',
      budgetType: type,
      amountLimit: limit,
      startDate: DateTime(2026, 12),
      categoryFilterMode: categories == null
          ? CategoryFilterMode.all
          : CategoryFilterMode.include,
      categories: categories ?? const [],
      createdAt: now,
      updatedAt: now,
    );
  }

  BudgetWithProgress progress(
    Budget item, {
    List<Expense> expenses = const [],
    List<Income> incomes = const [],
  }) {
    return computeBudgetsWithProgress(
      budgets: [item],
      expenses: expenses,
      incomes: incomes,
      referenceDate: now,
    ).single;
  }

  group('budgets', () {
    test('savings count income left after all spending in the period', () {
      final result = progress(
        budget(BudgetType.savings, 10000, ['Yeme-İçme']),
        expenses: [
          expense(DateTime(2026, 12, 3), 6000),
          expense(DateTime(2026, 11, 3), 9999),
        ],
        incomes: [
          income(DateTime(2026, 12, 1), 10000),
          income(DateTime(2026, 11, 1), 50000),
        ],
      );
      expect(result.currentAmount, 4000);
      expect(result.rawPercent, 40);
    });

    test('spending more than the income saves nothing', () {
      final result = progress(
        budget(BudgetType.savings, 10000),
        expenses: [expense(DateTime(2026, 12, 3), 6000)],
      );
      expect(result.currentAmount, 0);
    });

    test('expense budgets still count only their categories', () {
      final result = progress(
        budget(BudgetType.expense, 1000, ['Yeme-İçme']),
        expenses: [
          expense(DateTime(2026, 12, 3), 300, 'Yeme-İçme'),
          expense(DateTime(2026, 12, 3), 500, 'Ulaşım'),
        ],
        incomes: [income(DateTime(2026, 12, 1), 10000)],
      );
      expect(result.currentAmount, 300);
    });
  });

  group('analysis', () {
    final cpi = CpiCalculator(const [
      CpiIndex(period: '2026-09', indexValue: 90),
      CpiIndex(period: '2026-10', indexValue: 100),
      CpiIndex(period: '2026-11', indexValue: 110),
    ]);

    AnalysisData analyze(DateTime month, List<Expense> expenses) {
      return computeAnalysis(
        expenses: expenses,
        incomes: [income(DateTime(2026, 11, 1), 5000)],
        cpi: cpi,
        now: now,
        selectedMonth: month,
        monthCount: 6,
        base: ComparisonBase.previousMonth,
      );
    }

    test('splits a change into price and consumption parts', () {
      final data = analyze(DateTime(2026, 11), [
        expense(DateTime(2026, 10, 5), 1000),
        expense(DateTime(2026, 11, 28), 1300),
      ]);
      expect(data.comparison.throughDay, isNull);
      expect(data.comparison.change, 300);
      expect(data.comparison.inflationEffect, closeTo(100, 0.001));
      expect(data.comparison.consumptionEffect, closeTo(200, 0.001));
      expect(data.selected.net, 3700);
      expect(data.months.length, 6);
      expect(data.months.first.month, DateTime(2026, 7));
    });

    test('compares a running month up to the same day, without CPI', () {
      final data = analyze(DateTime(2026, 12), [
        expense(DateTime(2026, 11, 10), 400),
        expense(DateTime(2026, 11, 28), 5000),
        expense(DateTime(2026, 12, 10), 500),
      ]);
      expect(data.comparison.throughDay, 15);
      expect(data.comparison.previous, 400);
      expect(data.comparison.change, 100);
      expect(data.comparison.inflationEffect, isNull);
      expect(data.comparison.consumptionEffect, isNull);
    });

    test('sorts categories by amount with the base month beside them', () {
      final data = analyze(DateTime(2026, 11), [
        expense(DateTime(2026, 11, 2), 100, 'Yeme-İçme'),
        expense(DateTime(2026, 11, 3), 900, 'Ulaşım'),
        expense(DateTime(2026, 10, 3), 250, 'Ulaşım'),
      ]);
      expect(data.categories.map((c) => c.amount), [900, 100]);
      expect(data.categories.first.previousAmount, 250);
    });
  });

  group('notifications', () {
    Subscription sub(DateTime renewal, {SubscriptionStatus? status}) {
      return Subscription(
        id: 's',
        name: 'Spotify',
        price: 60,
        renewalDate: renewal,
        status: status ?? SubscriptionStatus.active,
        createdAt: now,
        updatedAt: now,
      );
    }

    test('plans the next three renewals and never one in the past', () {
      final reminders = planRenewalReminders(
        // The reminder for the 16th was due today at 10:00, before now.
        subscriptions: [sub(DateTime(2026, 12, 16))],
        daysBefore: 1,
        now: now,
      );
      expect(reminders.map((r) => r.when), [
        DateTime(2027, 1, 15, 10),
        DateTime(2027, 2, 15, 10),
        DateTime(2027, 3, 15, 10),
      ]);
      expect(reminders.first.title, 'Spotify yarın yenileniyor');
    });

    test('ignores cancelled subscriptions', () {
      expect(
        planRenewalReminders(
          subscriptions: [
            sub(DateTime(2027, 1, 1), status: SubscriptionStatus.cancelled),
          ],
          daysBefore: 1,
          now: now,
        ),
        isEmpty,
      );
    });

    test('asks for the statement on Mondays or the first of the month', () {
      // The 15th is a Tuesday.
      final weekly = planStatementReminders(weekly: true, now: now);
      expect(weekly.first.when, DateTime(2026, 12, 21, 10));
      expect(weekly.last.when, DateTime(2027, 1, 25, 10));

      final monthly = planStatementReminders(weekly: false, now: now);
      expect(monthly.first.when, DateTime(2027, 1, 1, 10));
      expect(monthly.first.body, startsWith('Aralık hareketlerini'));

      // Still ahead on the very day, gone once its hour has passed.
      DateTime firstAt(int hour) => planStatementReminders(
        weekly: false,
        now: DateTime(2026, 12, 1, hour),
      ).first.when;
      expect(firstAt(8), DateTime(2026, 12, 1, 10));
      expect(firstAt(10), DateTime(2027, 1, 1, 10));
    });
  });
}
