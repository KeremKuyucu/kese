import '../models/income.dart';

/// Abstract repository contract for income records.
abstract class IncomeRepository {
  /// Emits all non-deleted incomes (newest first) whenever records change.
  Stream<List<Income>> watchIncomes();

  Future<List<Income>> getIncomes();

  /// Inserts [income], or restores/overwrites the record with the same id.
  Future<void> saveIncome(Income income);

  /// Saves all [incomes] together, or none of them.
  Future<void> saveIncomes(List<Income> incomes);

  Future<void> softDeleteIncome(String id);

  void dispose();
}
