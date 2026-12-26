import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/categories.dart';
import '../../data/providers/repository_providers.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/income.dart';
import 'statement_reader/merchant_memory.dart';

/// Spending and earnings, with refunds and cashbacks taken off the spending.
@immutable
class MoneyFlow {
  const MoneyFlow({
    required this.expenses,
    required this.refunds,
    required this.earnings,
  });

  /// Refunds are saved as incomes, but getting money back is not earning it.
  factory MoneyFlow.from(List<Expense> expenses, List<Income> incomes) {
    final refunds = incomes.where((i) => i.isRefund).toList();
    if (refunds.isEmpty) {
      return MoneyFlow(
        expenses: expenses,
        refunds: const [],
        earnings: incomes,
      );
    }
    final memory = MerchantMemory(expenses: expenses);
    return MoneyFlow(
      expenses: expenses,
      refunds: [for (final refund in refunds) _asExpense(refund, memory)],
      earnings: [
        for (final income in incomes)
          if (!income.isRefund) income,
      ],
    );
  }

  /// What was really bought.
  final List<Expense> expenses;

  /// Money that came back, as expenses with a negative amount. The category is
  /// the shop's, or [IncomeCategories.refund] when the shop is not known.
  final List<Expense> refunds;

  final List<Income> earnings;

  /// Sums to what was spent after refunds.
  List<Expense> get spending => [...expenses, ...refunds];

  static Expense _asExpense(Income refund, MerchantMemory memory) {
    var shop = memory.suggest(refund.bankDescription ?? refund.description);
    if (shop.category == 'Diğer') shop = memory.suggest(refund.description);
    final isKnown = shop.category != 'Diğer';
    return Expense(
      id: refund.id,
      date: refund.date,
      description: refund.description,
      amount: -refund.amount,
      currency: refund.currency,
      category: isKnown ? shop.category : IncomeCategories.refund,
      subcategory: isKnown ? shop.group : null,
      bankDescription: refund.bankDescription,
      createdAt: refund.createdAt,
      updatedAt: refund.updatedAt,
    );
  }
}

extension RefundIncome on Income {
  bool get isRefund => category == IncomeCategories.refund;
}

final moneyFlowProvider = Provider<AsyncValue<MoneyFlow>>((ref) {
  final incomes = ref.watch(incomesStreamProvider).value ?? const [];
  return ref
      .watch(expensesStreamProvider)
      .whenData((expenses) => MoneyFlow.from(expenses, incomes));
});
