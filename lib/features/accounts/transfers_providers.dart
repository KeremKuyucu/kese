import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/merchant_normalizer.dart';
import '../../data/providers/repository_providers.dart';
import '../../domain/models/account.dart';
import '../../domain/models/transfer.dart';
import '../transactions/transactions_providers.dart';

const String otherAccountLabel = 'Başka hesabım';

/// A transfer with the names of both accounts.
typedef NamedTransfer = ({Transfer transfer, String from, String to});

/// Transfers for the month, account and search text selected on the
/// Transactions screen.
final transfersViewDataProvider = Provider<AsyncValue<List<NamedTransfer>>>((
  ref,
) {
  final filter = ref.watch(transactionsFilterProvider);
  final accounts = {
    for (final account
        in ref.watch(accountsStreamProvider).value ?? const <Account>[])
      account.id: account.name,
  };
  String nameOf(String? id) =>
      id == null ? otherAccountLabel : accounts[id] ?? 'Silinmiş hesap';

  return ref.watch(transfersStreamProvider).whenData((all) {
    final query = MerchantNormalizer.foldTurkish(filter.searchQuery.trim());
    return [
      for (final transfer in all)
        if ((filter.isSearchingAllMonths ||
                (transfer.date.year == filter.selectedMonth.year &&
                    transfer.date.month == filter.selectedMonth.month)) &&
            (filter.matchesAccount(transfer.fromAccountId) ||
                filter.matchesAccount(transfer.toAccountId)))
          if ((
                transfer: transfer,
                from: nameOf(transfer.fromAccountId),
                to: nameOf(transfer.toAccountId),
              )
              case final named
              when MerchantNormalizer.foldTurkish(
                '${named.from} ${named.to} ${transfer.note ?? ''}',
              ).contains(query))
            named,
    ];
  });
});
