import '../models/expense.dart';

/// Abstract repository contract for expenses so Drift + Supabase can replace
/// the mock implementation without changing any UI code.
abstract class ExpenseRepository {
  /// Emits all non-deleted expenses reactively whenever records change.
  Stream<List<Expense>> watchExpenses();

  Future<List<Expense>> getExpenses();

  Future<Expense?> getExpenseById(String id);

  Future<void> addExpense(Expense expense);

  Future<void> updateExpense(Expense expense);

  Future<void> softDeleteExpense(String id);

  void dispose();
}
