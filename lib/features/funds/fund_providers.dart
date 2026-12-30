import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/repository_providers.dart';
import '../../data/remote/fund_price_source.dart';
import 'fund_price_service.dart';

final fundPriceSourceProvider = Provider<FundPriceSource>(
  (ref) => TefasPriceSource(clock: ref.watch(clockProvider)),
);

final fundPriceServiceProvider = Provider<FundPriceService>(
  (ref) => FundPriceService(
    source: ref.watch(fundPriceSourceProvider),
    repository: ref.watch(fundPriceRepositoryProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// Funds in accounts that still exist.
final _heldFundCodesProvider = Provider<Set<String>>((ref) {
  final accounts = ref.watch(accountsStreamProvider).value ?? const [];
  final ids = {for (final account in accounts) account.id};
  return {
    for (final lot in ref.watch(fundLotsStreamProvider).value ?? const [])
      if (ids.contains(lot.accountId)) lot.fundCode,
  };
});

/// Keeps the prices of the funds the user has up to date. Watched once from
/// the app root, which also calls it when the user returns to the app.
final fundPriceRefresherProvider = Provider<void Function()>((ref) {
  void refresh() => ref
      .read(fundPriceServiceProvider)
      .refresh(ref.read(_heldFundCodesProvider));

  ref.listen(
    _heldFundCodesProvider,
    (_, _) => refresh(),
    fireImmediately: true,
  );
  ref.listen(nowProvider, (_, _) => refresh());
  return refresh;
});
