import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers/repository_providers.dart';
import '../../domain/models/budget.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/income.dart';

/// Budget enriched with computed spending progress for its current period.
@immutable
class BudgetWithProgress {
  const BudgetWithProgress({
    required this.budget,
    required this.currentAmount,
    required this.periodStart,
    required this.periodEnd,
  });

  final Budget budget;

  /// Amount spent for expense budgets, or income minus expenses (never below
  /// zero) for savings goals.
  final double currentAmount;
  final DateTime periodStart;
  final DateTime periodEnd;

  double get remainingAmount => budget.limitAmount - currentAmount;

  double get progressRatio {
    if (budget.limitAmount <= 0) {
      return 0;
    }
    return (currentAmount / budget.limitAmount).clamp(0.0, 1.0);
  }

  double get rawPercent {
    if (budget.limitAmount <= 0) {
      return 0;
    }
    return (currentAmount / budget.limitAmount) * 100.0;
  }

  bool get isOverBudget => !budget.isSavings && currentAmount > budget.limitAmount;
}

List<BudgetWithProgress> computeBudgetsWithProgress({
  required List<Budget> budgets,
  required List<Expense> expenses,
  required List<Income> incomes,
  required DateTime referenceDate,
}) {
  return [
    for (final budget in budgets)
      _buildProgress(budget, expenses, incomes, referenceDate),
  ];
}

BudgetWithProgress _buildProgress(
  Budget budget,
  List<Expense> expenses,
  List<Income> incomes,
  DateTime referenceDate,
) {
  final (start, end) = budget.currentPeriodRange(referenceDate);
  final startDay = DateTime(start.year, start.month, start.day);
  final endDay = DateTime(end.year, end.month, end.day);

  bool inPeriod(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(startDay) && !day.isAfter(endDay);
  }

  var spent = 0.0;
  for (final expense in expenses) {
    // Money spent in any category is money not saved.
    final counts = budget.isSavings || budget.matchesCategory(expense.category);
    if (counts && inPeriod(expense.date)) {
      spent += expense.amount;
    }
  }

  var current = spent;
  if (budget.isSavings) {
    var earned = 0.0;
    for (final income in incomes) {
      if (inPeriod(income.date)) {
        earned += income.amount;
      }
    }
    current = earned > spent ? earned - spent : 0.0;
  }

  return BudgetWithProgress(
    budget: budget,
    currentAmount: current,
    periodStart: startDay,
    periodEnd: endDay,
  );
}

final budgetsWithProgressProvider =
    Provider<AsyncValue<List<BudgetWithProgress>>>((ref) {
      final budgetsAsync = ref.watch(budgetsStreamProvider);
      final expensesAsync = ref.watch(expensesStreamProvider);
      final incomesAsync = ref.watch(incomesStreamProvider);
      final now = ref.watch(nowProvider);

      return budgetsAsync.whenData((budgets) {
        final expenses = expensesAsync.value ?? const [];
        return computeBudgetsWithProgress(
          budgets: budgets,
          expenses: expenses,
          incomes: incomesAsync.value ?? const [],
          referenceDate: now,
        );
      });
    });
