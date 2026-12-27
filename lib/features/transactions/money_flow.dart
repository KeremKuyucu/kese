import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/categories.dart';
import '../../data/providers/repository_providers.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/income.dart';
import 'refund_matcher.dart';
import 'statement_reader/merchant_memory.dart';

/// Spending and earnings, with refunds and cashbacks taken off the spending.
@immutable
class MoneyFlow {
  const MoneyFlow({
    required this.expenses,
    required this.refunds,
    required this.earnings,
    this.refundedByExpense = const {},
    this.purchaseByRefund = const {},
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
    final purchases = matchRefunds(expenses, refunds);
    final refunded = <String, double>{};
    for (final refund in refunds) {
      final purchase = purchases[refund.id];
      if (purchase == null) continue;
      refunded.update(
        purchase.id,
        (sum) => sum + refund.amount,
        ifAbsent: () => refund.amount,
      );
    }
    return MoneyFlow(
      expenses: expenses,
      refunds: [
        for (final refund in refunds)
          _asExpense(refund, memory, purchases[refund.id]),
      ],
      refundedByExpense: refunded,
      purchaseByRefund: {
        for (final MapEntry(:key, :value) in purchases.entries) key: value.id,
      },
      earnings: [
        for (final income in incomes)
          if (!income.isRefund) income,
      ],
    );
  }

  /// What was really bought.
  final List<Expense> expenses;

  /// Money that came back, as expenses with a negative amount. The category is
  /// that of the purchase or its shop, or [IncomeCategories.refund] when neither
  /// is known.
  final List<Expense> refunds;

  final List<Income> earnings;

  /// What came back of a purchase, by the id of its expense.
  final Map<String, double> refundedByExpense;

  /// The id of the expense each refund belongs to, for those that are known.
  final Map<String, String> purchaseByRefund;

  /// Sums to what was spent after refunds.
  List<Expense> get spending => [...expenses, ...refunds];

  static Expense _asExpense(
    Income refund,
    MerchantMemory memory,
    Expense? purchase,
  ) {
    var shop = memory.suggest(refund.bankDescription ?? refund.description);
    if (shop.category == 'Diğer') shop = memory.suggest(refund.description);
    final isKnown = shop.category != 'Diğer';
    return Expense(
      id: refund.id,
      date: refund.date,
      description: refund.description,
      amount: -refund.amount,
      currency: refund.currency,
      category:
          purchase?.category ??
          (isKnown ? shop.category : IncomeCategories.refund),
      subcategory: purchase != null
          ? purchase.subcategory
          : (isKnown ? shop.group : null),
      bankDescription: refund.bankDescription,
      accountId: refund.accountId,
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
