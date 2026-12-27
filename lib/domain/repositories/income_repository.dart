import '../models/income.dart';

/// Abstract repository contract for income records.
abstract class IncomeRepository {
  /// Emits all non-deleted incomes (newest first) whenever records change.
  Stream<List<Income>> watchIncomes();

  Future<List<Income>> getIncomes();

  /// Inserts [income], or restores/overwrites the record with the same id.
  Future<void> saveIncome(Income income);

  /// Saves all [incomes] together, or none of them.
  ///
  /// [isAutomatic] ones were not entered by anyone. They keep their
  /// `updatedAt`, so whatever a person did elsewhere counts as newer.
  Future<void> saveIncomes(List<Income> incomes, {bool isAutomatic = false});


  Future<void> softDeleteIncome(String id);

  void dispose();
}
