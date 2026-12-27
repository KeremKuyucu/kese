import '../../../domain/models/account.dart';
import '../../../domain/models/expense.dart';
import '../../../domain/models/income.dart';
import '../../../domain/repositories/statement_repository.dart';
import '../app_database.dart';
import 'drift_account_repository.dart';
import 'drift_expense_repository.dart';
import 'drift_income_repository.dart';

/// Drift implementation of [StatementRepository].
class DriftStatementRepository implements StatementRepository {
  DriftStatementRepository({
    required this._db,
    required this._expenses,
    required this._incomes,
    required this._accounts,
    DateTime Function()? clock,
    this._onLocalMutation,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DriftExpenseRepository _expenses;
  final DriftIncomeRepository _incomes;
  final DriftAccountRepository _accounts;
  final DateTime Function() _clock;
  final void Function()? _onLocalMutation;

  @override
  Future<void> saveStatement({
    required List<Expense> expenses,
    required List<Income> incomes,
    required List<Account> accounts,
  }) async {
    final now = _clock();
    await _db.transaction(() async {
      await _expenses.synced.saveLocal([
        for (final expense in expenses)
          expense.copyWith(updatedAt: now, isSynced: false),
      ]);
      await _incomes.synced.saveLocal([
        for (final income in incomes)
          income.copyWith(updatedAt: now, isSynced: false),
      ]);
      await _accounts.synced.saveLocal([
        for (final account in accounts)
          account.copyWith(updatedAt: now, isSynced: false),
      ]);
    });
    _onLocalMutation?.call();
  }
}
