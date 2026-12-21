import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers/repository_providers.dart';
import '../../domain/models/budget.dart';
import '../../domain/models/expense.dart';

/// Budget enriched with computed spending progress for its current period.
@immutable
class BudgetWithProgress {
  const BudgetWithProgress({
    required this.budget,
    required this.spentAmount,
    required this.periodStart,
    required this.periodEnd,
  });

  final Budget budget;
  final double spentAmount;
  final DateTime periodStart;
  final DateTime periodEnd;

  double get remainingAmount => budget.limitAmount - spentAmount;

  double get progressRatio {
    if (budget.limitAmount <= 0) {
      return 0;
    }
    return (spentAmount / budget.limitAmount).clamp(0.0, 1.0);
  }

  double get rawPercent {
    if (budget.limitAmount <= 0) {
      return 0;
    }
    return (spentAmount / budget.limitAmount) * 100.0;
  }

  bool get isOverBudget => !budget.isSavings && spentAmount > budget.limitAmount;
}

List<BudgetWithProgress> computeBudgetsWithProgress({
  required List<Budget> budgets,
  required List<Expense> expenses,
  required DateTime referenceDate,
}) {
  return [
    for (final budget in budgets)
      _buildProgress(budget, expenses, referenceDate),
  ];
}

BudgetWithProgress _buildProgress(
  Budget budget,
  List<Expense> expenses,
  DateTime referenceDate,
) {
  final (start, end) = budget.currentPeriodRange(referenceDate);
  final startDay = DateTime(start.year, start.month, start.day);
  final endDay = DateTime(end.year, end.month, end.day);

  var total = 0.0;
  for (final expense in expenses) {
    final expDay = DateTime(
      expense.date.year,
      expense.date.month,
      expense.date.day,
    );
    final inRange = !expDay.isBefore(startDay) && !expDay.isAfter(endDay);
    if (inRange && budget.matchesCategory(expense.category)) {
      total += expense.amount;
    }
  }

  return BudgetWithProgress(
    budget: budget,
    spentAmount: total,
    periodStart: startDay,
    periodEnd: endDay,
  );
}

final budgetsWithProgressProvider =
    Provider<AsyncValue<List<BudgetWithProgress>>>((ref) {
      final budgetsAsync = ref.watch(budgetsStreamProvider);
      final expensesAsync = ref.watch(expensesStreamProvider);
      final now = ref.watch(nowProvider);

      return budgetsAsync.whenData((budgets) {
        final expenses = expensesAsync.value ?? const [];
        return computeBudgetsWithProgress(
          budgets: budgets,
          expenses: expenses,
          referenceDate: now,
        );
      });
    });
