import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/cpi_calculator.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/merchant_normalizer.dart';
import '../../data/providers/repository_providers.dart';
import '../../core/constants/categories.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/income.dart';
import '../../domain/models/transfer.dart';
import 'expense_labels.dart';
import 'money_flow.dart';

/// Sort options for the Transactions screen.
enum ExpenseSort {
  dateDesc('Tarih: Yeni → Eski', 'Yeni → Eski'),
  dateAsc('Tarih: Eski → Yeni', 'Eski → Yeni'),
  amountDesc('Tutar: Yüksek → Düşük', 'Yüksek → Düşük'),
  amountAsc('Tutar: Düşük → Yüksek', 'Düşük → Yüksek');

  const ExpenseSort(this.labelTr, this.chipLabelTr);

  final String labelTr;
  final String chipLabelTr;
}

/// What the Transactions screen lists.
enum TransactionsTab {
  expenses('Giderler'),
  incomes('Gelirler'),
  transfers('Aktarmalar');

  const TransactionsTab(this.labelTr);

  final String labelTr;
}

/// How long a period the Transactions screen shows at once.
enum TransactionsPeriod {
  month('Aylık'),
  year('Yıllık');

  const TransactionsPeriod(this.labelTr);

  final String labelTr;
}

@immutable
class TransactionsFilterState {
  const TransactionsFilterState({
    required this.selectedMonth,
    required this.selectedYear,
    this.period = TransactionsPeriod.month,
    this.searchQuery = '',
    this.selectedCategory,
    this.selectedGroup,
    this.selectedAccountId,
    this.sort = ExpenseSort.dateDesc,
    this.isRealCpi = false,
    this.searchAllMonths = true,
    this.tab = TransactionsTab.expenses,
  });

  /// The month on screen, kept while [period] is a year.
  final DateTime selectedMonth;

  /// The year on screen while [period] is a year.
  final int selectedYear;
  final TransactionsPeriod period;
  final String searchQuery;
  final String? selectedCategory;

  /// Narrows [selectedCategory] to one of its groups.
  final String? selectedGroup;

  /// Shows one account's records, or with [noAccount] those without any.
  final String? selectedAccountId;

  static const String noAccount = '';

  final ExpenseSort sort;
  final bool isRealCpi;

  /// Whether a search looks through every record instead of the selected
  /// period.
  final bool searchAllMonths;

  final TransactionsTab tab;

  bool get isSearchingAllMonths =>
      searchAllMonths && searchQuery.trim().isNotEmpty;

  bool get isYearly => period == TransactionsPeriod.year;

  /// The selected period, e.g. `Aralık 2026` or `2026`.
  String get periodLabel =>
      isYearly ? '$selectedYear' : AppFormatters.monthYear(selectedMonth);

  String get allPeriodsLabel => isYearly ? 'Tüm yıllar' : 'Tüm aylar';

  /// The selected period in the message that it has no records.
  String get emptyPeriodLabel =>
      isYearly ? '$selectedYear' : AppFormatters.monthName(selectedMonth.month);

  /// The date a record added to the empty selected period starts with.
  DateTime initialDateFor(DateTime now) {
    if (!isYearly) return selectedMonth;
    return selectedYear == now.year ? now : DateTime(selectedYear);
  }

  /// Whether a record of [date] belongs to what is on screen.
  bool matchesDate(DateTime date) =>
      isSearchingAllMonths ||
      (isYearly
          ? date.year == selectedYear
          : date.year == selectedMonth.year &&
                date.month == selectedMonth.month);

  bool get hasActiveFilter =>
      searchQuery.trim().isNotEmpty ||
      selectedCategory != null ||
      selectedAccountId != null;

  bool matchesAccount(String? accountId) =>
      selectedAccountId == null ||
      (accountId ?? noAccount) == selectedAccountId;

  TransactionsFilterState copyWith({
    DateTime? selectedMonth,
    int? selectedYear,
    TransactionsPeriod? period,
    String? searchQuery,
    String? selectedCategory,
    bool clearCategory = false,
    String? selectedGroup,
    bool clearGroup = false,
    String? selectedAccountId,
    bool clearAccount = false,
    ExpenseSort? sort,
    bool? isRealCpi,
    bool? searchAllMonths,
    TransactionsTab? tab,
  }) {
    return TransactionsFilterState(
      selectedMonth: selectedMonth ?? this.selectedMonth,
      selectedYear: selectedYear ?? this.selectedYear,
      period: period ?? this.period,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedCategory: clearCategory
          ? null
          : (selectedCategory ?? this.selectedCategory),
      selectedGroup: clearCategory || clearGroup
          ? null
          : (selectedGroup ?? this.selectedGroup),
      selectedAccountId: clearAccount
          ? null
          : (selectedAccountId ?? this.selectedAccountId),
      sort: sort ?? this.sort,
      isRealCpi: isRealCpi ?? this.isRealCpi,
      searchAllMonths: searchAllMonths ?? this.searchAllMonths,
      tab: tab ?? this.tab,
    );
  }
}

