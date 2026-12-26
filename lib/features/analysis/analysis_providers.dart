import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/categories.dart';
import '../../core/utils/cpi_calculator.dart';
import '../../data/providers/repository_providers.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/income.dart';
import '../transactions/expense_labels.dart';
import '../transactions/money_flow.dart';

DateTime _addMonths(DateTime month, int offset) =>
    DateTime(month.year, month.month + offset);

@immutable
class MonthTotals {
  const MonthTotals({
    required this.month,
    required this.expense,
    required this.income,
  });

  final DateTime month;
  final double expense;
  final double income;

  double get net => income - expense;
}

@immutable
class CategoryTotal {
  const CategoryTotal({
    required this.category,
    required this.amount,
    required this.previousAmount,
    this.groups = const [],
  });

  final CategoryMeta category;
  final double amount;

  /// Spending in the same category during the comparison month.
  final double previousAmount;

  /// Spending per group, largest first. `null` names what has no group.
  final List<(String?, double)> groups;
}

/// Which month the selected month is measured against.
enum ComparisonBase {
  previousMonth('Önceki ay', 1),
  previousYear('Geçen yıl', 12);

  const ComparisonBase(this.labelTr, this.monthsBack);

  final String labelTr;
  final int monthsBack;
}

/// Splits a spending change into the part explained by inflation and the part
/// explained by actually buying more or less.
@immutable
class SpendingComparison {
  const SpendingComparison({
    required this.baseMonth,
    required this.current,
    required this.previous,
    required this.inflationEffect,
    required this.throughDay,
  });

  final DateTime baseMonth;
  final double current;
  final double previous;

  /// How much more the base month's spending would cost at the selected month's
  /// prices, or `null` until official CPI exists for both months.
  final double? inflationEffect;

  /// Set when the selected month is still running: both months are then only
  /// counted up to this day so a partial month is not compared to a full one.
  final int? throughDay;

  double get change => current - previous;

  double? get consumptionEffect =>
      inflationEffect == null ? null : change - inflationEffect!;
}

@immutable
class AnalysisData {
  const AnalysisData({
    required this.months,
    required this.selected,
    required this.categories,
    required this.otherRefunds,
    required this.comparison,
  });

  final List<MonthTotals> months;
  final MonthTotals selected;
  final List<CategoryTotal> categories;

  /// Money back that no category in [categories] could be lowered by.
  final double otherRefunds;
  final SpendingComparison comparison;
}

