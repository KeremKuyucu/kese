import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/merchant_normalizer.dart';
import '../../data/providers/repository_providers.dart';
import '../../domain/models/income.dart';
import '../transactions/money_flow.dart';
import '../transactions/transactions_providers.dart';

@immutable
class IncomesViewData {
  const IncomesViewData({
    required this.items,
    required this.total,
    required this.refundTotal,
  });

  final List<Income> items;
  /// Earned money, without [refundTotal].
  final double total;
  final double refundTotal;
}

/// Incomes for the month and search text selected on the Transactions screen.
final incomesViewDataProvider = Provider<AsyncValue<IncomesViewData>>((ref) {
  final filter = ref.watch(transactionsFilterProvider);
  return ref.watch(incomesStreamProvider).whenData((all) {
    final query = MerchantNormalizer.foldTurkish(filter.searchQuery.trim());
    final items = [
      for (final income in all)
        if ((filter.isSearchingAllMonths ||
                (income.date.year == filter.selectedMonth.year &&
                    income.date.month == filter.selectedMonth.month)) &&
            filter.matchesAccount(income.accountId) &&
            MerchantNormalizer.foldTurkish(
              '${income.description} ${income.category}',
            ).contains(query))
          income,
    ];
    double sumOf(Iterable<Income> records) =>
        records.fold(0, (sum, income) => sum + income.amount);
    return IncomesViewData(
      items: items,
      total: sumOf(items.where((i) => !i.isRefund)),
      refundTotal: sumOf(items.where((i) => i.isRefund)),
    );
  });
});