class TransactionsFilterNotifier extends Notifier<TransactionsFilterState> {
  @override
  TransactionsFilterState build() {
    final now = ref.watch(nowProvider);
    return TransactionsFilterState(
      selectedMonth: DateTime(now.year, now.month),
      selectedYear: now.year,
    );
  }

  void selectMonth(DateTime month) {
    state = state.copyWith(selectedMonth: DateTime(month.year, month.month));
  }

  /// Switches between months and years. A year starts as that of the month.
  void setPeriod(TransactionsPeriod period) {
    if (period == state.period) return;
    state = state.copyWith(
      period: period,
      selectedYear: state.selectedMonth.year,
    );
  }

  void selectYear(int year) {
    state = state.copyWith(selectedYear: year);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setCategory(String? category) {
    if (category == null) {
      state = state.copyWith(clearCategory: true);
    } else {
      state = state.copyWith(selectedCategory: category, clearGroup: true);
    }
  }

  void setGroup(String? group) {
    state = state.copyWith(selectedGroup: group, clearGroup: group == null);
  }

  void setAccount(String? accountId) {
    state = state.copyWith(
      selectedAccountId: accountId,
      clearAccount: accountId == null,
    );
  }

  void setSort(ExpenseSort sort) {
    state = state.copyWith(sort: sort);
  }

  void toggleRealCpi() {
    state = state.copyWith(isRealCpi: !state.isRealCpi);
  }

  void setRealCpi(bool value) {
    state = state.copyWith(isRealCpi: value);
  }

  void setSearchAllMonths(bool value) {
    state = state.copyWith(searchAllMonths: value);
  }

  /// Switches the Transactions screen to [tab] in [month].
  void showMonth(TransactionsTab tab, DateTime month) {
    state = state.copyWith(
      selectedMonth: DateTime(month.year, month.month),
      period: TransactionsPeriod.month,
      tab: tab,
    );
  }

  void setTab(TransactionsTab tab) {
    state = state.copyWith(tab: tab);
  }

  void clearFilters() {
    state = state.copyWith(
      searchQuery: '',
      clearCategory: true,
      clearAccount: true,
    );
  }
}

final transactionsFilterProvider =
    NotifierProvider<TransactionsFilterNotifier, TransactionsFilterState>(
      TransactionsFilterNotifier.new,
    );

/// The months before and after the current one that can be chosen.
const int monthsBack = 12;
const int monthsAhead = 2;

/// The first and last year that can be chosen: those with records, and those
/// of the months that can be chosen.
final transactionYearsProvider = Provider<({int first, int last})>((ref) {
  final now = ref.watch(nowProvider);
  var first = DateTime(now.year, now.month - monthsBack).year;
  var last = DateTime(now.year, now.month + monthsAhead).year;
  for (final date in [
    for (final e in ref.watch(expensesStreamProvider).value ?? const <Expense>[])
      e.date,
    for (final i in ref.watch(incomesStreamProvider).value ?? const <Income>[])
      i.date,
    for (final t
        in ref.watch(transfersStreamProvider).value ?? const <Transfer>[])
      t.date,
  ]) {
    first = math.min(first, date.year);
    last = math.max(last, date.year);
  }
  return (first: first, last: last);
});

@immutable
class DisplayedExpense {
  const DisplayedExpense({
    required this.expense,
    required this.displayAmount,
    required this.isAdjusted,
    this.netAmount,
  });

  final Expense expense;
  final double displayAmount;
  final bool isAdjusted;

  /// What is left after its cashback or refund, or `null` without one.
  final double? netAmount;

  String? get netLabel => switch (netAmount) {
    null => null,
    < 0.005 => 'iade edildi',
    final net =>
      'cashback ile '
          '${AppFormatters.currency(net, currency: expense.currency)}',
  };

  /// The same record converted at the rate of [other], if there is one.
  DisplayedExpense pricedLike(DisplayedExpense? other) =>
      other == null || !other.isAdjusted && !isAdjusted
      ? this
      : DisplayedExpense(
          expense: expense,
          displayAmount:
              expense.amount * other.displayAmount / other.expense.amount,
          isAdjusted: other.isAdjusted,
        );

