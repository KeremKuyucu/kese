import '../../../core/utils/bank_name_cleaner.dart';
import '../../../core/utils/category_guesser.dart';
import '../../../core/utils/merchant_normalizer.dart';
import '../../../domain/models/expense.dart';
import '../../../domain/models/income.dart';

typedef MerchantChoice = ({String? name, String category, String? group});

/// Remembers what the user made of each name a bank writes.
///
/// The saved records are the memory: they hold the bank's text next to the
/// name and category the user kept, and reach other devices with normal sync.
class MerchantMemory {
  MerchantMemory({
    Iterable<Expense> expenses = const [],
    Iterable<Income> incomes = const [],
  }) {
    final sortedExpenses = expenses.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    for (final expense in sortedExpenses) {
      _remember(
        _expenses,
        expense.bankDescription,
        expense.description,
        expense.category,
        expense.subcategory,
      );
    }
    final sortedIncomes = incomes.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    for (final income in sortedIncomes) {
      _remember(
        _incomes,
        income.bankDescription,
        income.description,
        income.category,
        null,
      );
    }
  }

  final Map<String, List<MerchantChoice>> _expenses = {};
  final Map<String, List<MerchantChoice>> _incomes = {};

  /// Branches stay apart: renaming one Migros must not rename all of them.
  static String keyOf(String bankText) =>
      MerchantNormalizer.normalize(bankText).normalizedKey;

  static void _remember(
    Map<String, List<MerchantChoice>> records,
    String? bankText,
    String description,
    String category,
    String? group,
  ) {
    final key = keyOf(bankText ?? description);
    if (key.isEmpty) return;
    final isRenamed =
        bankText != null &&
        description != bankText &&
        description != cleanBankName(bankText);
    records.putIfAbsent(key, () => []).add((
      name: isRenamed ? description : null,
      category: category,
      group: group,
    ));
  }

  /// What the user chose for this name before, or `null` for a new one.
  MerchantChoice? recall(String bankText, {required bool isIncome}) {
    final history = (isIncome ? _incomes : _expenses)[keyOf(bankText)];
    if (history == null) return null;
    // A rename is a decision; records from before it no longer count.
    final name = history
        .lastWhere((r) => r.name != null, orElse: () => history.last)
        .name;
    final relevant = name == null
        ? history
        : history.where((r) => r.name == name).toList();
    final category = _usualCategory(relevant);
    return (
      name: name,
      category: category,
      group: relevant.lastWhere((r) => r.category == category).group,
    );
  }

  /// The newest category, unless the user keeps switching between several: a
  /// delivery app sells meals and groceries under one name.
  static String _usualCategory(List<MerchantChoice> records) {
    final counts = <String, int>{};
    var switches = 0;
    for (final (index, record) in records.indexed) {
      counts[record.category] = (counts[record.category] ?? 0) + 1;
      if (index > 0 && records[index - 1].category != record.category) {
        switches++;
      }
    }
    final newest = records.last.category;
    if (switches < 2) return newest;
    return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  /// Name, category and group to suggest for a purchase.
  ({String name, String category, String? group}) suggest(String bankText) {
    final known = recall(bankText, isIncome: false);
    // `Diğer` was no real answer; a better guess may exist by now.
    final category = known == null || known.category == 'Diğer'
        ? guessCategory(bankText)
        : known.category;
    return (
      name: known?.name ?? cleanBankName(bankText),
      category: category,
      group: known?.category == category
          ? known?.group
          : guessGroup(category, bankText),
    );
  }
}
