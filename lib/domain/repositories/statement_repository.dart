import '../models/account.dart';
import '../models/expense.dart';
import '../models/income.dart';

/// Stores what a bank statement brings.
abstract class StatementRepository {
  /// Adds or overwrites all of these records together, or none of them.
  Future<void> saveStatement({
    required List<Expense> expenses,
    required List<Income> incomes,
    required List<Account> accounts,
  });
}