  /// The same expense with [refunded] as all that came back of it.
  DisplayedExpense withRefund(double? refunded) => DisplayedExpense(
    expense: expense,
    displayAmount: displayAmount,
    isAdjusted: isAdjusted,
    netAmount: refunded == null ? null : displayAmount - refunded,
  );
}

@immutable
class ExpenseDayGroup {
  const ExpenseDayGroup({
    required this.date,
    required this.items,
    required this.dayTotal,
  });

  final DateTime date;
  final List<DisplayedExpense> items;
  final double dayTotal;
}

/// One category in the period on screen.
@immutable
class CategorySpending {
  const CategorySpending({
    required this.category,
    required this.amount,
    required this.items,
  });

  final CategoryMeta category;

  /// What is left after refunds.
  final double amount;

  /// Expenses, largest first, then as negative ones the refunds whose purchase
  /// is not among them. A net amount only counts refunds of the same period, so
  /// that these add up to [amount].
  final List<DisplayedExpense> items;
}

@immutable
class TransactionsViewData {
  const TransactionsViewData({
    required this.items,
    required this.dayGroups,
    required this.totalAmount,
    required this.refundTotal,
    required this.count,
    required this.topCategory,
    required this.topCategoryAmount,
    required this.categories,
    required this.otherRefunds,
    required this.basePeriod,
    required this.periodHasAnyExpenses,
  });

  final List<DisplayedExpense> items;
  final List<ExpenseDayGroup> dayGroups;
  /// What was spent after taking off [refundTotal].
  final double totalAmount;
  final double refundTotal;
  final int count;
  final String? topCategory;
  final double topCategoryAmount;

  /// What went to each category after its refunds, largest first. Unlike the
  /// rest, it does not follow the category filter.
  final List<CategorySpending> categories;