/// Refunds are expected as negative [expenses], see [MoneyFlow.spending].
AnalysisData computeAnalysis({
  required List<Expense> expenses,
  required List<Income> incomes,
  required CpiCalculator cpi,
  required DateTime now,
  required DateTime selectedMonth,
  required int monthCount,
  required ComparisonBase base,
}) {
  final currentMonth = DateTime(now.year, now.month);
  final selected = DateTime(selectedMonth.year, selectedMonth.month);
  final baseMonth = _addMonths(selected, -base.monthsBack);
  final throughDay = selected == currentMonth ? now.day : null;

  final expenseByMonth = <DateTime, double>{};
  final incomeByMonth = <DateTime, double>{};
  final selectedByCategory = <String, double>{};
  final baseByCategory = <String, double>{};
  final selectedByGroup = <String, Map<String?, double>>{};
  var otherRefunds = 0.0;
  var comparedCurrent = 0.0;
  var comparedPrevious = 0.0;

  for (final expense in expenses) {
    final month = DateTime(expense.date.year, expense.date.month);
    expenseByMonth[month] = (expenseByMonth[month] ?? 0) + expense.amount;

    final isSelected = month == selected;
    if (!isSelected && month != baseMonth) continue;
    final isCompared = throughDay == null || expense.date.day <= throughDay;
    if (expense.category == IncomeCategories.refund) {
      if (isSelected) otherRefunds -= expense.amount;
      if (isCompared && isSelected) comparedCurrent += expense.amount;
      if (isCompared && !isSelected) comparedPrevious += expense.amount;
      continue;
    }
    final label = ExpenseCategories.fromKey(expense.category).key;
    if (isSelected) {
      selectedByCategory[label] =
          (selectedByCategory[label] ?? 0) + expense.amount;
      (selectedByGroup[label] ??= {}).update(
        expense.group,
        (sum) => sum + expense.amount,
        ifAbsent: () => expense.amount,
      );
      if (isCompared) comparedCurrent += expense.amount;
    } else if (isCompared) {
      baseByCategory[label] = (baseByCategory[label] ?? 0) + expense.amount;
      comparedPrevious += expense.amount;
    }
  }
  for (final income in incomes) {
    final month = DateTime(income.date.year, income.date.month);
    incomeByMonth[month] = (incomeByMonth[month] ?? 0) + income.amount;
  }

  MonthTotals totalsFor(DateTime month) => MonthTotals(
    month: month,
    expense: expenseByMonth[month] ?? 0,
    income: incomeByMonth[month] ?? 0,
  );

  double? inflationEffect;
  if (cpi.hasPeriod(selected) && cpi.hasPeriod(baseMonth)) {
    final multiplier = cpi.inflationMultiplier(
      expenseDate: baseMonth,
      targetPeriod: CpiCalculator.periodKey(selected),
    );
    if (multiplier != null) {
      inflationEffect = comparedPrevious * (multiplier - 1);
    }
  }

  // More came back than was bought this month: there is no share to draw.
  selectedByCategory.removeWhere((_, amount) {
    if (amount > 0) return false;
    otherRefunds -= amount;
    return true;
  });
  final categories = [
    for (final entry in selectedByCategory.entries)
      CategoryTotal(
        category: ExpenseCategories.fromKey(entry.key),
        amount: entry.value,
        previousAmount: baseByCategory[entry.key] ?? 0,
        groups: [
          for (final group in selectedByGroup[entry.key]!.entries)
            (group.key, group.value),
        ]..sort((a, b) => b.$2.compareTo(a.$2)),
      ),
  ]..sort((a, b) => b.amount.compareTo(a.amount));

  return AnalysisData(
    months: [
      for (var i = monthCount - 1; i >= 0; i--)
        totalsFor(_addMonths(currentMonth, -i)),
    ],
    selected: totalsFor(selected),
    categories: categories,
    otherRefunds: otherRefunds,
    comparison: SpendingComparison(
      baseMonth: baseMonth,
      current: comparedCurrent,
      previous: comparedPrevious,
      inflationEffect: inflationEffect,
      throughDay: throughDay,
    ),
  );
}

@immutable
class AnalysisFilter {
  const AnalysisFilter({
    required this.selectedMonth,
    this.monthCount = 6,
    this.base = ComparisonBase.previousMonth,
  });

  final DateTime selectedMonth;
  final int monthCount;
  final ComparisonBase base;
}

class AnalysisFilterNotifier extends Notifier<AnalysisFilter> {
  @override
  AnalysisFilter build() {
    final now = ref.watch(nowProvider);
    return AnalysisFilter(selectedMonth: DateTime(now.year, now.month));
  }

  void selectMonth(DateTime month) {
    state = AnalysisFilter(
      selectedMonth: DateTime(month.year, month.month),
      monthCount: state.monthCount,
      base: state.base,
    );
  }

  void setMonthCount(int count) {
    state = AnalysisFilter(
      selectedMonth: state.selectedMonth,
      monthCount: count,
      base: state.base,
    );
  }

  void setBase(ComparisonBase base) {
    state = AnalysisFilter(
      selectedMonth: state.selectedMonth,
      monthCount: state.monthCount,
      base: base,
    );
  }
}

final analysisFilterProvider =
    NotifierProvider.autoDispose<AnalysisFilterNotifier, AnalysisFilter>(
      AnalysisFilterNotifier.new,
    );

final analysisDataProvider = Provider.autoDispose<AsyncValue<AnalysisData>>((
  ref,
) {
  final filter = ref.watch(analysisFilterProvider);
  final cpi = ref.watch(cpiCalculatorProvider);
  final now = ref.watch(nowProvider);
  return ref
      .watch(moneyFlowProvider)
      .whenData(
        (flow) => computeAnalysis(
          expenses: flow.spending,
          incomes: flow.earnings,
          cpi: cpi,
          now: now,
          selectedMonth: filter.selectedMonth,
          monthCount: filter.monthCount,
          base: filter.base,
        ),
      );
});
