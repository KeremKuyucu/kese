import '../../../domain/models/expense.dart';
import '../../../domain/models/income.dart';
import '../statement_draft.dart';

/// Indexes of [drafts] that are probably saved already.
///
/// The user may have renamed a record, so day and amount decide and the text
/// only breaks ties. Each saved record explains one draft at most: buying the
/// same thing twice in a day stays two records.
Set<int> findDuplicates(
  List<StatementDraft> drafts, {
  required List<Expense> expenses,
  required List<Income> incomes,
}) {
  final openExpenses = [...expenses];
  final openIncomes = [...incomes];
  final duplicates = <int>{};

  bool take<T>(List<T> open, bool Function(T record) test) {
    final index = open.indexWhere(test);
    if (index < 0) return false;
    open.removeAt(index);
    return true;
  }

  // Either side may have been renamed, but not what the bank wrote.
  bool sameText(StatementDraft draft, String name, String? bankText) {
    final saved = {name, ?bankText}.map((t) => t.trim().toLowerCase());
    final read = {
      draft.description,
      ?draft.bankDescription,
    }.map((t) => t.trim().toLowerCase());
    return saved.any((x) => read.any((y) => x.contains(y) || y.contains(x)));
  }

  // Salaries typed in by hand or repeated monthly may be a few days off.
  for (final (maxDays, needsText) in [(0, true), (0, false), (5, false)]) {
    for (var i = 0; i < drafts.length; i++) {
      final draft = drafts[i];
      if (duplicates.contains(i)) continue;
      bool matches(DateTime date, double amount, String name, String? bank) =>
          (amount - draft.amount).abs() < 0.01 &&
          _daysBetween(date, draft.date) <= maxDays &&
          (!needsText || sameText(draft, name, bank));

      final found = draft.isIncome
          ? (maxDays == 0 || draft.category != 'İade') &&
                take(
                  openIncomes,
                  (r) => matches(
                    r.date,
                    r.amount,
                    r.description,
                    r.bankDescription,
                  ),
                )
          : maxDays == 0 &&
                take(
                  openExpenses,
                  (r) => matches(
                    r.date,
                    r.amount,
                    r.description,
                    r.bankDescription,
                  ),
                );
      if (found) duplicates.add(i);
    }
  }
  return duplicates;
}

int _daysBetween(DateTime a, DateTime b) => DateTime.utc(
  a.year,
  a.month,
  a.day,
).difference(DateTime.utc(b.year, b.month, b.day)).inDays.abs();