  /// Money back whose category is not known.
  final double otherRefunds;
  final String? basePeriod;
  final bool periodHasAnyExpenses;
}

final transactionsViewDataProvider = Provider<AsyncValue<TransactionsViewData>>(
  (ref) {
    final flowAsync = ref.watch(moneyFlowProvider);
    final filter = ref.watch(transactionsFilterProvider);
    final calculator = ref.watch(cpiCalculatorProvider);

    return flowAsync.whenData((flow) {
      final periodHasAny = flow.expenses.any(
        (expense) => filter.matchesDate(expense.date),
      );
      final normalizedQuery = MerchantNormalizer.foldTurkish(
        filter.searchQuery.trim(),
      );

      bool isInFilteredCategory(Expense expense) =>
          (filter.selectedCategory == null ||
              expense.category == filter.selectedCategory) &&
          (filter.selectedGroup == null ||
              expense.group == filter.selectedGroup);

      bool isInScope(Expense expense) {
        if (!filter.matchesDate(expense.date)) return false;
        if (!filter.matchesAccount(expense.accountId)) return false;
        if (normalizedQuery.isNotEmpty) {
          // The bank's own text too: it is what a statement shows.
          final inDesc = MerchantNormalizer.foldTurkish(
            '${expense.description} ${expense.bankDescription ?? ''}',
          ).contains(normalizedQuery);
          final inCat = MerchantNormalizer.foldTurkish(
            '${ExpenseCategories.fromKey(expense.category).label} '
            '${expense.groupLabel}',
          ).contains(normalizedQuery);
          final inInst =
              expense.installment?.toLowerCase().contains(normalizedQuery) ??
              false;
          if (!inDesc && !inCat && !inInst) {
            return false;
          }
        }
        return true;
      }

      final targetPeriod = calculator.latestPeriod;
      List<DisplayedExpense> display(List<Expense> records) => [
        for (final record in records.where(isInScope))
          _mapDisplayed(
            expense: record,
            isRealCpi: filter.isRealCpi,
            targetPeriod: targetPeriod,
            calculator: calculator,
            refunded: flow.refundedByExpense[record.id],
          ),
      ];
      final allExpenses = display(flow.expenses);
      final expensesById = {
        for (final item in allExpenses) item.expense.id: item,
      };
      // Next to its purchase, a refund is worth the prices of that day: all of
      // it back leaves nothing, whatever the inflation in between.
      final allRefunds = [
        for (final refund in display(flow.refunds))
          refund.pricedLike(
            expensesById[flow.purchaseByRefund[refund.expense.id]],
          ),
      ];
      List<DisplayedExpense> filtered(List<DisplayedExpense> items) =>
          items.where((item) => isInFilteredCategory(item.expense)).toList();
      final displayed = filtered(allExpenses);
      final refunds = filtered(allRefunds);

      final itemsByCategory = <CategoryMeta, List<DisplayedExpense>>{};
      var otherRefunds = 0.0;
      final refundedHere = <String, double>{};
      final unmatchedRefunds = <DisplayedExpense>[];
      for (final refund in allRefunds) {
        final purchase = flow.purchaseByRefund[refund.expense.id];
        if (purchase == null || !expensesById.containsKey(purchase)) {
          unmatchedRefunds.add(refund);
          continue;
        }
        refundedHere.update(
          purchase,
          (sum) => sum - refund.displayAmount,
          ifAbsent: () => -refund.displayAmount,
        );
      }
      for (final item in [
        for (final item in allExpenses)
          item.withRefund(refundedHere[item.expense.id]),
        ...unmatchedRefunds,
      ]) {
        if (item.expense.category == IncomeCategories.refund) {
          otherRefunds -= item.displayAmount;
          continue;
        }
        itemsByCategory
            .putIfAbsent(
              ExpenseCategories.fromKey(item.expense.category),
              () => [],
            )
            .add(item);
      }

      displayed.sort((a, b) {
        return switch (filter.sort) {
          ExpenseSort.dateDesc => _compareDateDesc(a, b),
          ExpenseSort.dateAsc => _compareDateAsc(a, b),
          ExpenseSort.amountDesc => b.displayAmount.compareTo(a.displayAmount),
          ExpenseSort.amountAsc => a.displayAmount.compareTo(b.displayAmount),
        };
      });

      var totalAmount = 0.0;
      final categoryTotals = <String, double>{};
      for (final item in [...displayed, ...refunds]) {
        totalAmount += item.displayAmount;
        if (item.expense.category == IncomeCategories.refund) continue;
        categoryTotals.update(
          item.expense.category,
          (value) => value + item.displayAmount,
          ifAbsent: () => item.displayAmount,
        );
      }

      String? topCategory;
      var topCategoryAmount = 0.0;
      for (final entry in categoryTotals.entries) {
        if (entry.value > topCategoryAmount) {
          topCategory = entry.key;
          topCategoryAmount = entry.value;
        }
      }

      // Group items by calendar day preserving sort order of groups.
      final groupsMap = <DateTime, List<DisplayedExpense>>{};
      for (final item in displayed) {
        final day = DateTime(
          item.expense.date.year,
          item.expense.date.month,
          item.expense.date.day,
        );
        groupsMap.putIfAbsent(day, () => []).add(item);
      }

      final dayGroups = [
        for (final entry in groupsMap.entries)
          ExpenseDayGroup(
            date: entry.key,
            items: entry.value,
            dayTotal: entry.value.fold<double>(
              0,
              (sum, item) => sum + item.displayAmount,
            ),
          ),
      ];

      return TransactionsViewData(
        items: displayed,
        dayGroups: dayGroups,
        totalAmount: totalAmount,
        refundTotal: refunds.fold(0, (sum, r) => sum - r.displayAmount),
        count: displayed.length,
        topCategory: topCategory,
        topCategoryAmount: topCategoryAmount,
        categories: [
          for (final MapEntry(key: category, value: items)
              in itemsByCategory.entries)
            CategorySpending(
              category: category,
              amount: items.fold(
                0,
                (sum, item) => sum + (item.netAmount ?? item.displayAmount),
              ),
              items: items
                ..sort((a, b) => b.displayAmount.compareTo(a.displayAmount)),
            ),
        ]..sort((a, b) => b.amount.compareTo(a.amount)),
        otherRefunds: otherRefunds,
        basePeriod: targetPeriod,
        periodHasAnyExpenses: periodHasAny,
      );
    });
  },
);

DisplayedExpense _mapDisplayed({
  required Expense expense,
  required bool isRealCpi,
  required String? targetPeriod,
  required CpiCalculator calculator,
  required double? refunded,
}) {
  if (!isRealCpi) {
    return DisplayedExpense(
      expense: expense,
      displayAmount: expense.amount,
      isAdjusted: false,
      netAmount: refunded == null ? null : expense.amount - refunded,
    );
  }
  final real = calculator.toRealAmount(
    nominalAmount: expense.amount,
    expenseDate: expense.date,
    targetPeriod: targetPeriod,
  );
  final changed = (real - expense.amount).abs() >= 0.01;
  return DisplayedExpense(
    expense: expense,
    displayAmount: real,
    isAdjusted: changed,
    netAmount: refunded == null
        ? null
        : real * (1 - refunded / expense.amount),
  );
}

int _compareDateDesc(DisplayedExpense a, DisplayedExpense b) {
  final byDate = b.expense.date.compareTo(a.expense.date);
  if (byDate != 0) {
    return byDate;
  }
  return b.expense.createdAt.compareTo(a.expense.createdAt);
}

int _compareDateAsc(DisplayedExpense a, DisplayedExpense b) {
  final byDate = a.expense.date.compareTo(b.expense.date);
  if (byDate != 0) {
    return byDate;
  }
  return a.expense.createdAt.compareTo(b.expense.createdAt);
}
