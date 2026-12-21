import '../models/budget.dart';

/// Abstract repository contract for spending and savings budgets.
abstract class BudgetRepository {
  /// Emits all non-deleted budgets reactively whenever records change.
  Stream<List<Budget>> watchBudgets();

  Future<List<Budget>> getBudgets();

  Future<void> addBudget(Budget budget);

  Future<void> updateBudget(Budget budget);

  Future<void> softDeleteBudget(String id);

  void dispose();
}
