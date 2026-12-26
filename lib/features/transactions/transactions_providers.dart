import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/cpi_calculator.dart';
import '../../core/utils/merchant_normalizer.dart';
import '../../data/providers/repository_providers.dart';
import '../../core/constants/categories.dart';
import '../../domain/models/expense.dart';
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

@immutable
class TransactionsFilterState {
  const TransactionsFilterState({
    required this.selectedMonth,
    this.searchQuery = '',
    this.selectedCategory,
    this.selectedGroup,
    this.selectedAccountId,
    this.sort = ExpenseSort.dateDesc,
    this.isRealCpi = false,
    this.searchAllMonths = true,
    this.tab = TransactionsTab.expenses,
  });

  final DateTime selectedMonth;
  final String searchQuery;
  final String? selectedCategory;

  /// Narrows [selectedCategory] to one of its groups.
  final String? selectedGroup;

  /// Shows one account's records, or with [noAccount] those without any.
  final String? selectedAccountId;

  static const String noAccount = '';

  final ExpenseSort sort;
  final bool isRealCpi;

  /// Whether a search looks through every month instead of the selected one.
  final bool searchAllMonths;

  final TransactionsTab tab;

  bool get isSearchingAllMonths =>
      searchAllMonths && searchQuery.trim().isNotEmpty;

  bool get hasActiveFilter =>
      searchQuery.trim().isNotEmpty ||
      selectedCategory != null ||
      selectedAccountId != null;

  bool matchesAccount(String? accountId) =>
      selectedAccountId == null ||
      (accountId ?? noAccount) == selectedAccountId;

  TransactionsFilterState copyWith({
    DateTime? selectedMonth,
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
    return TransactionsFilterState(selectedMonth: DateTime(now.year, now.month));
  }

  void selectMonth(DateTime month) {
    state = state.copyWith(selectedMonth: DateTime(month.year, month.month));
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
    required this.basePeriod,
    required this.monthHasAnyExpenses,
  });

  final List<DisplayedExpense> items;
  final List<ExpenseDayGroup> dayGroups;
  /// What was spent after taking off [refundTotal].
  final double totalAmount;
  final double refundTotal;
  final int count;
  final String? topCategory;
  final double topCategoryAmount;
  final String? basePeriod;
  final bool monthHasAnyExpenses;
}

final transactionsViewDataProvider = Provider<AsyncValue<TransactionsViewData>>(
  (ref) {
    final flowAsync = ref.watch(moneyFlowProvider);
    final filter = ref.watch(transactionsFilterProvider);
    final calculator = ref.watch(cpiCalculatorProvider);

    return flowAsync.whenData((flow) {
      bool isInPeriod(Expense expense) =>
          filter.isSearchingAllMonths ||
          expense.date.year == filter.selectedMonth.year &&
              expense.date.month == filter.selectedMonth.month;

      final monthHasAny = flow.expenses.any(isInPeriod);
      final normalizedQuery = MerchantNormalizer.foldTurkish(
        filter.searchQuery.trim(),
      );

      bool isShown(Expense expense) {
        if (!isInPeriod(expense)) return false;
        if (!filter.matchesAccount(expense.accountId)) return false;
        if (filter.selectedCategory != null &&
            expense.category != filter.selectedCategory) {
          return false;
        }
        if (filter.selectedGroup != null &&
            expense.group != filter.selectedGroup) {
          return false;
        }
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
        for (final record in records.where(isShown))
          _mapDisplayed(
            expense: record,
            isRealCpi: filter.isRealCpi,
            targetPeriod: targetPeriod,
            calculator: calculator,
            refunded: flow.refundedByExpense[record.id],
          ),
      ];
      final displayed = display(flow.expenses);
      final refunds = display(flow.refunds);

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
        basePeriod: targetPeriod,
        monthHasAnyExpenses: monthHasAny,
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
