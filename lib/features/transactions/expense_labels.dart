import '../../core/constants/categories.dart';
import '../../domain/models/expense.dart';

/// How a saved expense is grouped on screen.
extension ExpenseLabels on Expense {
  /// The narrower group; one left over from another category does not count.
  String? get group =>
      ExpenseCategories.fromKey(category).groups.contains(subcategory)
      ? subcategory
      : null;

  String get groupLabel => group ?? ExpenseCategories.fromKey(category).label;
}
