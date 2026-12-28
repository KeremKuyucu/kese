import '../../../core/utils/merchant_normalizer.dart';
import '../../../domain/models/expense.dart';
import '../../../domain/models/income.dart';
import '../../../domain/models/sync_record.dart';
import '../../../domain/models/transfer.dart';
import '../statement_draft.dart';

/// Finds the [drafts] that are probably saved already: the draft's index with
/// the id of the record it matches.
///
/// The user may have renamed a record, so day and amount decide and the text
/// only breaks ties. Each saved record explains one draft at most: buying the
/// same thing twice in a day stays two records.
///
/// [accountId] is the account of the statement and [otherAccountIds] are those
/// that it certainly is not of, as far as this is known.
Map<int, String> findDuplicates(
  List<StatementDraft> drafts, {
  required List<Expense> expenses,
  required List<Income> incomes,
  required List<Transfer> transfers,
  String? accountId,
  Set<String> otherAccountIds = const {},
}) {
  final openExpenses = [...expenses];
  final openIncomes = [...incomes];
  final duplicates = <int, String>{};

  String? take<T extends SyncRecord>(
    List<T> open,
    bool Function(T record) test,
  ) {
    final index = open.indexWhere(test);
    return index < 0 ? null : open.removeAt(index).id;
  }

  // Either side may have been renamed, but not what the bank wrote.
  bool sameText(StatementDraft draft, String name, String? bankText) {
    final saved = {
      name,
      ?bankText,
    }.map((t) => MerchantNormalizer.foldTurkish(t.trim()));
    final read = {
      draft.description,
      ?draft.bankDescription,
    }.map((t) => MerchantNormalizer.foldTurkish(t.trim()));
    return saved.any((x) => read.any((y) => x.contains(y) || y.contains(x)));
  }

  // Salaries typed in by hand or repeated monthly may be a few days off.
  for (final (maxDays, needsText) in [(0, true), (0, false), (5, false)]) {
    for (var i = 0; i < drafts.length; i++) {
      final draft = drafts[i];
      if (duplicates.containsKey(i)) continue;
      bool matches(
        DateTime date,
        double amount,
        String name,
        String? bank,
        String? account,
      ) {
        // Listed by another bank, it is another payment. Typed in by hand, it
        // may have been given the wrong account.
        final isElsewhere = otherAccountIds.contains(account);
        return (amount - draft.amount).abs() < 0.01 &&
            _daysBetween(date, draft.date) <= maxDays &&
            !(isElsewhere && bank != null) &&
            (!(needsText || isElsewhere) || sameText(draft, name, bank));
      }

      final found = draft.isIncome
          ? maxDays > 0 && draft.category == 'İade'
                ? null
                : take(
                    openIncomes,
                    (r) => matches(
                      r.date,
                      r.amount,
                      r.description,
                      r.bankDescription,
                      r.accountId,
                    ),
                  )
          : maxDays > 0
          ? null
          : take(
              openExpenses,
              (r) => matches(
                r.date,
                r.amount,
                r.description,
                r.bankDescription,
                r.accountId,
              ),
            );
      if (found != null) duplicates[i] = found;
    }
  }

  // Whether a transfer can have [here] as the account of this statement.
  bool canBeHere(String? here, String? there) =>
      !otherAccountIds.contains(here) &&
      (accountId == null || there != accountId);

  // Money moved between the user's own accounts is not spent or earned. Both
  // banks may show the same transfer, each from its own side.
  for (final isIncome in [false, true]) {
    final open = [
      for (final transfer in transfers)
        if (isIncome
            ? canBeHere(transfer.toAccountId, transfer.fromAccountId)
            : canBeHere(transfer.fromAccountId, transfer.toAccountId))
          transfer,
    ];
    for (final onlyTransfers in [true, false]) {
      for (final (i, draft) in drafts.indexed) {
        if (draft.isIncome != isIncome || duplicates.containsKey(i)) continue;
        // What the bank calls a transfer goes first.
        final isTransfer = draft.isPerson || draft.note != null;
        if (onlyTransfers ? !isTransfer : !isTransfer && _isPurchase(draft)) {
          continue;
        }
        final found = take(
          open,
          (t) =>
              (t.amount - draft.amount).abs() < 0.01 &&
              _daysBetween(t.date, draft.date) == 0,
        );
        if (found != null) duplicates[i] = found;
      }
    }
  }
  return duplicates;
}

/// Whether [draft] was spent at a shop that is known. Of the others one cannot
/// tell: topping up a wallet by card looks like a purchase too.
bool _isPurchase(StatementDraft draft) =>
    !draft.isIncome &&
    draft.category != 'Diğer' &&
    draft.category != 'Finans';

int _daysBetween(DateTime a, DateTime b) => DateTime.utc(
  a.year,
  a.month,
  a.day,
).difference(DateTime.utc(b.year, b.month, b.day)).inDays.abs();
